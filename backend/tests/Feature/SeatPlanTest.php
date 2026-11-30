<?php

use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\Student;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom(); // Juan is at row 1, col 1
    $this->juan = Enrollment::where('student_id', $this->student->id)->sole();
    $this->ana = Enrollment::create([
        'section_id' => $this->section->id,
        'student_id' => Student::factory()->create(['first_name' => 'Ana'])->id,
        'seat_row' => 1, 'seat_col' => 2, 'enrolled_on' => '2026-06-15',
    ]);
    $this->url = "/api/v1/sections/{$this->section->id}/seat-plan";
});

function seat(Enrollment $e, ?int $row, ?int $col): array
{
    return ['enrollment_id' => $e->id, 'seat_row' => $row, 'seat_col' => $col];
}

it('lets the adviser swap two students and resize the grid', function () {
    Sanctum::actingAs($this->adviser);

    $this->putJson($this->url, ['seat_rows' => 5, 'seat_cols' => 8, 'seats' => [seat($this->juan, 1, 2), seat($this->ana, 1, 1)]])
        ->assertNoContent();

    expect($this->juan->fresh()->only(['seat_row', 'seat_col']))->toBe(['seat_row' => 1, 'seat_col' => 2])
        ->and($this->ana->fresh()->only(['seat_row', 'seat_col']))->toBe(['seat_row' => 1, 'seat_col' => 1])
        ->and($this->section->fresh()->only(['seat_rows', 'seat_cols']))->toBe(['seat_rows' => 5, 'seat_cols' => 8])
        ->and(AuditLog::where('action', 'seat_plan_saved')->count())->toBe(1);
});

it('unseats students who are left out or given no seat', function () {
    Sanctum::actingAs($this->adviser);

    $this->putJson($this->url, ['seats' => [seat($this->juan, null, null)]])->assertNoContent();

    expect($this->juan->fresh()->seat_row)->toBeNull()
        ->and($this->ana->fresh()->seat_row)->toBeNull();
});

it('rejects two students in one seat, seats outside the grid and half-given seats', function () {
    Sanctum::actingAs($this->adviser);

    $this->putJson($this->url, ['seats' => [seat($this->juan, 2, 2), seat($this->ana, 2, 2)]])
        ->assertUnprocessable()->assertJsonValidationErrors(['seats.1' => 'cannot share']);
    $this->putJson($this->url, ['seats' => [seat($this->juan, 7, 1)]])
        ->assertJsonValidationErrors(['seats.0' => 'outside the 6 × 7 grid']);
    $this->putJson($this->url, ['seat_rows' => 1, 'seats' => [seat($this->juan, 2, 1)]])
        ->assertJsonValidationErrors(['seats.0' => 'outside the 1 × 7 grid']);
    $this->putJson($this->url, ['seats' => [seat($this->juan, 2, null)]])
        ->assertJsonValidationErrors(['seats.0' => 'both a row and a column']);

    expect($this->juan->fresh()->only(['seat_row', 'seat_col']))->toBe(['seat_row' => 1, 'seat_col' => 1]); // unchanged
});

it('rejects students from other sections or no longer active', function () {
    Sanctum::actingAs($this->adviser);
    $this->ana->update(['status' => 'transferred']);

    $this->putJson($this->url, ['seats' => [seat($this->ana, 3, 3)]])
        ->assertJsonValidationErrors(['seats.0.enrollment_id' => 'not active in this section']);
});

it('lets admins arrange any section, but not other teachers or guidance', function () {
    Sanctum::actingAs(User::factory()->create());
    $this->putJson($this->url, ['seats' => []])->assertForbidden();

    Sanctum::actingAs(User::factory()->guidance()->create());
    $this->putJson($this->url, ['seats' => []])->assertForbidden();

    Sanctum::actingAs(User::factory()->admin()->create());
    $this->putJson($this->url, ['seats' => [seat($this->juan, 3, 3)]])->assertNoContent();
});

it('returns the seats with the section', function () {
    Sanctum::actingAs($this->adviser);

    $res = $this->getJson("/api/v1/sections/{$this->section->id}")->assertJsonPath('data.seat_rows', 6);

    // Order depends on the factory's random sex and surname, so find Juan by id.
    $juan = collect($res->json('data.enrollments'))->firstWhere('id', $this->juan->id);
    expect([$juan['seat_row'], $juan['seat_col']])->toBe([1, 1]);
});
