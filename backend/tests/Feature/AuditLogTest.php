<?php

use App\Models\AuditLog;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    $this->admin = User::factory()->admin()->create();
    $this->teacher = User::factory()->create();
    AuditLog::forceCreate(['user_id' => $this->teacher->id, 'action' => 'created', 'auditable_type' => 'anecdote', 'auditable_id' => 'a1', 'new_values' => ['location' => 'Canteen'], 'ip_address' => '10.0.0.5', 'created_at' => '2026-11-20 08:00']);
    AuditLog::forceCreate(['user_id' => $this->admin->id, 'action' => 'sf2_exported', 'auditable_type' => 'section', 'auditable_id' => '5', 'created_at' => '2026-11-30 09:00']);
});

it('lists entries newest first with user, record, values, IP and time', function () {
    Sanctum::actingAs($this->admin);

    $this->getJson('/api/v1/audit-logs')
        ->assertOk()
        ->assertJsonPath('data.0.action', 'sf2_exported')
        ->assertJsonPath('data.1.user.name', $this->teacher->name)
        ->assertJsonPath('data.1.record', 'anecdote a1')
        ->assertJsonPath('data.1.new_values.location', 'Canteen')
        ->assertJsonPath('data.1.ip_address', '10.0.0.5')
        ->assertJsonPath('actions', ['created', 'sf2_exported']);
});

it('filters by user, date and action', function () {
    Sanctum::actingAs($this->admin);

    $this->getJson("/api/v1/audit-logs?user_id={$this->teacher->id}")->assertJsonCount(1, 'data')->assertJsonPath('data.0.action', 'created');
    $this->getJson('/api/v1/audit-logs?from=2026-11-25&to=2026-11-30')->assertJsonCount(1, 'data')->assertJsonPath('data.0.action', 'sf2_exported');
    $this->getJson('/api/v1/audit-logs?action=created')->assertJsonCount(1, 'data');
});

it('is for admins only', function () {
    Sanctum::actingAs($this->teacher);
    $this->getJson('/api/v1/audit-logs')->assertForbidden();
});
