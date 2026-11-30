<?php

namespace App\Services\Flags;

use App\Models\AiAnalysis;
use App\Models\Anecdote;
use App\Models\AuditLog;
use App\Models\BehaviorFlag;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;

/**
 * Raises behavior flags for guidance (US-14):
 *  - 3 or more anecdotes about a student in one category within 30 days (count_rule);
 *  - any high-severity anecdote, at once (high_severity).
 * Categories and severities are final ones: the human override if set, otherwise the newest successful AI result.
 * A pending flag grows as new anecdotes arrive; a reviewed flag is not reopened, but newer anecdotes can raise a new one.
 */
class FlagDetector
{
    public const MIN_COUNT = 3;

    public const WINDOW_DAYS = 30;

    /** @return list<BehaviorFlag> flags created or updated */
    public function check(int $studentId): array
    {
        $anecdotes = Anecdote::where('student_id', $studentId)
            ->where('occurred_at', '>=', now()->subDays(self::WINDOW_DAYS * 2))
            ->orderBy('occurred_at')
            ->get();
        $latest = AiAnalysis::whereIn('anecdote_id', $anecdotes->pluck('id'))
            ->where('kind', 'classification')->where('outcome', '!=', 'failed')
            ->orderBy('id')->get()->keyBy('anecdote_id'); // last one wins

        $final = $anecdotes->map(fn (Anecdote $a) => [
            'anecdote' => $a,
            'category' => $a->category_override->value ?? $latest->get($a->id)?->category,
            'severity' => $a->severity_override->value ?? $latest->get($a->id)?->severity,
        ])->filter(fn ($x) => $x['category'] !== null);

        $changed = [];
        foreach ($final->where('severity', 'high') as $x) {
            $a = $x['anecdote'];
            if (! BehaviorFlag::where('trigger', 'high_severity')->whereHas('anecdotes', fn ($q) => $q->whereKey($a->id))->exists()) {
                $changed[] = $this->raise($studentId, $x['category'], 'high_severity', collect([$a]));
            }
        }

        $since = now()->subDays(self::WINDOW_DAYS);
        foreach ($final->filter(fn ($x) => $x['anecdote']->occurred_at->gte($since))->groupBy('category') as $category => $items) {
            if ($items->count() < self::MIN_COUNT) {
                continue;
            }
            /** @var Collection<int, Anecdote> $group */
            $group = $items->pluck('anecdote');
            $flag = BehaviorFlag::where(['student_id' => $studentId, 'category' => $category, 'trigger' => 'count_rule'])->latest('id')->first();
            if ($flag?->status === 'pending') {
                $flag->anecdotes()->syncWithoutDetaching($group->pluck('id'));
                $flag->update(['anecdote_count' => $flag->anecdotes()->count(), 'window_end' => $group->max('occurred_at')]);
                $changed[] = $flag;
            } elseif ($flag === null || $group->contains(fn (Anecdote $a) => $a->created_at->gt($flag->reviewed_at ?? $flag->created_at))) {
                $changed[] = $this->raise($studentId, (string) $category, 'count_rule', $group);
            }
        }

        return $changed;
    }

    /** @param Collection<int, Anecdote> $anecdotes */
    private function raise(int $studentId, string $category, string $trigger, Collection $anecdotes): BehaviorFlag
    {
        $flag = BehaviorFlag::create([
            'student_id' => $studentId,
            'category' => $category,
            'trigger' => $trigger,
            'anecdote_count' => $anecdotes->count(),
            'window_start' => Carbon::parse($anecdotes->min('occurred_at'))->toDateString(),
            'window_end' => Carbon::parse($anecdotes->max('occurred_at'))->toDateString(),
        ]);
        $flag->anecdotes()->attach($anecdotes->pluck('id'));
        AuditLog::record('flag_raised', $flag, null, ['category' => $category, 'trigger' => $trigger, 'anecdotes' => $anecdotes->count()]);

        return $flag;
    }
}
