<?php

namespace App\Services\Flags;

use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use App\Models\AuditLog;
use App\Models\BehaviorFlag;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;

/**
 * Raises a behavior flag when a student is absent on several school days in a row.
 *
 * A school day is a date on which the section had at least one roll call; weekends, holidays and days without a roll
 * call neither count nor break the streak. The student counts as absent that day only if every roll call of the day
 * marked them absent; present, late or excused breaks the streak. No AI is involved.
 */
class AbsenceDetector
{
    public const TRIGGER = 'consecutive_absence';

    public const CATEGORY = 'attendance_absence';

    /** Look back this far for school days. */
    private const LOOKBACK_DAYS = 60;

    /** Check every student marked in [session]; call after each roll call save. */
    public function checkSession(AttendanceSession $session): void
    {
        $session->loadMissing('records.enrollment');
        foreach ($session->records as $record) {
            if ($record->enrollment !== null) {
                $this->check($record->enrollment_id, $record->enrollment->student_id, $session->section_id);
            }
        }
    }

    /**
     * The current streak of absent school days of one enrollment, newest first.
     *
     * @return Collection<int, string> dates (Y-m-d)
     */
    public function streak(int $enrollmentId, int $sectionId): Collection
    {
        $since = now()->subDays(self::LOOKBACK_DAYS)->toDateString();
        $schoolDays = AttendanceSession::where('section_id', $sectionId)
            ->whereDate('session_date', '>=', $since)
            ->pluck('session_date')
            ->map(fn ($d) => Carbon::parse($d)->toDateString())
            ->unique()->sortDesc()->values();

        $marks = AttendanceRecord::query()
            ->join('attendance_sessions', 'attendance_sessions.id', '=', 'attendance_records.attendance_session_id')
            ->where('attendance_records.enrollment_id', $enrollmentId)
            ->whereDate('attendance_sessions.session_date', '>=', $since)
            ->toBase()
            ->get(['attendance_sessions.session_date', 'attendance_records.status'])
            ->groupBy(fn ($r) => Carbon::parse($r->session_date)->toDateString())
            ->map(fn ($rows) => $rows->every(fn ($r) => $r->status === 'absent'));

        $streak = collect();
        foreach ($schoolDays as $day) {
            if (! ($marks[$day] ?? false)) {
                break; // present, late, excused, or not on that day's roll call
            }
            $streak->push($day);
        }

        return $streak;
    }

    public function check(int $enrollmentId, int $studentId, int $sectionId): ?BehaviorFlag
    {
        $days = $this->streak($enrollmentId, $sectionId);
        if ($days->count() < (int) config('attendance.absence_streak_days')) {
            return null;
        }
        $start = $days->last();
        $end = $days->first();

        // One flag per streak: a growing streak updates it (whatever its review status); a new streak gets a new one.
        $flag = BehaviorFlag::where(['student_id' => $studentId, 'trigger' => self::TRIGGER])
            ->whereDate('window_start', $start)->first();
        if ($flag !== null) {
            if ($flag->anecdote_count !== $days->count()) {
                $flag->update(['anecdote_count' => $days->count(), 'window_end' => $end]);
            }

            return $flag;
        }

        $flag = BehaviorFlag::create([
            'student_id' => $studentId,
            'category' => self::CATEGORY,
            'trigger' => self::TRIGGER,
            'anecdote_count' => $days->count(), // here: number of absent school days
            'window_start' => $start,
            'window_end' => $end,
        ]);
        AuditLog::record('flag_raised', $flag, null, ['trigger' => self::TRIGGER, 'days' => $days->count()]);

        return $flag;
    }
}
