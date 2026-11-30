<?php

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Support\Facades\Hash;

beforeEach(function () {
    $this->user = User::factory()->create(['password' => 'Old-Passw0rd!']);
    $this->token = $this->user->createToken('phone')->plainTextToken;
    $this->user->createToken('other browser');
});

it('changes the password and signs out the other sessions only', function () {
    $this->withToken($this->token)->postJson('/api/v1/auth/password', [
        'current_password' => 'Old-Passw0rd!', 'password' => 'New-Passw0rd-2026', 'password_confirmation' => 'New-Passw0rd-2026',
    ])->assertNoContent();

    expect(Hash::check('New-Passw0rd-2026', $this->user->fresh()->password))->toBeTrue()
        ->and($this->user->tokens()->pluck('name')->all())->toBe(['phone'])
        ->and(AuditLog::where('action', 'password_changed')->count())->toBe(1);
    $this->withToken($this->token)->getJson('/api/v1/auth/me')->assertOk();
});

it('rejects a wrong current password, a short one, a mismatch and the same password', function () {
    $post = fn (array $b) => $this->withToken($this->token)->postJson('/api/v1/auth/password', $b);

    $post(['current_password' => 'wrong', 'password' => 'New-Passw0rd-2026', 'password_confirmation' => 'New-Passw0rd-2026'])
        ->assertJsonValidationErrors('current_password');
    $post(['current_password' => 'Old-Passw0rd!', 'password' => 'short', 'password_confirmation' => 'short'])
        ->assertJsonValidationErrors('password');
    $post(['current_password' => 'Old-Passw0rd!', 'password' => 'New-Passw0rd-2026', 'password_confirmation' => 'other-one-2026'])
        ->assertJsonValidationErrors('password');
    $post(['current_password' => 'Old-Passw0rd!', 'password' => 'Old-Passw0rd!', 'password_confirmation' => 'Old-Passw0rd!'])
        ->assertJsonValidationErrors('password');

    expect(Hash::check('Old-Passw0rd!', $this->user->fresh()->password))->toBeTrue();
});
