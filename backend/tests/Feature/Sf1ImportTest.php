<?php

use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\SchoolYear;
use App\Models\Section;
use App\Models\Student;
use App\Models\User;
use App\Services\Sf1\Sf1SampleWriter;
use Illuminate\Http\UploadedFile;
use Laravel\Sanctum\Sanctum;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;

beforeEach(function () {
    $this->year = SchoolYear::create(['name' => '2026-2027', 'starts_on' => '2026-06-15', 'ends_on' => '2027-04-02', 'is_current' => true]);
    $this->admin = User::factory()->admin()->create();
    $this->adviser = User::factory()->create();
});

/** A synthetic SF1 in the LIS layout (one combined name cell). */
function sampleSf1(int $males = 3, int $females = 2, string $section = 'Sampaguita'): UploadedFile
{
    $path = tempnam(sys_get_temp_dir(), 'sf1').'.xlsx';
    app(Sf1SampleWriter::class)->write($path, 8, $section, '2026-2027', $males, $females);

    return new UploadedFile($path, 'sf1.xlsx', null, null, true);
}

/**
 * An SF1 with separate name columns and a two-row header.
 *
 * @param  list<list<mixed>>  $rows
 */
function splitNameSf1(array $rows): UploadedFile
{
    $book = new Spreadsheet;
    $sheet = $book->getActiveSheet();
    $sheet->fromArray(['Grade Level:', 'Grade 7', null, 'Section:', 'Ilang-Ilang'], null, 'A2');
    $sheet->fromArray(['LRN', 'NAME', null, null, 'SEX', 'BIRTH DATE'], null, 'A4');
    $sheet->fromArray([null, 'Last Name', 'First Name', 'Middle Name'], null, 'A5');
    $sheet->fromArray($rows, null, 'A6');
    $path = tempnam(sys_get_temp_dir(), 'sf1').'.xlsx';
    (new Xlsx($book))->save($path);

    return new UploadedFile($path, 'sf1.xlsx', null, null, true);
}

it('previews an SF1 without saving anything', function () {
    Sanctum::actingAs($this->admin);

    $this->post('/api/v1/imports/sf1', ['file' => sampleSf1(), 'adviser_id' => $this->adviser->id])
        ->assertOk()
        ->assertJsonPath('section.grade_level', 8)
        ->assertJsonPath('section.name', 'Sampaguita')
        ->assertJsonPath('section.exists', false)
        ->assertJsonPath('file_school_year', '2026-2027')
        ->assertJsonPath('to_add', 5)
        ->assertJsonPath('already_present', 0)
        ->assertJsonPath('errors', [])
        ->assertJsonCount(5, 'learners')
        ->assertJsonPath('learners.0.status', 'new');

    expect(Student::count())->toBe(0)->and(Section::count())->toBe(0);
});

it('imports on confirm, and re-importing the same file creates no duplicates', function () {
    Sanctum::actingAs($this->admin);

    $id = $this->post('/api/v1/imports/sf1', ['file' => sampleSf1(), 'adviser_id' => $this->adviser->id])->json('import_id');
    $this->postJson("/api/v1/imports/sf1/{$id}/confirm")
        ->assertOk()
        ->assertJson(['section_created' => true, 'students_created' => 5, 'enrollments_created' => 5, 'transferred' => 0]);

    $section = Section::sole();
    expect($section->adviser_id)->toBe($this->adviser->id)
        ->and($section->label())->toBe('8-Sampaguita')
        ->and(Enrollment::where('section_id', $section->id)->count())->toBe(5)
        ->and(Student::where('lrn', '999900001001')->value('last_name'))->not->toBe('')
        ->and(AuditLog::where('action', 'sf1_imported')->count())->toBe(1);

    $again = $this->post('/api/v1/imports/sf1', ['file' => sampleSf1()])
        ->assertJsonPath('to_add', 0)
        ->assertJsonPath('already_present', 5)
        ->assertJsonPath('section.exists', true)
        ->json('import_id');
    $this->postJson("/api/v1/imports/sf1/{$again}/confirm")
        ->assertJson(['section_created' => false, 'students_created' => 0, 'enrollments_created' => 0]);

    expect(Student::count())->toBe(5)->and(Enrollment::count())->toBe(5);
});

