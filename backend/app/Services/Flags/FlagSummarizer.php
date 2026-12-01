<?php

namespace App\Services\Flags;

use App\Models\AiAnalysis;
use App\Models\Anecdote;
use App\Models\AuditLog;
use App\Models\BehaviorFlag;
use App\Models\User;
use App\Services\Ai\AiClient;
use App\Services\Ai\AiUnavailableException;
use App\Services\Ai\Redactor;

/**
 * Summarizes a flag's anecdotes for guidance (US-15). Built from redacted text; every sentence names the anecdotes
 * it comes from. Reused until the flag's anecdotes change. Logged in ai_analyses (kind = summary).
 */
class FlagSummarizer
{
    private const PROMPT = <<<'TXT'
        You help a school guidance counselor in the Philippines review anecdotal records about one student.
        The records are numbered [1], [2], ... Names are replaced by placeholders such as [STUDENT] and [TEACHER].
        Write 2 to 4 short sentences that summarize only what the records say: what happened, how often, where and when,
        and what teachers did. Do not diagnose, guess causes, or recommend discipline. Refer to the student as [STUDENT].
        Reply only with JSON: {"sentences": [{"text": "...", "sources": [1, 2]}]} where sources are the record numbers
        each sentence is based on.
        TXT;

    public function __construct(private AiClient $client, private Redactor $redactor) {}

    /** The current summary, generated if missing or out of date. Null when the AI is off or unavailable. */
    public function summaryFor(BehaviorFlag $flag, ?int $requestedBy = null): ?AiAnalysis
    {
        if (! config('ai.enabled')) {
            return null;
        }
        $flag->loadMissing(['student', 'anecdotes']);
        $anecdotes = $flag->anecdotes->sortBy('occurred_at')->values();
        if ($anecdotes->isEmpty()) {
            return null; // e.g. a consecutive-absence flag: nothing written to summarize
        }
        $student = $flag->student;
        $people = [['[STUDENT]', array_values(array_filter([$student->first_name, $student->last_name, $student->middle_name]))]];
        User::query()->pluck('name')->each(function (string $name) use (&$people) {
            $people[] = ['[TEACHER]', array_values(array_filter(explode(' ', $name), fn ($w) => mb_strlen($w) >= 3 && ! str_ends_with($w, '.')))];
        });

        $records = $anecdotes->map(fn (Anecdote $a, int $i) => sprintf('[%d] %s, %s. %s%s', $i + 1, $a->occurred_at->format('M j'),
            $a->location ?? 'school', $a->description, $a->action_taken ? " Action taken: {$a->action_taken}" : ''))->implode("\n");
        $messages = [
            ['role' => 'system', 'content' => self::PROMPT],
            ['role' => 'user', 'content' => $this->redactor->redact($records, $people)],
        ];
        $hash = hash('sha256', json_encode($messages, JSON_UNESCAPED_UNICODE) ?: '');

        $latest = $flag->latestSummary()->first();
        if ($latest !== null && $latest->input_sha256 === $hash && $latest->outcome !== 'failed') {
            return $latest;
        }

        $count = $anecdotes->count();
        try {
            $result = $this->client->json($messages, fn (array $d) => $this->validate($d, $count), 400);
        } catch (AiUnavailableException $e) {
            $failures = $e->failures; // end() needs a variable it can move the pointer of
            $last = end($failures) ?: ['provider' => 'none', 'model' => '-'];
            $this->log($flag, AiAnalysis::create([
                'behavior_flag_id' => $flag->id, 'kind' => 'summary', 'provider' => $last['provider'], 'model' => $last['model'],
                'outcome' => 'failed', 'raw_response' => ['failures' => $e->failures], 'input_sha256' => $hash,
                'latency_ms' => array_sum(array_column($e->failures, 'latency_ms')), 'attempt' => count($e->failures), 'requested_by' => $requestedBy,
            ]), $requestedBy);

            return null;
        }

        $analysis = AiAnalysis::create([
            'behavior_flag_id' => $flag->id, 'kind' => 'summary', 'provider' => $result->provider, 'model' => $result->model,
            'outcome' => $result->usedFallback ? 'fallback_used' : 'ok',
            'output' => json_encode($result->data['sentences'], JSON_UNESCAPED_UNICODE),
            'raw_response' => $result->raw, 'input_sha256' => $hash, 'latency_ms' => $result->latencyMs,
            'attempt' => $result->attempt, 'requested_by' => $requestedBy,
        ]);
        $this->log($flag, $analysis, $requestedBy);

        return $analysis;
    }

    /** @param array<string, mixed> $data */
    private function validate(array $data, int $count): ?string
    {
        $sentences = $data['sentences'] ?? null;
        if (! is_array($sentences) || $sentences === [] || count($sentences) > 6) {
            return 'sentences missing';
        }
        foreach ($sentences as $s) {
            if (! is_array($s) || ! is_string($s['text'] ?? null) || ! is_array($s['sources'] ?? null) || $s['sources'] === []) {
                return 'sentence without text or sources';
            }
            foreach ($s['sources'] as $n) {
                if (! is_int($n) || $n < 1 || $n > $count) {
                    return 'source out of range';
                }
            }
        }

        return null;
    }

    private function log(BehaviorFlag $flag, AiAnalysis $analysis, ?int $userId): void
    {
        AuditLog::record('ai_call', $analysis, null, [
            'behavior_flag_id' => $flag->id, 'kind' => 'summary', 'provider' => $analysis->provider,
            'model' => $analysis->model, 'outcome' => $analysis->outcome, 'latency_ms' => $analysis->latency_ms,
        ], $userId);
    }
}
