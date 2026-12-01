<?php

namespace App\Http\Controllers;

use App\Enums\Role;
use App\Models\AiAnalysis;
use App\Models\Anecdote;
use App\Models\AttendanceRecord;
use App\Models\BehaviorFlag;
use App\Models\Section;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class StatsController extends Controller
{
    /**
     * Statistics dashboard (US-16).
     *
     * Roles: admin and guidance see every section; anyone else sees only the sections they advise. Counts only, no
     * student names. Attendance rate counts present and late as attended.
     */
    public function __invoke(Request $request): JsonResponse
    {
        $user = $request->user();
        abort_unless($user instanceof User, 403);
        $all = $user->hasRole(Role::Admin, Role::Guidance);

        $sections = Section::query()
            ->when(! $all, fn (Builder $q) => $q->where('adviser_id', $user->id))
            ->get()->keyBy('id');
        /** Sections this user may pick from, for the section filter. */
        $choices = $sections->map(fn (Section $s) => ['id' => $s->id, 'label' => $s->label()])->sortBy('label')->values();

        $sectionId = $request->integer('section_id') ?: null;
        if ($sectionId !== null) {
            abort_unless($sections->has($sectionId), 403, 'You cannot see statistics for that section.');
            $sections = $sections->filter(fn (Section $s) => $s->id === $sectionId);
        }
        $filter = ! $all || $sectionId !== null; // otherwise school-wide
        $ids = $sections->keys()->all();

        $attendance = AttendanceRecord::query()
            ->join('attendance_sessions', 'attendance_sessions.id', '=', 'attendance_records.attendance_session_id')
            ->whereIn('attendance_sessions.section_id', $ids)
            ->toBase()
            ->get(['attendance_sessions.section_id', 'attendance_sessions.session_date', 'attendance_records.status'])
            ->groupBy(fn ($r) => $r->section_id.'|'.substr((string) $r->session_date, 0, 7))
            ->map(function ($rows, string $key) use ($sections) {
                [$sectionId, $month] = explode('|', $key);
                $counts = $rows->countBy('status');
                $attended = ($counts['present'] ?? 0) + ($counts['late'] ?? 0);

                return [
                    'section_id' => (int) $sectionId,
                    'section' => $sections->get((int) $sectionId)?->label(),
                    'month' => $month,
                    'present' => $counts['present'] ?? 0,
                    'late' => $counts['late'] ?? 0,
                    'absent' => $counts['absent'] ?? 0,
                    'excused' => $counts['excused'] ?? 0,
                    'rate' => round($attended / $rows->count(), 3),
                ];
            })->sortBy([['month', 'asc'], ['section', 'asc']])->values();

        $anecdotes = Anecdote::query()
            ->when($filter, fn (Builder $q) => $q->whereIn('section_id', $ids))
            ->get(['id', 'occurred_at', 'category_override']);
        $ai = AiAnalysis::whereIn('anecdote_id', $anecdotes->pluck('id'))
            ->where('kind', 'classification')->where('outcome', '!=', 'failed')
            ->orderBy('id')->get(['anecdote_id', 'category'])->keyBy('anecdote_id'); // last one wins
        $category = fn (Anecdote $a): string => $a->category_override->value ?? $ai->get($a->id)->category ?? 'unclassified';
        $since = now()->subDays(30);
        $top = $anecdotes->filter(fn (Anecdote $a) => $a->occurred_at->gte($since))
            ->countBy($category)->sortDesc()
            ->map(fn (int $n, string $c) => ['category' => $c, 'count' => $n])->values();
        $byCategory = $anecdotes
            ->groupBy(fn (Anecdote $a) => $a->occurred_at->format('Y-m').'|'.$category($a))
            ->map(function ($rows, string $key) {
                [$month, $category] = explode('|', $key);

                return ['month' => $month, 'category' => $category, 'count' => $rows->count()];
            })->sortBy([['month', 'asc'], ['category', 'asc']])->values();

        $flagsByMonth = BehaviorFlag::query()
            ->when($filter, fn (Builder $q) => $q->whereHas('student.currentEnrollment', fn ($e) => $e->whereIn('section_id', $ids)))
            ->get(['created_at'])
            ->countBy(fn (BehaviorFlag $f) => $f->created_at->format('Y-m'))
            ->sortKeys()
            ->map(fn (int $n, string $month) => ['month' => $month, 'raised' => $n])->values();

        $flags = BehaviorFlag::query()
            ->when($filter, fn (Builder $q) => $q->whereHas('student.currentEnrollment', fn ($e) => $e->whereIn('section_id', $ids)))
            ->toBase()->selectRaw('status, count(*) as n')->groupBy('status')->pluck('n', 'status');

        return response()->json(['data' => [
            'attendance' => $attendance,
            'anecdotes' => $byCategory,
            /** Most common categories in the last 30 days, most frequent first. */
            'top_categories' => $top,
            /** `null` = all sections the user may see. */
            'section_id' => $sectionId,
            'sections' => $choices,
            /** pending = open; confirmed and dismissed = resolved */
            /** Flags raised per month, for the trend line. */
            'flags_by_month' => $flagsByMonth,
            'flags' => [
                'pending' => (int) ($flags['pending'] ?? 0),
                'confirmed' => (int) ($flags['confirmed'] ?? 0),
                'dismissed' => (int) ($flags['dismissed'] ?? 0),
            ],
        ]]);
    }
}
