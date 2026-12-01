<?php

use App\Models\User;

beforeEach(function () {
    $this->travelTo('2026-11-01 08:00:00');
    $this->user = User::factory()->create();
    $this->token = $this->user->createToken('Android app')->plainTextToken;
});

function me(object $t)
{
    return $t->withToken($t->token)->getJson('/api/v1/auth/me');
}

it('keeps a token working while it is used, however long ago it was issued', function () {
    foreach (range(1, 6) as $i) {
        $this->travel(5)->days();
        me($this)->assertOk();
        app('auth')->forgetGuards();
    }
});

it('stops a token after 7 days (the default) without reaching the server', function () {
    $this->travel(6)->days();
    me($this)->assertOk()->assertJsonPath('offline_days', 7);
    app('auth')->forgetGuards();

    $this->travel(8)->days();
    me($this)->assertUnauthorized();
});

it('uses the configured number of days', function () {
    config(['auth.token_idle_days' => 20]);
    $this->travel(19)->days();
    me($this)->assertOk()->assertJsonPath('offline_days', 20);
});
