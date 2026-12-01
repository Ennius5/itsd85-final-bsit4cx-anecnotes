<?php

namespace App\Console\Commands;

use App\Enums\Category;
use App\Enums\Severity;
use App\Services\Ai\AiUnavailableException;
use App\Services\Ai\AnecdoteClassifier;
use App\Services\Flags\FlagDetector;
use Illuminate\Console\Command;

/**
 * Evaluation of the integrated AI (T5): runs the labeled synthetic test set and the simulated student timelines
 * through the live classifier (same prompt, redaction and fallback as production; nothing is saved to the database)
 * and writes predictions and a results report with macro F1, a confusion matrix, severity scores, flag precision and
 * recall, and latency. Only synthetic data is sent.
 */
class EvaluateAi extends Command
{
    protected $signature = 'ai:evaluate
        {testset=../docs/evaluation/ai-testset.csv : labeled anecdotes}
        {--timelines=../docs/evaluation/ai-timelines.csv : simulated student timelines}
        {--out=../docs/evaluation : where to write the results}
        {--delay=3 : seconds between calls, to stay under free-tier rate limits}
        {--limit=0 : run only the first N test anecdotes (0 = all)}';

    protected $description = 'Evaluate the AI classifier and the flag rule on the synthetic test sets (T5)';

    /** @var list<array{provider: string, model: string, latency: int, outcome: string}> */
    private array $calls = [];

    public function handle(AnecdoteClassifier $classifier): int
    {
        $rows = $this->readCsv((string) $this->argument('testset'));
        if ((int) $this->option('limit') > 0) {
            $rows = array_slice($rows, 0, (int) $this->option('limit'));
        }
        $this->info(count($rows).' test anecdotes; prompt '.$classifier->promptHash());

        $predictions = [];
        foreach ($rows as $i => $r) {
            $p = $this->predict($classifier, $r['description'], $r['location'] ?: null, $r['action_taken'] ?: null, $r['student_name']);
            $predictions[] = $r + ['pred_category' => $p['category'], 'pred_severity' => $p['severity'], 'confidence' => $p['confidence'], 'provider' => $p['provider'], 'model' => $p['model'], 'latency_ms' => $p['latency']];
            $this->line(sprintf('%3d/%d %s %-20s -> %-20s %s', $i + 1, count($rows), $r['id'], $r['category'], $p['category'], $p['category'] === $r['category'] ? 'ok' : 'MISS'));
        }

        $timelines = $this->evaluateTimelines($classifier);

        $stamp = now()->format('Y-m-d');
        $out = rtrim((string) $this->option('out'), '/');
        $this->writeCsv("$out/predictions-$stamp.csv", $predictions);
        $this->writeCsv("$out/timelines-$stamp.csv", $timelines['rows']);
        file_put_contents("$out/results-$stamp.md", $this->report($predictions, $timelines, $classifier->promptHash()));
        $this->info("Wrote $out/results-$stamp.md");

        return self::SUCCESS;
    }

    /** @return array{category: string, severity: string, confidence: string, provider: string, model: string, latency: int} */
    private function predict(AnecdoteClassifier $classifier, string $description, ?string $location, ?string $action, string $name): array
    {
        if ($this->calls !== []) {
            sleep((int) $this->option('delay'));
        }
        try {
            $r = $classifier->predict($description, $location, $action, array_values(array_filter(explode(' ', $name))));
            $this->calls[] = ['provider' => $r->provider, 'model' => $r->model, 'latency' => $r->latencyMs, 'outcome' => $r->usedFallback ? 'fallback_used' : 'ok'];

            return ['category' => (string) $r->data['category'], 'severity' => (string) $r->data['severity'], 'confidence' => (string) round((float) $r->data['confidence'], 2), 'provider' => $r->provider, 'model' => $r->model, 'latency' => $r->latencyMs];
        } catch (AiUnavailableException $e) {
            $latency = array_sum(array_column($e->failures, 'latency_ms'));
            $this->calls[] = ['provider' => 'none', 'model' => '-', 'latency' => $latency, 'outcome' => 'failed'];

            return ['category' => 'failed', 'severity' => 'failed', 'confidence' => '', 'provider' => 'none', 'model' => '-', 'latency' => $latency];
        }
    }

