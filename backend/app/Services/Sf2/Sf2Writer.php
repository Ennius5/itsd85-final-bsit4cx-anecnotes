<?php

namespace App\Services\Sf2;

use App\Models\AttendanceSession;
use App\Models\Enrollment;
use App\Models\Section;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Collection as EloquentCollection;
use Illuminate\Support\Collection;
use PhpOffice\PhpSpreadsheet\Cell\Coordinate;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Style\Alignment;
use PhpOffice\PhpSpreadsheet\Style\Border;
use PhpOffice\PhpSpreadsheet\Style\Fill;
use PhpOffice\PhpSpreadsheet\Worksheet\Worksheet;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;

/**
 * Builds the DepEd SF2 (Daily Attendance Report of Learners) for one section and month (US-09).
 *
 * Marks: blank = present, x = absent, ½ = absent for one of two half-day roll calls, T = tardy, E = excused
 * (counted as absent, as SF2 has no excused column). Weekdays without a roll call are shaded and not counted.
 */
class Sf2Writer
{
    private const FIRST_DAY_COL = 3; // C

    /** @return string The path of the written .xlsx */
    public function write(Section $section, CarbonImmutable $month): string
    {
        $section->loadMissing(['schoolYear', 'adviser']);
        $start = $month->startOfMonth();
        $end = $month->endOfMonth();

        $days = [];
        for ($d = $start; $d->lte($end); $d = $d->addDay()) {
            if (! $d->isWeekend()) {
                $days[] = $d;
            }
        }

        $sessions = AttendanceSession::with('records')
            ->where('section_id', $section->id)
            ->whereBetween('session_date', [$start->toDateString(), $end->toDateString()])
            ->get()
            ->groupBy(fn (AttendanceSession $s) => $s->session_date->toDateString())
            ->toBase();

        $enrollments = Enrollment::with('student')
            ->where('section_id', $section->id)
            ->where(fn ($q) => $q->where('status', 'active')->orWhere('updated_at', '>=', $start))
            ->get()
            ->filter(fn (Enrollment $e) => $e->student !== null)
            ->sortBy(fn (Enrollment $e) => [mb_strtolower($e->student->last_name), mb_strtolower($e->student->first_name)]);

        $book = new Spreadsheet;
        $sheet = $book->getActiveSheet()->setTitle('SF2');
        $lastDayCol = self::FIRST_DAY_COL + count($days) - 1;
        $absentCol = $lastDayCol + 1;
        $tardyCol = $lastDayCol + 2;
        $remarksCol = $lastDayCol + 3;
        $L = fn (int $col) => Coordinate::stringFromColumnIndex($col);

        $this->header($sheet, $section, $month, $L($remarksCol));

        // Column headings: day numbers over weekday letters.
        $sheet->setCellValue('A7', 'No.')->setCellValue('B7', "LEARNER'S NAME\n(Last Name, First Name, Middle Name)");
        $sheet->mergeCells('A7:A8')->mergeCells('B7:B8');
        foreach ($days as $i => $d) {
            $col = $L(self::FIRST_DAY_COL + $i);
            $sheet->setCellValue("{$col}7", $d->day)->setCellValue("{$col}8", ['', 'M', 'T', 'W', 'TH', 'F'][$d->dayOfWeekIso]);
            $sheet->getColumnDimension($col)->setWidth(4);
        }
        $sheet->setCellValue($L($absentCol).'7', 'Total for the Month')->mergeCells($L($absentCol).'7:'.$L($tardyCol).'7');
        $sheet->setCellValue($L($absentCol).'8', 'ABSENT')->setCellValue($L($tardyCol).'8', 'TARDY');
        $sheet->setCellValue($L($remarksCol).'7', 'REMARKS')->mergeCells($L($remarksCol).'7:'.$L($remarksCol).'8');

        $row = 9;
        $dailyPresent = ['M' => array_fill(0, count($days), 0.0), 'F' => array_fill(0, count($days), 0.0)];
        foreach (['M' => 'MALE', 'F' => 'FEMALE'] as $sex => $label) {
            $n = 0;
            foreach ($enrollments->filter(fn (Enrollment $e) => $e->student?->sex === $sex) as $e) {
                $s = $e->student;
                $sheet->setCellValue("A{$row}", ++$n);
                $sheet->setCellValue("B{$row}", trim("{$s->last_name}, {$s->first_name} ".($s->middle_name ?? '')));
                $absent = 0.0;
                $tardy = 0;
                $excused = 0;
                foreach ($days as $i => $d) {
                    [$mark, $absentDays, $late, $isExcused] = $this->mark($sessions->get($d->toDateString()), $e->id);
                    $cell = $L(self::FIRST_DAY_COL + $i).$row;
                    if ($mark === null) {
                        continue; // no roll call that day, or the learner was not in it
                    }
                    $sheet->setCellValue($cell, $mark);
                    $absent += $absentDays;
                    $tardy += $late ? 1 : 0;
                    $excused += $isExcused ? 1 : 0;
                    $dailyPresent[$sex][$i] += 1 - $absentDays;
                }
                $sheet->setCellValue($L($absentCol).$row, $absent);
                $sheet->setCellValue($L($tardyCol).$row, $tardy);
                $sheet->setCellValue($L($remarksCol).$row, implode('; ', array_filter([
                    $e->status === 'transferred' ? 'Transferred out' : null,
                    $e->status === 'dropped' ? 'Dropped' : null,
                    $excused > 0 ? "Excused {$excused} day(s)" : null,
                ])));
                $row++;
            }
            $sheet->setCellValue("B{$row}", "{$label} | TOTAL Per Day");
            $this->dailyTotals($sheet, $sessions, $days, $dailyPresent[$sex], $row, $L);
            $sheet->getStyle("A{$row}:".$L($remarksCol).$row)->getFont()->setBold(true);
            $row++;
        }
        $sheet->setCellValue("B{$row}", 'Combined TOTAL PER DAY');
        $combined = array_map(fn ($m, $f) => $m + $f, $dailyPresent['M'], $dailyPresent['F']);
        $this->dailyTotals($sheet, $sessions, $days, $combined, $row, $L);
        $sheet->getStyle("A{$row}:".$L($remarksCol).$row)->getFont()->setBold(true);

        $this->style($sheet, $days, $sessions, $row, $L, $remarksCol);
        $this->summary($sheet, $row + 2, $enrollments, $days, $sessions, $combined);

        $path = tempnam(sys_get_temp_dir(), 'sf2').'.xlsx';
        (new Xlsx($book))->save($path);

        return $path;
    }

