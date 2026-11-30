<?php

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    $this->admin = User::factory()->admin()->create();
    $this->teacher = User::factory()->create();
});

it('lets an admin create an account with a temporary password, audit-logged', function () {
    Sanctum::actingAs($this->admin);

    $this->postJson('/api/v1/users', ['name' => 'Jose Reyes', 'email' => 'jose@demo.anecnotes.test', 'role' => 'guidance', 'password' => 'Temp-Passw0rd-1'])
        ->assertCreated()
        ->assertJsonPath('data.role', 'guidance')
        ->assertJsonPath('data.is_active', true);

    $user = User::where('email', 'jose@demo.anecnotes.test')->sole();
    expect(Hash::check('Temp-Passw0rd-1', $user->password))->toBeTrue();
    $log = AuditLog::where('action', 'user_created')->sole();
    expect($log->new_values)->toMatchArray(['email' => 'jose@demo.anecnotes.test', 'role' => 'guidance'])
        ->and(json_encode($log->new_values))->not->toContain('Temp-Passw0rd');
});

it('revokes tokens at once when an account is deactivated', function () {
    $this->teacher->createToken('phone');
    Sanctum::actingAs($this->admin);

    $this->patchJson("/api/v1/users/{$this->teacher->id}", ['is_active' => false])
        ->assertOk()->assertJsonPath('data.is_active', false);

    expect($this->teacher->tokens()->count())->toBe(0)
        ->and(AuditLog::where('action', 'user_updated')->sole()->new_values)->toBe(['is_active' => false]);
});

it('revokes tokens when an account is locked, and unlocking lets them sign in again', function () {
    $this->teacher->createToken('phone');
    Sanctum::actingAs($this->admin);

    $this->patchJson("/api/v1/users/{$this->teacher->id}", ['locked_until' => now()->addDay()->toIso8601String()])->assertOk();
    expect($this->teacher->tokens()->count())->toBe(0)
        ->and($this->teacher->fresh()->canSignIn())->toBeFalse();

    $this->patchJson("/api/v1/users/{$this->teacher->id}", ['locked_until' => null])->assertOk();
    expect($this->teacher->fresh()->canSignIn())->toBeTrue();
});

it('resets a password, signing the user out everywhere', function () {
    $this->teacher->createToken('phone');
    Sanctum::actingAs($this->admin);

    $this->patchJson("/api/v1/users/{$this->teacher->id}", ['password' => 'New-Temp-Passw0rd'])->assertOk();

    expect(Hash::check('New-Temp-Passw0rd', $this->teacher->fresh()->password))->toBeTrue()
        ->and($this->teacher->tokens()->count())->toBe(0)
        ->and(AuditLog::where('action', 'user_password_reset')->count())->toBe(1);
});

it('does not let an admin lock out their own account', function () {
    Sanctum::actingAs($this->admin);

    $this->patchJson("/api/v1/users/{$this->admin->id}", ['is_active' => false])->assertStatus(422);
    expect($this->admin->fresh()->is_active)->toBeTrue();
});

it('refuses every /users write to non-admins', function () {
    Sanctum::actingAs($this->teacher);

    $this->postJson('/api/v1/users', ['name' => 'X', 'email' => 'x@demo.anecnotes.test', 'role' => 'teacher', 'password' => 'Temp-Passw0rd-1'])->assertForbidden();
    $this->patchJson("/api/v1/users/{$this->admin->id}", ['is_active' => false])->assertForbidden();
});