    /**
     * Classifies each timeline's anecdotes, then applies the production flag rule to the predictions: any
     * high-severity anecdote, or MIN_COUNT anecdotes of one category within WINDOW_DAYS.
     *
     * @return array{rows: list<array<string, string>>, results: list<array{timeline: string, expected: bool, flagged: bool, why: string}>}
     */
    private function evaluateTimelines(AnecdoteClassifier $classifier): array
    {
        $rows = $this->readCsv((string) $this->option('timelines'));
        $out = [];
        foreach ($rows as $r) {
            $p = $this->predict($classifier, $r['description'], null, null, $r['student_name']);
            $out[] = $r + ['pred_category' => $p['category'], 'pred_severity' => $p['severity']];
        }
        $results = [];
        foreach (collect($out)->groupBy('timeline') as $id => $items) {
            $recent = $items->filter(fn ($x) => (int) $x['days_ago'] <= FlagDetector::WINDOW_DAYS);
            $flagged = $items->contains(fn ($x) => $x['pred_severity'] === 'high')
                || $recent->filter(fn ($x) => $x['pred_category'] !== 'failed')->countBy('pred_category')->max() >= FlagDetector::MIN_COUNT;
            $results[] = ['timeline' => (string) $id, 'expected' => $items->first()['should_flag'] === 'yes', 'flagged' => $flagged, 'why' => (string) $items->first()['why']];
            $this->line(sprintf('%s expected %-3s flagged %-3s', $id, $results[array_key_last($results)]['expected'] ? 'yes' : 'no', $flagged ? 'yes' : 'no'));
        }

        return ['rows' => $out, 'results' => $results];
    }

    /**
     * @param  list<array<string, string>>  $predictions
     * @param  array{rows: list<array<string, string>>, results: list<array{timeline: string, expected: bool, flagged: bool, why: string}>}  $timelines
     */
    private function report(array $predictions, array $timelines, string $promptHash): string
    {
        $categories = array_map(fn (Category $c) => $c->value, Category::cases());
        $severities = array_map(fn (Severity $s) => $s->value, Severity::cases());
        [$catRows, $catMacro] = $this->scores($predictions, 'category', 'pred_category', $categories);
        [$sevRows, $sevMacro] = $this->scores($predictions, 'severity', 'pred_severity', $severities);
        $catAcc = $this->accuracy($predictions, 'category', 'pred_category');
        $sevAcc = $this->accuracy($predictions, 'severity', 'pred_severity');

        $res = $timelines['results'];
        $tp = count(array_filter($res, fn ($r) => $r['expected'] && $r['flagged']));
        $fp = count(array_filter($res, fn ($r) => ! $r['expected'] && $r['flagged']));
        $fn = count(array_filter($res, fn ($r) => $r['expected'] && ! $r['flagged']));
        $precision = $tp + $fp ? $tp / ($tp + $fp) : 0;
        $recall = $tp + $fn ? $tp / ($tp + $fn) : 0;

        $ok = array_values(array_filter($this->calls, fn ($c) => $c['outcome'] !== 'failed'));
        $lat = array_column($ok, 'latency');
        sort($lat);
        $mean = $lat ? array_sum($lat) / count($lat) : 0;
        $p95 = $lat ? $lat[(int) ceil(0.95 * count($lat)) - 1] : 0;
        $byModel = collect($this->calls)->countBy(fn ($c) => "{$c['provider']} / {$c['model']} ({$c['outcome']})")->sortDesc();

        $f = fn (float $x) => number_format($x, 2);
        $md = '# AI evaluation (T5) - '.now()->format('Y-m-d H:i')."\n\n";
        $md .= 'Prompt `'.config('ai.prompt_version')."` (sha256 `{$promptHash}`). Test set: ".count($predictions).' synthetic anecdotes labeled by hand before the run; '.count($res)." simulated timelines. Only synthetic data was sent.\n\n";
        $md .= "## Summary\n\n| Measure | Target | Result | Met? |\n|---|---|---|---|\n";
        $md .= '| Category macro F1 | >= 0.75 | **'.$f($catMacro).'** | '.($catMacro >= 0.75 ? 'yes' : 'no')." |\n";
        $md .= '| Category accuracy | reported | '.$f($catAcc)." | |\n";
        $md .= '| Severity macro F1 | reported | '.$f($sevMacro)." | |\n";
        $md .= '| Severity accuracy | reported | '.$f($sevAcc)." | |\n";
        $md .= '| Flag precision | >= 0.80 | **'.$f($precision).'** | '.($precision >= 0.8 ? 'yes' : 'no')." |\n";
        $md .= '| Flag recall | >= 0.80 | **'.$f($recall).'** | '.($recall >= 0.8 ? 'yes' : 'no')." |\n";
        $md .= '| Latency per call (mean / p95) | reported | '.round($mean).' ms / '.$p95." ms | |\n";
        $md .= '| Calls failed (both providers) | reported | '.(count($this->calls) - count($ok)).' of '.count($this->calls)." | |\n\n";
        $md .= "Calls by provider and model:\n\n";
        foreach ($byModel as $k => $n) {
            $md .= "- $k: $n\n";
        }
        $md .= "\n## Category scores\n\n| Category | Precision | Recall | F1 | Support |\n|---|---|---|---|---|\n";
        foreach ($catRows as $c => $s) {
            $md .= "| $c | {$f($s['p'])} | {$f($s['r'])} | {$f($s['f1'])} | {$s['n']} |\n";
        }
        $md .= "\n## Confusion matrix (rows = hand label, columns = AI)\n\n".$this->matrix($predictions, $categories);
        $md .= "\n## Severity scores\n\n| Severity | Precision | Recall | F1 | Support |\n|---|---|---|---|---|\n";
        foreach ($sevRows as $c => $s) {
            $md .= "| $c | {$f($s['p'])} | {$f($s['r'])} | {$f($s['f1'])} | {$s['n']} |\n";
        }
        $md .= "\n## Flag rule on AI labels (timelines)\n\nRule: any high-severity anecdote, or ".FlagDetector::MIN_COUNT.' anecdotes of one category within '.FlagDetector::WINDOW_DAYS." days.\n\n| Timeline | Should flag | Flagged | Case |\n|---|---|---|---|\n";
        foreach ($res as $r) {
            $md .= "| {$r['timeline']} | ".($r['expected'] ? 'yes' : 'no').' | '.($r['flagged'] ? 'yes' : 'no').($r['expected'] === $r['flagged'] ? '' : ' (wrong)')." | {$r['why']} |\n";
        }
        $md .= "\nTP $tp, FP $fp, FN $fn.\n\n## Misclassified anecdotes\n\n";
        foreach ($predictions as $p) {
            if ($p['category'] !== $p['pred_category']) {
                $md .= "- {$p['id']}: labeled `{$p['category']}`, AI `{$p['pred_category']}` - ".mb_substr($p['description'], 0, 90)."\n";
            }
        }

        return $md;
    }

