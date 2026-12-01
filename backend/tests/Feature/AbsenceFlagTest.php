<?php

use App\Models\BehaviorFlag;
use App\Models\Enrollment;
use App\Models\User;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom(); // Juan
    $this->enrollment = Enrollment::where('student_id', $this->student->id)->sole();
    Sanctum::actingAs($this->adviser);
});

/** The adviser takes a roll call on [day] marking Juan [status]. */
function mark(object $t, string $day, string $status, string $period = 'whole_day'): void
{
    $t->travelTo("$day 07:30:00");
    $t->postJson('/api/v1/attendance-sessions', [
        'id' => (string) Str::uuid(), 'section_id' => $t->section->id, 'session_date' => $day, 'period' => $period,
        'device_time' => now()->toIso8601String(),
        'records' => [['id' => (string) Str::uuid(), 'enrollment_id' => $t->enrollment->id, 'status' => $status]],
    ])->assertSuccessful();
}

it('raises a flag on the third school day absent in a row, skipping the weekend', function () {
    mark($this, '2026-11-26', 'absent'); // Thu
    mark($this, '2026-11-27', 'absent'); // Fri
    expect(BehaviorFlag::count())->toBe(0);

    mark($this, '2026-11-30', 'absent'); // Mon (no roll calls on the weekend)
    $flag = BehaviorFlag::sole();
    expect($flag->trigger)->toBe('consecutive_absence')
        ->and($flag->anecdote_count)->toBe(3)
        ->and($flag->window_start->toDateString())->toBe('2026-11-26')
        ->and($flag->window_end->toDateString())->toBe('2026-11-30');

    mark($this, '2026-12-01', 'absent'); // the streak grows: same flag
    expect(BehaviorFlag::sole()->anecdote_count)->toBe(4);
});

it('is broken by present, late or excused, and needs every period of the day absent', function () {
    mark($this, '2026-11-25', 'absent');
    mark($this, '2026-11-26', 'excused');
    mark($this, '2026-11-27', 'absent');
    mark($this, '2026-11-30', 'absent', 'am');
    mark($this, '2026-11-30', 'present', 'pm');
    mark($this, '2026-12-01', 'absent');
    expect(BehaviorFlag::count())->toBe(0);
});

it('shows the streak on the student attendance card and the flag to guidance without an AI summary', function () {
    fakeAiProviders();
    foreach (['2026-11-26', '2026-11-27', '2026-11-30'] as $day) {
        mark($this, $day, 'absent');
    }
    $this->getJson("/api/v1/students/{$this->student->id}/attendance")
        ->assertJsonPath('data.absence_streak', 3)
        ->assertJsonPath('data.absence_streak_alert', 3);

    Sanctum::actingAs(User::factory()->guidance()->create());
    $this->getJson('/api/v1/behavior-flags/'.BehaviorFlag::sole()->id)->assertOk()
        ->assertJsonPath('data.trigger', 'consecutive_absence')
        ->assertJsonPath('data.summary', null);
});