    /**
     * The day's mark for one learner: [cell text or null, absent days (0, 0.5, 1), tardy?, excused?].
     *
     * @param  EloquentCollection<int, AttendanceSession>|null  $daySessions
     * @return array{0: ?string, 1: float, 2: bool, 3: bool}
     */
    private function mark($daySessions, int $enrollmentId): array
    {
        if ($daySessions === null) {
            return [null, 0.0, false, false];
        }
        $whole = $daySessions->firstWhere('period', 'whole_day');
        $statuses = collect($whole ? [$whole] : $daySessions->all())
            ->map(fn (AttendanceSession $s) => $s->records->firstWhere('enrollment_id', $enrollmentId)?->status)
            ->filter()
            ->values();
        if ($statuses->isEmpty()) {
            return [null, 0.0, false, false];
        }
        $away = $statuses->filter(fn ($s) => in_array($s, ['absent', 'excused'], true))->count();
        $excused = $statuses->contains('excused');
        if ($away === $statuses->count()) {
            return [$statuses->every(fn ($s) => $s === 'excused') ? 'E' : 'x', 1.0, false, $excused];
        }
        if ($away > 0) {
            return ['½', 0.5, false, $excused];
        }

        return $statuses->contains('late') ? ['T', 0.0, true, false] : ['', 0.0, false, false];
    }

    /**
     * @param  Collection<int|string, EloquentCollection<int, AttendanceSession>>  $sessions
     * @param  list<CarbonImmutable>  $days
     * @param  list<float>  $present
     */
    private function dailyTotals(Worksheet $sheet, $sessions, array $days, array $present, int $row, \Closure $L): void
    {
        foreach ($days as $i => $d) {
            if ($sessions->has($d->toDateString())) {
                $sheet->setCellValue($L(self::FIRST_DAY_COL + $i).$row, $present[$i]);
            }
        }
    }