    /**
     * @param  list<array<string, string>>  $rows
     * @param  list<string>  $labels
     * @return array{0: array<string, array{p: float, r: float, f1: float, n: int}>, 1: float}
     */
    private function scores(array $rows, string $gold, string $pred, array $labels): array
    {
        $out = [];
        foreach ($labels as $l) {
            $tp = count(array_filter($rows, fn ($x) => $x[$gold] === $l && $x[$pred] === $l));
            $fp = count(array_filter($rows, fn ($x) => $x[$gold] !== $l && $x[$pred] === $l));
            $fn = count(array_filter($rows, fn ($x) => $x[$gold] === $l && $x[$pred] !== $l));
            $p = $tp + $fp ? $tp / ($tp + $fp) : 0.0;
            $r = $tp + $fn ? $tp / ($tp + $fn) : 0.0;
            $out[$l] = ['p' => $p, 'r' => $r, 'f1' => $p + $r ? 2 * $p * $r / ($p + $r) : 0.0, 'n' => $tp + $fn];
        }
        $present = array_filter($out, fn ($s) => $s['n'] > 0);

        return [$out, $present ? array_sum(array_column($present, 'f1')) / count($present) : 0.0];
    }

    /** @param list<array<string, string>> $rows */
    private function accuracy(array $rows, string $gold, string $pred): float
    {
        return $rows ? count(array_filter($rows, fn ($x) => $x[$gold] === $x[$pred])) / count($rows) : 0.0;
    }

    /**
     * @param  list<array<string, string>>  $rows
     * @param  list<string>  $labels
     */
    private function matrix(array $rows, array $labels): string
    {
        $cols = array_merge($labels, ['failed']);
        $short = fn (string $l) => implode('', array_map(fn ($w) => mb_substr($w, 0, 4), explode('_', $l)));
        $md = '| label \\ AI | '.implode(' | ', array_map($short, $cols))." |\n|---".str_repeat('|---', count($cols))."|\n";
        foreach ($labels as $l) {
            $md .= "| $l | ".implode(' | ', array_map(fn ($c) => (string) count(array_filter($rows, fn ($x) => $x['category'] === $l && $x['pred_category'] === $c)), $cols))." |\n";
        }

        return $md;
    }

    /** @return list<array<string, string>> */
    private function readCsv(string $path): array
    {
        $h = fopen($path, 'r');
        if ($h === false) {
            throw new \RuntimeException("Cannot read $path");
        }
        $head = fgetcsv($h, escape: '');
        $rows = [];
        while (($r = fgetcsv($h, escape: '')) !== false) {
            if ($head && count($r) === count($head)) {
                $rows[] = array_combine($head, array_map(fn ($v) => (string) $v, $r));
            }
        }
        fclose($h);

        return $rows;
    }

    /** @param list<array<string, string>> $rows */
    private function writeCsv(string $path, array $rows): void
    {
        $h = fopen($path, 'w');
        if ($h === false || $rows === []) {
            return;
        }
        fputcsv($h, array_keys($rows[0]), escape: '');
        foreach ($rows as $r) {
            fputcsv($h, array_map(fn ($v) => (string) $v, $r), escape: '');
        }
        fclose($h);
    }
}
