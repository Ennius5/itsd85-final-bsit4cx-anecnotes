<?php

use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\Section;
use App\Models\Student;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom();
    $this->other = Section::create(['school_year_id' => $this->section->school_year_id, 'grade_level' => 7, 'name' => 'Mabini']);
    $this->admin = User::factory()->admin()->create();
});

/** Enrolls a new student in the section. */
function enrolled(Section $section, array $attrs, string $status = 'active'): Student
{
    $student = Student::factory()->create($attrs);
    Enrollment::create(['section_id' => $section->id, 'student_id' => $student->id, 'status' => $status, 'enrolled_on' => '2026-06-15']);

    return $student;
}

it('lists all sections for admin and guidance, by grade, with counts and advisers', function () {
    Sanctum::actingAs(User::factory()->guidance()->create());

    $this->getJson('/api/v1/sections')
        ->assertOk()
        ->assertJsonCount(2, 'data')
        ->assertJsonPath('data.0.label', '7-Mabini')
        ->assertJsonPath('data.0.adviser', null)
        ->assertJsonPath('data.1.label', '8-Rizal')
        ->assertJsonPath('data.1.student_count', 1)
        ->assertJsonPath('data.1.adviser.name', $this->adviser->name)
        ->assertJsonPath('data.1.school_year', '2026-2027');
});

it('shows a teacher only the sections they advise', function () {
    Sanctum::actingAs($this->adviser);
    $this->getJson('/api/v1/sections')->assertJsonCount(1, 'data')->assertJsonPath('data.0.name', 'Rizal');

    Sanctum::actingAs(User::factory()->create());
    $this->getJson('/api/v1/sections')->assertJsonCount(0, 'data');
});

it('lists a section\'s students males first, then females, by surname, inactive last', function () {
    enrolled($this->section, ['last_name' => 'Abad', 'first_name' => 'Ana', 'sex' => 'F']);
    enrolled($this->section, ['last_name' => 'Bautista', 'first_name' => 'Ben', 'sex' => 'M']);
    enrolled($this->section, ['last_name' => 'Aquino', 'first_name' => 'Al', 'sex' => 'M'], 'transferred');
    $this->student->update(['sex' => 'M']); // Dela Cruz, Juan

    Sanctum::actingAs($this->adviser);
    $res = $this->getJson("/api/v1/sections/{$this->section->id}")->assertOk()->assertJsonPath('data.student_count', 3);

    expect(collect($res->json('data.enrollments'))->map(fn ($e) => $e['student']['last_name'].':'.$e['status'])->all())
        ->toBe(['Bautista:active', 'Dela Cruz:active', 'Abad:active', 'Aquino:transferred']);
});

it('hides a section from teachers who do not advise it', function () {
    Sanctum::actingAs(User::factory()->create());
    $this->getJson("/api/v1/sections/{$this->section->id}")->assertForbidden();
});

it('lets an admin create, rename, assign an adviser and delete a section', function () {
    Sanctum::actingAs($this->admin);

    $id = $this->postJson('/api/v1/sections', ['grade_level' => 9, 'name' => 'Rosal'])
        ->assertCreated()->assertJsonPath('data.label', '9-Rosal')->json('data.id');
    $this->postJson('/api/v1/sections', ['grade_level' => 9, 'name' => 'Rosal'])->assertJsonValidationErrors('name');

    $this->patchJson("/api/v1/sections/{$id}", ['name' => 'Rosal A', 'adviser_id' => $this->adviser->id])
        ->assertOk()
        ->assertJsonPath('data.name', 'Rosal A')
        ->assertJsonPath('data.adviser.id', $this->adviser->id);

    $this->deleteJson("/api/v1/sections/{$id}")->assertNoContent();
    expect(Section::find($id))->toBeNull()
        ->and(Section::withTrashed()->find($id))->not->toBeNull()
        ->and(AuditLog::where('auditable_type', 'section')->pluck('action')->all())->toBe(['created', 'updated', 'deleted']);
});

it('blocks section changes by non-admins', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/sections', ['grade_level' => 9, 'name' => 'Rosal'])->assertForbidden();
    $this->patchJson("/api/v1/sections/{$this->section->id}", ['name' => 'X'])->assertForbidden();
    $this->deleteJson("/api/v1/sections/{$this->section->id}")->assertForbidden();
});

it('lets an admin add a student to a section and move them, keeping history', function () {
    Sanctum::actingAs($this->admin);

    $id = $this->postJson('/api/v1/students', [
        'lrn' => '999900000777', 'last_name' => 'Go', 'first_name' => 'Liza', 'sex' => 'F',
        'birthdate' => '2013-03-04', 'section_id' => $this->section->id,
    ])->assertCreated()->assertJsonPath('data.section', '8-Rizal')->json('data.id');

    $this->patchJson("/api/v1/students/{$id}", ['section_id' => $this->other->id, 'first_name' => 'Eliza'])
        ->assertOk()
        ->assertJsonPath('data.section', '7-Mabini')
        ->assertJsonPath('data.first_name', 'Eliza');

    expect(Enrollment::where('student_id', $id)->orderBy('id')->pluck('status')->all())->toBe(['transferred', 'active']);

    $this->patchJson("/api/v1/students/{$id}", ['enrollment_status' => 'dropped'])->assertOk()->assertJsonPath('data.section', null);
    $this->postJson('/api/v1/students', ['lrn' => '999900000777', 'last_name' => 'X', 'first_name' => 'Y', 'sex' => 'M', 'birthdate' => '2013-01-01'])
        ->assertJsonValidationErrors('lrn');
});

it('soft-deletes a student and blocks student changes by non-admins', function () {
    Sanctum::actingAs($this->adviser);
    $this->patchJson("/api/v1/students/{$this->student->id}", ['first_name' => 'X'])->assertForbidden();

    Sanctum::actingAs($this->admin);
    $this->deleteJson("/api/v1/students/{$this->student->id}")->assertNoContent();
    expect(Student::withTrashed()->find($this->student->id)?->trashed())->toBeTrue();
});

it('lists staff for the adviser picker, admins only', function () {
    Sanctum::actingAs($this->admin);
    $this->getJson('/api/v1/users?role=teacher')->assertOk()->assertJsonPath('data.0.id', $this->adviser->id);

    Sanctum::actingAs($this->adviser);
    $this->getJson('/api/v1/users')->assertForbidden();
});
