<?php

use App\Models\AiAnalysis;
use App\Models\Anecdote;
use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use App\Models\BehaviorFlag;
use App\Models\Enrollment;
use App\Models\Section;
use App\Models\Student;
use App\Models\User;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom();
    $this->other = Section::create(['school_year_id' => $this->section->school_year_id, 'grade_level' => 9, 'name' => 'Bonifacio']);

    $session = AttendanceSession::forceCreate([
        'id' => (string) Str::uuid(), 'section_id' => $this->section->id, 'taken_by' => $this->adviser->id,
        'session_date' => '2026-11-27', 'period' => 'am', 'device_started_at' => now(), 'server_received_at' => now(),
        'edit_window_ends_at' => now(),
    ]);
    foreach (['present', 'late', 'absent', 'present'] as $status) {
        AttendanceRecord::forceCreate([
            'id' => (string) Str::uuid(), 'attendance_session_id' => $session->id,
            'enrollment_id' => Enrollment::create(['section_id' => $this->section->id, 'student_id' => Student::factory()->create()->id, 'enrolled_on' => '2026-06-15'])->id,
            'status' => $status, 'device_updated_at' => now(), 'server_updated_at' => now(), 'updated_by' => $this->adviser->id,
        ]);
    }

    $mine = Anecdote::factory()->create(['student_id' => $this->student->id, 'author_id' => $this->adviser->id,
        'section_id' => $this->section->id, 'occurred_at' => '2026-11-20 08:00:00']);
    AiAnalysis::create(['anecdote_id' => $mine->id, 'kind' => 'classification', 'provider' => 'groq', 'model' => 'm', 'outcome' => 'ok',
        'category' => 'bullying', 'severity' => 'low', 'confidence' => 0.9, 'input_sha256' => str_repeat('a', 64), 'latency_ms' => 5]);
    Anecdote::factory()->create(['student_id' => $this->student->id, 'author_id' => $this->adviser->id,
        'section_id' => $this->other->id, 'occurred_at' => '2026-11-21 08:00:00']);

    BehaviorFlag::forceCreate(['student_id' => $this->student->id, 'category' => 'bullying', 'trigger' => 'count_rule',
        'anecdote_count' => 3, 'window_start' => '2026-11-01', 'window_end' => '2026-11-30']);
});

it('gives guidance counts across all sections', function () {
    Sanctum::actingAs(User::factory()->guidance()->create());

    $this->getJson('/api/v1/stats')->assertOk()
        ->assertJsonPath('data.attendance.0.month', '2026-11')
        ->assertJsonPath('data.attendance.0.absent', 1)
        ->assertJsonPath('data.attendance.0.rate', 0.75)
        ->assertJsonCount(2, 'data.anecdotes')
        ->assertJsonPath('data.flags', ['pending' => 1, 'confirmed' => 0, 'dismissed' => 0])
        ->assertJsonCount(1, 'data.flags_by_month');
});

it('limits an adviser to the sections they advise', function () {
    Sanctum::actingAs($this->adviser);

    $this->getJson('/api/v1/stats')->assertOk()
        ->assertJsonCount(1, 'data.attendance')
        ->assertJsonPath('data.anecdotes', [['month' => '2026-11', 'category' => 'bullying', 'count' => 1]])
        ->assertJsonPath('data.flags.pending', 1);
});

it('shows a teacher who advises nothing an empty dashboard', function () {
    Sanctum::actingAs(User::factory()->create());

    $this->getJson('/api/v1/stats')->assertOk()
        ->assertJsonCount(0, 'data.attendance')
        ->assertJsonCount(0, 'data.anecdotes')
        ->assertJsonPath('data.flags.pending', 0);
});

it('ranks the most common categories of the last 30 days and filters by section', function () {
    $this->travelTo('2026-11-30 09:00:00');
    Sanctum::actingAs(User::factory()->guidance()->create());

    $this->getJson('/api/v1/stats')->assertOk()
        ->assertJsonCount(2, 'data.sections')
        ->assertJsonCount(2, 'data.top_categories')
        ->assertJsonPath('data.section_id', null);

    $this->getJson("/api/v1/stats?section_id={$this->section->id}")->assertOk()
        ->assertJsonPath('data.top_categories', [['category' => 'bullying', 'count' => 1]])
        ->assertJsonPath('data.section_id', $this->section->id);
});

it('refuses a section the adviser does not advise', function () {
    Sanctum::actingAs($this->adviser);

    $this->getJson("/api/v1/stats?section_id={$this->other->id}")->assertForbidden();
});