it('reads separate name columns and reports bad rows by row number', function () {
    Sanctum::actingAs($this->admin);

    $file = splitNameSf1([
        ['999900000001', 'NAMOC', 'JOSE', 'REYES', 'Male', '06/15/2013'],
        ['12345', 'Cruz', 'Ana', '', 'F', '01/02/2013'],
        ['999900000001', 'Lim', 'Bea', '', 'F', '01/02/2013'],
        ['999900000003', 'Tan', 'Joy', '', 'X', '01/02/2013'],
        ['999900000004', 'Uy', 'Kim', '', 'F', 'soon'],
        [null, '<=== TOTAL MALE', null, null, null, null],
        ['999900000005', 'Go', 'Liza', 'Sy', 'F', '2013-03-04'],
    ]);

    $this->post('/api/v1/imports/sf1', ['file' => $file])
        ->assertOk()
        ->assertJsonPath('section.grade_level', 7)
        ->assertJsonPath('section.name', 'Ilang-Ilang')
        ->assertJsonPath('to_add', 2)
        ->assertJsonPath('learners.0.name', 'Namoc, Jose Reyes')
        ->assertJsonPath('learners.0.sex', 'M')
        ->assertJsonPath('learners.0.birthdate', '2013-06-15')
        ->assertJsonPath('learners.1.birthdate', '2013-03-04')
        ->assertJsonPath('errors', [
            ['row' => 7, 'message' => 'LRN must be 12 digits.'],
            ['row' => 8, 'message' => 'LRN 999900000001 appears twice (also on row 6).'],
            ['row' => 9, 'message' => 'Sex must be M or F.'],
            ['row' => 10, 'message' => 'Birth date is missing or not a date.'],
        ]);
});

it('marks a student transferred when imported into another section of the same year', function () {
    Sanctum::actingAs($this->admin);
    $first = $this->post('/api/v1/imports/sf1', ['file' => sampleSf1(1, 0, 'Rizal')])->json('import_id');
    $this->postJson("/api/v1/imports/sf1/{$first}/confirm")->assertOk();

    $second = $this->post('/api/v1/imports/sf1', ['file' => sampleSf1(1, 0, 'Mabini')])->json('import_id');
    $this->postJson("/api/v1/imports/sf1/{$second}/confirm")->assertJson(['students_created' => 0, 'transferred' => 1]);

    $student = Student::sole();
    expect($student->currentEnrollment?->section->name)->toBe('Mabini')
        ->and($student->enrollments()->where('status', 'transferred')->count())->toBe(1);
});

it('rejects a file that is not an SF1', function () {
    Sanctum::actingAs($this->admin);
    $book = new Spreadsheet;
    $book->getActiveSheet()->fromArray([['Item', 'Price'], ['Pencil', 10]]);
    $path = tempnam(sys_get_temp_dir(), 'x').'.xlsx';
    (new Xlsx($book))->save($path);

    $this->postJson('/api/v1/imports/sf1', ['file' => new UploadedFile($path, 'prices.xlsx', null, null, true)])
        ->assertUnprocessable()
        ->assertJsonValidationErrors(['file' => 'no "LRN" column header']);
});

it('asks for the section when the file does not name it', function () {
    Sanctum::actingAs($this->admin);
    $book = new Spreadsheet;
    $book->getActiveSheet()->fromArray([['LRN', 'Last Name', 'First Name', 'Sex', 'Birth Date'], ['999900000001', 'Go', 'Liza', 'F', '01/02/2013']]);
    $path = tempnam(sys_get_temp_dir(), 'x').'.xlsx';
    (new Xlsx($book))->save($path);
    $file = fn () => new UploadedFile($path, 'list.xlsx', null, null, true);

    $this->postJson('/api/v1/imports/sf1', ['file' => $file()])
        ->assertUnprocessable()
        ->assertJsonValidationErrors(['grade_level', 'section_name']);

    $this->postJson('/api/v1/imports/sf1', ['file' => $file(), 'grade_level' => 9, 'section_name' => 'Rosal'])
        ->assertOk()
        ->assertJsonPath('section.name', 'Rosal');
});

it('lets only admins import, and only the uploader confirm', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/imports/sf1', ['file' => sampleSf1()])->assertForbidden();

    Sanctum::actingAs($this->admin);
    $id = $this->post('/api/v1/imports/sf1', ['file' => sampleSf1()])->json('import_id');

    Sanctum::actingAs(User::factory()->admin()->create());
    $this->postJson("/api/v1/imports/sf1/{$id}/confirm")->assertNotFound();

    expect(Student::count())->toBe(0);
});
