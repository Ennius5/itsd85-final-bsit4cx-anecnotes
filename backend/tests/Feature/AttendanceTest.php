<?php

use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    Carbon::setTestNow('2026-11-30 07:30:00');
    [$this->adviser, $this->section, $this->student] = classroom();
    $this->enrollment = Enrollment::where('student_id', $this->student->id)->sole();
    $this->sessionId = (string) Str::uuid();
});

afterEach(fn () => Carbon::setTestNow());

/** A roll call body; the device clock defaults to the server clock. */
function rollCall(object $t, string $status = 'present', ?string $deviceTime = null, array $extra = []): array
{
    return [
        'id' => $t->sessionId,
        'section_id' => $t->section->id,
        'session_date' => '2026-11-30',
        'period' => 'am',
        'device_time' => $deviceTime ?? now()->toIso8601String(),
        'records' => [['id' => (string) Str::uuid(), 'enrollment_id' => $t->enrollment->id, 'status' => $status]],
    ] + $extra;
}

it('saves a roll call with both clocks and a 15-minute window', function () {
    Sanctum::actingAs($this->adviser);

    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'late'))
        ->assertCreated()
        ->assertJsonPath('data.id', $this->sessionId)
        ->assertJsonPath('data.edit_window_ends_at', '2026-11-30T07:45:00+00:00')
        ->assertJsonPath('data.clock_skew', false)
        ->assertJsonPath('data.counts', ['present' => 0, 'absent' => 0, 'late' => 1, 'excused' => 0])
        ->assertJsonPath('data.records.0.status', 'late');

    expect(AttendanceSession::sole()->server_received_at->toIso8601String())->toBe('2026-11-30T07:30:00+00:00');
});

it('is idempotent: resending the same roll call creates nothing new', function () {
    Sanctum::actingAs($this->adviser);
    $body = rollCall($this, 'absent');

    $this->postJson('/api/v1/attendance-sessions', $body)->assertCreated();
    $this->postJson('/api/v1/attendance-sessions', $body)->assertOk();

    expect(AttendanceSession::count())->toBe(1)
        ->and(AttendanceRecord::count())->toBe(1)
        ->and(AuditLog::where('action', 'attendance_edited')->count())->toBe(0); // nothing changed
});

it('lets the adviser correct within 15 minutes, logging old and new marks', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'absent'))->assertCreated();

    Carbon::setTestNow('2026-11-30 07:44:00');
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'late'))->assertOk()->assertJsonPath('data.records.0.status', 'late');

    $log = AuditLog::where('action', 'attendance_edited')->sole();
    expect($log->old_values)->toBe(['statuses' => [$this->enrollment->id => 'absent']])
        ->and($log->new_values)->toBe(['statuses' => [$this->enrollment->id => 'late']]);
});

it('treats a second roll call for the same slot as an edit of the first', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'absent'))->assertCreated();

    $other = rollCall($this, 'present');
    $other['id'] = (string) Str::uuid();
    $this->postJson('/api/v1/attendance-sessions', $other)->assertOk()->assertJsonPath('data.id', $this->sessionId);

    expect(AttendanceSession::count())->toBe(1);
});

it('refuses the adviser after the window and requires a reason from the admin', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'absent'))->assertCreated();

    Carbon::setTestNow('2026-11-30 07:46:00');
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'present'))
        ->assertForbidden()
        ->assertJsonPath('message', 'The 15-minute correction window for this roll call has closed. Ask an admin to change it.');

    Sanctum::actingAs(User::factory()->admin()->create());
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'excused'))->assertJsonValidationErrors('reason');
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'excused', null, ['reason' => 'Medical certificate shown.']))
        ->assertOk()
        ->assertJsonPath('data.records.0.status', 'excused');

    expect(AuditLog::where('action', 'attendance_edited')->sole()->new_values)
        ->toMatchArray(['reason' => 'Medical certificate shown.', 'after_window' => true]);
});

it('measures the window by the phone clock, for saves synced late from offline', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'absent', '2026-11-30T07:00:00+00:00'))->assertCreated();

    // Edited at 07:10 on the phone, but it reached the server at 07:30.
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'late', '2026-11-30T07:10:00+00:00'))->assertOk();
});

it('does not flag a roll call that was queued offline and synced late', function () {
    Sanctum::actingAs($this->adviser);

    // Taken at 07:00 by a correct clock, sent when the phone came back online at 09:30 (now).
    $this->travelTo('2026-11-30 09:30:00');
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'present', '2026-11-30T07:00:00+00:00', ['device_sent_at' => '2026-11-30T09:30:05+00:00']))
        ->assertCreated()
        ->assertJsonPath('data.clock_skew', false);
});

it('flags a phone clock more than 10 minutes off', function () {
    Sanctum::actingAs($this->adviser);

    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'present', '2026-11-30T08:00:00+00:00'))
        ->assertCreated()
        ->assertJsonPath('data.clock_skew', true);
});

it('allows only the adviser and admins to take attendance, and checks the students', function () {
    Sanctum::actingAs(User::factory()->create());
    $this->postJson('/api/v1/attendance-sessions', rollCall($this))->assertForbidden();

    Sanctum::actingAs(User::factory()->guidance()->create());
    $this->postJson('/api/v1/attendance-sessions', rollCall($this))->assertForbidden();

    Sanctum::actingAs($this->adviser);
    $body = rollCall($this);
    $body['records'][0]['enrollment_id'] = 999999;
    $this->postJson('/api/v1/attendance-sessions', $body)->assertJsonValidationErrors('records.0.enrollment_id');
});

it('lists a section\'s roll calls for the adviser and guidance, not other teachers', function () {
    Sanctum::actingAs($this->adviser);
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'late'))->assertCreated();

    $this->getJson("/api/v1/attendance-sessions?section_id={$this->section->id}&from=2026-11-30&to=2026-11-30")
        ->assertOk()
        ->assertJsonPath('data.0.taken_by.id', $this->adviser->id)
        ->assertJsonPath('data.0.records.0.status', 'late');

    Sanctum::actingAs(User::factory()->guidance()->create());
    $this->getJson("/api/v1/attendance-sessions?section_id={$this->section->id}")->assertOk()->assertJsonCount(1, 'data');

    Sanctum::actingAs(User::factory()->create());
    $this->getJson("/api/v1/attendance-sessions?section_id={$this->section->id}")->assertForbidden();
});

it('refuses a stale roll call from a phone found days later, with the current version', function () {
    Sanctum::actingAs($this->adviser);
    $this->travelTo('2026-11-30 07:30:00');
    $this->postJson('/api/v1/attendance-sessions', rollCall($this, 'present', '2026-11-30T07:30:00+00:00'))->assertCreated();

    // The lost phone took this roll call at 07:00 with another id and syncs five days later.
    $this->travelTo('2026-12-05 08:00:00');
    $stale = ['id' => (string) Str::uuid(), 'device_sent_at' => '2026-12-05T08:00:00+00:00'] + rollCall($this, 'absent', '2026-11-30T07:00:00+00:00');
    $this->postJson('/api/v1/attendance-sessions', $stale)
        ->assertStatus(409)
        ->assertJsonPath('current.records.0.status', 'present');

    // Choosing the phone version does not get around the closed window for an adviser.
    $this->postJson('/api/v1/attendance-sessions', $stale + ['force' => true])->assertForbidden();
    expect(AttendanceRecord::sole()->status)->toBe('present');
});
