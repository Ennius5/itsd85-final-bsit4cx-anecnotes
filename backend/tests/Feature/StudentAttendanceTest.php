<?php

use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use App\Models\Enrollment;
use App\Models\User;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom(); // Juan Dela Cruz
    $enrollment = Enrollment::where('student_id', $this->student->id)->sole();

    foreach (['2026-11-24' => 'present', '2026-11-25' => 'absent', '2026-11-26' => 'late', '2026-11-27' => 'present'] as $day => $status) {
        $session = AttendanceSession::forceCreate([
            'id' => (string) Str::uuid(), 'section_id' => $this->section->id, 'taken_by' => $this->adviser->id,
            'session_date' => $day, 'period' => 'am', 'device_started_at' => now(), 'server_received_at' => now(), 'edit_window_ends_at' => now(),
        ]);
        AttendanceRecord::forceCreate([
            'id' => (string) Str::uuid(), 'attendance_session_id' => $session->id, 'enrollment_id' => $enrollment->id,
            'status' => $status, 'device_updated_at' => now(), 'server_updated_at' => now(), 'updated_by' => $this->adviser->id,
        ]);
    }
    $this->travelTo('2026-11-30 09:00:00');
});

it('gives the adviser counts and the non-present days, newest first', function () {
    Sanctum::actingAs($this->adviser);

    $this->getJson("/api/v1/students/{$this->student->id}/attendance")->assertOk()
        ->assertJsonPath('data.counts', ['present' => 2, 'late' => 1, 'absent' => 1, 'excused' => 0])
        ->assertJsonPath('data.rate', 0.75)
        ->assertJsonPath('data.records', [
            ['date' => '2026-11-26', 'period' => 'am', 'status' => 'late', 'section' => $this->section->label()],
            ['date' => '2026-11-25', 'period' => 'am', 'status' => 'absent', 'section' => $this->section->label()],
        ]);
});

it('filters by date range for guidance', function () {
    Sanctum::actingAs(User::factory()->guidance()->create());

    $this->getJson("/api/v1/students/{$this->student->id}/attendance?from=2026-11-26&to=2026-11-30")->assertOk()
        ->assertJsonPath('data.counts.absent', 0)
        ->assertJsonPath('data.counts.late', 1);
});

it('refuses teachers who do not advise the student', function () {
    Sanctum::actingAs(User::factory()->create());

    $this->getJson("/api/v1/students/{$this->student->id}/attendance")->assertForbidden();
});
