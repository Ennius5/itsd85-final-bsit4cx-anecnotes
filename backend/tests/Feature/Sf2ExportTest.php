<?php

use App\Models\AttendanceSession;
use App\Models\Enrollment;
use App\Models\Student;
use App\Models\User;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use PhpOffice\PhpSpreadsheet\IOFactory;
use PhpOffice\PhpSpreadsheet\Worksheet\Worksheet;

beforeEach(function () {
    [$this->adviser, $this->section, $juan] = classroom();
    $juan->update(['sex' => 'M', 'last_name' => 'Dela Cruz', 'first_name' => 'Juan']);
    $ana = Student::factory()->create(['sex' => 'F', 'last_name' => 'Reyes', 'first_name' => 'Ana']);
    Enrollment::create(['section_id' => $this->section->id, 'student_id' => $ana->id, 'enrolled_on' => '2026-06-15']);
    $this->juan = Enrollment::where('student_id', $juan->id)->sole();
    $this->ana = Enrollment::where('student_id', $ana->id)->sole();
});

/** A roll call on a date: [enrollment id => status]. */
function takeRollCall(object $t, string $date, array $marks, string $period = 'whole_day'): void
{
    $s = AttendanceSession::create([
        'id' => (string) Str::uuid(), 'section_id' => $t->section->id, 'taken_by' => $t->adviser->id,
        'session_date' => $date, 'period' => $period, 'device_started_at' => "{$date} 07:30", 'server_received_at' => "{$date} 07:30",
        'edit_window_ends_at' => "{$date} 07:45",
    ]);
    foreach ($marks as $enrollmentId => $status) {
        $s->records()->create(['id' => (string) Str::uuid(), 'enrollment_id' => $enrollmentId, 'status' => $status,
            'device_updated_at' => "{$date} 07:30", 'server_updated_at' => "{$date} 07:30", 'updated_by' => $t->adviser->id]);
    }
}

function sf2Sheet(string $content): Worksheet
{
    $path = tempnam(sys_get_temp_dir(), 'sf2t').'.xlsx';
    file_put_contents($path, $content);

    return IOFactory::load($path)->getActiveSheet();
}

/** Finds the row whose column B starts with $text. */
function rowOf(Worksheet $sheet, string $text): int
{
    foreach ($sheet->getRowIterator() as $row) {
        if (str_starts_with((string) $sheet->getCell('B'.$row->getRowIndex())->getValue(), $text)) {
            return $row->getRowIndex();
        }
    }
    throw new RuntimeException("No row starting with {$text}");
}

it('exports the month in the SF2 layout with marks, totals and the summary', function () {
    // November 2026: Mon 2 is column C, Tue 3 is D, Wed 4 is E.
    takeRollCall($this, '2026-11-02', [$this->juan->id => 'absent', $this->ana->id => 'present']);
    takeRollCall($this, '2026-11-03', [$this->juan->id => 'late', $this->ana->id => 'excused']);
    takeRollCall($this, '2026-11-04', [$this->juan->id => 'absent', $this->ana->id => 'present'], 'am');
    takeRollCall($this, '2026-11-04', [$this->juan->id => 'present', $this->ana->id => 'present'], 'pm');

    Sanctum::actingAs($this->adviser);
    $res = $this->get("/api/v1/sections/{$this->section->id}/sf2?month=2026-11")->assertOk();
    expect($res->headers->get('content-disposition'))->toContain('SF2_8-Rizal_2026-11.xlsx');

    $sheet = sf2Sheet($res->streamedContent());
    expect($sheet->getCell('C4')->getValue())->toBe('Day Village National High School')
        ->and($sheet->getCell('G3')->getValue())->toBe('November 2026')
        ->and($sheet->getCell('C7')->getValue())->toBe(2)
        ->and($sheet->getCell('C8')->getValue())->toBe('M');

    $juan = rowOf($sheet, 'Dela Cruz, Juan');
    $ana = rowOf($sheet, 'Reyes, Ana');
    expect([$sheet->getCell("C{$juan}")->getValue(), $sheet->getCell("D{$juan}")->getValue(), $sheet->getCell("E{$juan}")->getValue()])
        ->toBe(['x', 'T', '½'])
        ->and($sheet->getCell("D{$ana}")->getValue())->toBe('E');

    // 21 weekdays in November 2026 → day columns C..W, then ABSENT (X), TARDY (Y), REMARKS (Z).
    expect($sheet->getCell('X8')->getValue())->toBe('ABSENT')
        ->and((float) $sheet->getCell("X{$juan}")->getValue())->toBe(1.5)
        ->and($sheet->getCell("Y{$juan}")->getValue())->toBe(1)
        ->and((float) $sheet->getCell("X{$ana}")->getValue())->toBe(1.0)
        ->and($sheet->getCell("Z{$ana}")->getValue())->toBe('Excused 1 day(s)');

    $combined = rowOf($sheet, 'Combined TOTAL PER DAY');
    expect((float) $sheet->getCell("C{$combined}")->getValue())->toBe(1.0)
        ->and((float) $sheet->getCell("E{$combined}")->getValue())->toBe(1.5)
        ->and($sheet->getCell("F{$combined}")->getValue())->toBeNull(); // Thursday: no roll call

    $summary = rowOf($sheet, 'School days with a roll call');
    expect($sheet->getCell("C{$summary}")->getValue())->toBe(3)
        ->and($sheet->getCell('C'.($summary + 1))->getValue())->toBe('1 / 1 / 2')
        ->and((float) $sheet->getCell('C'.($summary + 2))->getValue())->toBe(1.17);
});

it('gives a short-lived signed link that works without a token', function () {
    Sanctum::actingAs($this->adviser);
    $url = $this->getJson("/api/v1/sections/{$this->section->id}/sf2-link?month=2026-11")->assertOk()->json('url');
    expect($url)->toStartWith('/api/v1/sf2-download/');

    app('auth')->forgetGuards();
    $this->flushHeaders();
    $this->get($url)->assertOk()->assertDownload('SF2_8-Rizal_2026-11.xlsx');
    $this->get(str_replace('month=2026-11', 'month=2026-10', $url))->assertForbidden(); // tampered

    $this->travel(6)->minutes();
    $this->get($url)->assertForbidden(); // expired
});

it('lets only the adviser and admins export', function () {
    Sanctum::actingAs(User::factory()->guidance()->create());
    $this->get("/api/v1/sections/{$this->section->id}/sf2?month=2026-11")->assertForbidden();
    $this->getJson("/api/v1/sections/{$this->section->id}/sf2-link?month=2026-11")->assertForbidden();

    Sanctum::actingAs(User::factory()->admin()->create());
    $this->get("/api/v1/sections/{$this->section->id}/sf2?month=2026-11")->assertOk();
    $this->getJson("/api/v1/sections/{$this->section->id}/sf2?month=Nov")->assertJsonValidationErrors('month');
});