    private function header(Worksheet $sheet, Section $section, CarbonImmutable $month, string $lastCol): void
    {
        $sheet->setCellValue('A1', 'School Form 2 (SF2) Daily Attendance Report of Learners')->mergeCells("A1:{$lastCol}1");
        $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(14);
        $sheet->getStyle('A1')->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);
        $sheet->fromArray(['School ID', config('school.id'), 'School Year', $section->schoolYear->name, 'Report for the Month of', $month->format('F Y')], null, 'B3');
        $sheet->fromArray(['Name of School', config('school.name'), 'Grade Level', $section->grade_level, 'Section', $section->name], null, 'B4');
        $sheet->fromArray(['Adviser', $section->adviser->name ?? ''], null, 'B5');
        foreach (['B3', 'D3', 'F3', 'B4', 'D4', 'F4', 'B5'] as $label) {
            $sheet->getStyle($label)->getFont()->setBold(true);
        }
        $sheet->getColumnDimension('A')->setWidth(5);
        $sheet->getColumnDimension('B')->setWidth(38);
    }

    /**
     * @param  list<CarbonImmutable>  $days
     * @param  Collection<int|string, EloquentCollection<int, AttendanceSession>>  $sessions
     */
    private function style(Worksheet $sheet, array $days, $sessions, int $lastRow, \Closure $L, int $remarksCol): void
    {
        $range = 'A7:'.$L($remarksCol).$lastRow;
        $sheet->getStyle($range)->getBorders()->getAllBorders()->setBorderStyle(Border::BORDER_THIN);
        $sheet->getStyle('A7:'.$L($remarksCol).'8')->getFont()->setBold(true);
        $sheet->getStyle('A7:'.$L($remarksCol).'8')->getAlignment()->setWrapText(true)->setHorizontal(Alignment::HORIZONTAL_CENTER)->setVertical(Alignment::VERTICAL_CENTER);
        $sheet->getStyle('C9:'.$L($remarksCol - 1).$lastRow)->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);
        $sheet->getColumnDimension($L($remarksCol))->setWidth(24);
        foreach ($days as $i => $d) {
            if (! $sessions->has($d->toDateString())) {
                $col = $L(self::FIRST_DAY_COL + $i);
                $sheet->getStyle("{$col}9:{$col}{$lastRow}")->getFill()->setFillType(Fill::FILL_SOLID)->getStartColor()->setRGB('D9D9D9');
            }
        }
        $sheet->freezePane('C9');
    }

    /**
     * @param  Collection<int, Enrollment>  $enrollments
     * @param  list<CarbonImmutable>  $days
     * @param  Collection<int|string, EloquentCollection<int, AttendanceSession>>  $sessions
     * @param  list<float>  $combined
     */
    private function summary(Worksheet $sheet, int $row, $enrollments, array $days, $sessions, array $combined): void
    {
        $schoolDays = collect($days)->filter(fn (CarbonImmutable $d) => $sessions->has($d->toDateString()))->count();
        $active = $enrollments->where('status', 'active');
        $count = fn (string $sex) => $active->filter(fn (Enrollment $e) => $e->student?->sex === $sex)->count();
        $total = $active->count();
        $ada = $schoolDays > 0 ? round(array_sum($combined) / $schoolDays, 2) : 0;

        $sheet->setCellValue("B{$row}", 'Summary for the Month')->getStyle("B{$row}")->getFont()->setBold(true);
        $lines = [
            ['School days with a roll call', $schoolDays],
            ['Enrolment at the end of the month (M / F / Total)', "{$count('M')} / {$count('F')} / {$total}"],
            ['Average daily attendance', $ada],
            ['Percentage of attendance for the month', $total > 0 ? round($ada / $total * 100, 2).'%' : '0%'],
            ['Transferred out or dropped this month', $enrollments->where('status', '!=', 'active')->count()],
        ];
        foreach ($lines as $i => [$label, $value]) {
            $sheet->setCellValue('B'.($row + 1 + $i), $label)->setCellValue('C'.($row + 1 + $i), $value);
        }
        $legend = $row + 2 + count($lines);
        $sheet->setCellValue("B{$legend}", 'Legend: blank = present; x = absent; ½ = absent for half the day; T = tardy; E = excused (counted as absent); shaded = no roll call.');
        $sheet->setCellValue('B'.($legend + 1), 'Generated by Anecnotes on '.now()->format('F j, Y g:i A').'.');
    }
}
