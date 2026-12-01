<?php

use App\Models\Anecdote;
use App\Models\AuditLog;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    [$this->adviser, $this->section, $this->student] = classroom();
    $this->travelTo('2026-11-25 08:00:00');
    $this->anecdote = Anecdote::factory()->create([
        'student_id' => $this->student->id, 'author_id' => $this->adviser->id, 'section_id' => $this->section->id,
        'description' => 'Pushed a classmate during recess.',
    ]);
    $this->base = $this->anecdote->updated_at->toIso8601String();
    Sanctum::actingAs($this->adviser);
});

it('applies an offline edit when nothing changed since', function () {
    $this->travelTo('2026-11-25 09:00:00');
    $this->patchJson("/api/v1/anecdotes/{$this->anecdote->id}", ['location' => 'Canteen', 'base_updated_at' => $this->base])
        ->assertOk()->assertJsonPath('data.location', 'Canteen');
});

it('answers 409 with the current version when the anecdote changed after the phone loaded it', function () {
    $this->travelTo('2026-11-27 10:00:00');
    $this->patchJson("/api/v1/anecdotes/{$this->anecdote->id}", ['location' => 'Library'])->assertOk(); // edited online

    $this->travelTo('2026-11-30 10:00:00');
    $this->patchJson("/api/v1/anecdotes/{$this->anecdote->id}", ['location' => 'Canteen', 'base_updated_at' => $this->base])
        ->assertStatus(409)
        ->assertJsonPath('current.location', 'Library');
    expect($this->anecdote->fresh()->location)->toBe('Library');

    // The user picked the phone's version in the conflict screen.
    $this->patchJson("/api/v1/anecdotes/{$this->anecdote->id}", ['location' => 'Canteen', 'base_updated_at' => $this->base, 'force' => true])
        ->assertOk()->assertJsonPath('data.location', 'Canteen');
    expect(AuditLog::where('action', 'sync_conflict_overridden')->count())->toBe(1);
});

it('checks the version when resolving too', function () {
    $this->travelTo('2026-11-27 10:00:00');
    $this->patchJson("/api/v1/anecdotes/{$this->anecdote->id}", ['location' => 'Library'])->assertOk();
    Sanctum::actingAs(User::factory()->guidance()->create());

    $this->postJson("/api/v1/anecdotes/{$this->anecdote->id}/resolve", ['resolution_note' => 'Talked with both.', 'base_updated_at' => $this->base])
        ->assertStatus(409);
});
