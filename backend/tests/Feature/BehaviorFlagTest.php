<?php

use App\Jobs\AnalyzeAnecdote;
use App\Models\AiAnalysis;
use App\Models\Anecdote;
use App\Models\AuditLog;
use App\Models\BehaviorFlag;
use App\Models\User;
use App\Services\Ai\AnecdoteClassifier;
use App\Services\Flags\FlagDetector;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Laravel\Sanctum\Sanctum;

beforeEach(function () {
    fakeAiProviders();
    [$this->adviser, $this->section, $this->student] = classroom(); // Juan Dela Cruz
    $this->guidance = User::factory()->guidance()->create();
});

/** An anecdote about Juan, already classified by the AI. */
function classified(object $t, string $category, string $severity = 'low', int $daysAgo = 1, array $attrs = []): Anecdote
{
    $a = Anecdote::factory()->create($attrs + [
        'student_id' => $t->student->id, 'author_id' => $t->adviser->id, 'section_id' => $t->section->id,
        'occurred_at' => now()->subDays($daysAgo), 'description' => "Juan was involved in an incident {$daysAgo} days ago.",
    ]);
    AiAnalysis::create(['anecdote_id' => $a->id, 'kind' => 'classification', 'provider' => 'groq', 'model' => 'm', 'outcome' => 'ok',
        'category' => $category, 'severity' => $severity, 'confidence' => 0.9, 'input_sha256' => str_repeat('a', 64), 'latency_ms' => 5]);

    return $a;
}

function detect(object $t): array
{
    return app(FlagDetector::class)->check($t->student->id);
}

it('flags 3 anecdotes of one category within 30 days, and grows the pending flag', function () {
    classified($this, 'attendance_tardiness', 'low', 20);
    classified($this, 'attendance_tardiness', 'low', 10);
    expect(detect($this))->toBe([]);

    classified($this, 'attendance_tardiness', 'low', 2);
    detect($this);
    $flag = BehaviorFlag::sole();
    expect($flag->trigger)->toBe('count_rule')->and($flag->anecdote_count)->toBe(3)->and($flag->status)->toBe('pending');

    classified($this, 'attendance_tardiness', 'low', 1);
    detect($this);
    expect(BehaviorFlag::count())->toBe(1)->and($flag->fresh()->anecdote_count)->toBe(4);
});

it('ignores anecdotes older than 30 days and other categories', function () {
    classified($this, 'attendance_tardiness', 'low', 45);
    classified($this, 'attendance_tardiness', 'low', 5);
    classified($this, 'disruptive_behavior', 'low', 4);
    detect($this);

    expect(BehaviorFlag::count())->toBe(0);
});

it('flags any high-severity anecdote at once, only once', function () {
    classified($this, 'aggression_bullying', 'high');
    detect($this);
    detect($this);

    expect(BehaviorFlag::sole()->only(['trigger', 'anecdote_count']))->toBe(['trigger' => 'high_severity', 'anecdote_count' => 1]);
});

it('uses the human override before the AI', function () {
    foreach ([3, 2, 1] as $d) {
        classified($this, 'other', 'low', $d, ['category_override' => 'academic_concern']);
    }
    detect($this);

    expect(BehaviorFlag::sole()->category)->toBe('academic_concern');
});

it('does not reopen a reviewed flag, but newer anecdotes raise a new one', function () {
    foreach ([6, 5, 4] as $d) {
        classified($this, 'attendance_tardiness', 'low', $d);
    }
    detect($this);
    BehaviorFlag::sole()->update(['status' => 'dismissed', 'reviewed_at' => now()]);

    detect($this);
    expect(BehaviorFlag::count())->toBe(1);

    $this->travel(1)->minutes();
    classified($this, 'attendance_tardiness', 'low', 0);
    detect($this);
    expect(BehaviorFlag::count())->toBe(2)->and(BehaviorFlag::latest('id')->first()->status)->toBe('pending');
});

it('raises flags from the AI analysis job', function () {
    Http::fake(['main.test/*' => Http::response(aiReply(['category' => 'aggression_bullying', 'severity' => 'high', 'confidence' => 0.9]))]);
    $a = Anecdote::factory()->create(['student_id' => $this->student->id, 'author_id' => $this->adviser->id, 'section_id' => $this->section->id, 'occurred_at' => now()]);

    (new AnalyzeAnecdote($a->id))->handle(app(AnecdoteClassifier::class));

    expect(BehaviorFlag::sole()->trigger)->toBe('high_severity');
});

it('shows a flag with an AI summary built from redacted text, with sources, reused on the next view', function () {
    foreach ([3, 2, 1] as $d) {
        classified($this, 'attendance_tardiness', 'low', $d);
    }
    detect($this);
    $flag = BehaviorFlag::sole();
    Http::fake(['main.test/*' => Http::response(aiReply(['sentences' => [
        ['text' => '[STUDENT] was late three times in a week.', 'sources' => [1, 2, 3]],
    ]]))]);

    Sanctum::actingAs($this->guidance);
    $this->getJson("/api/v1/behavior-flags/{$flag->id}")
        ->assertOk()
        ->assertJsonPath('data.student.first_name', 'Juan')
        ->assertJsonCount(3, 'data.anecdotes')
        ->assertJsonPath('data.summary.label', 'AI-generated, verify against the records')
        ->assertJsonPath('data.summary.sentences.0.text', 'Juan was late three times in a week.')
        ->assertJsonPath('data.summary.sentences.0.sources', [1, 2, 3]);
    $this->getJson("/api/v1/behavior-flags/{$flag->id}")->assertOk();

    Http::assertSentCount(1); // reused until the anecdotes change
    Http::assertSent(fn (Request $r) => ! str_contains(json_encode($r['messages']), 'Juan') && str_contains(json_encode($r['messages']), '[STUDENT]'));
    expect(AiAnalysis::where('kind', 'summary')->sole()->behavior_flag_id)->toBe($flag->id);
});

it('still shows the flag when the AI is down, and rejects summaries with bad sources', function () {
    classified($this, 'aggression_bullying', 'high');
    detect($this);
    Http::fake(['*' => Http::response(aiReply(['sentences' => [['text' => 'x', 'sources' => [9]]]]))]);

    Sanctum::actingAs($this->guidance);
    $this->getJson('/api/v1/behavior-flags/'.BehaviorFlag::sole()->id)->assertOk()->assertJsonPath('data.summary', null);
    expect(AiAnalysis::where('kind', 'summary')->sole()->outcome)->toBe('failed');
});

it('lists flags by status and lets guidance confirm with a note, audit-logged', function () {
    classified($this, 'aggression_bullying', 'high');
    detect($this);
    $flag = BehaviorFlag::sole();

    Sanctum::actingAs($this->guidance);
    $this->getJson('/api/v1/behavior-flags?status=pending')->assertJsonCount(1, 'data')->assertJsonPath('data.0.student.section', '8-Rizal');
    $this->getJson('/api/v1/behavior-flags?status=confirmed')->assertJsonCount(0, 'data');

    $this->patchJson("/api/v1/behavior-flags/{$flag->id}", ['status' => 'confirmed'])->assertJsonValidationErrors('review_note');
    $this->patchJson("/api/v1/behavior-flags/{$flag->id}", ['status' => 'confirmed', 'review_note' => 'Met the student and parent.'])
        ->assertOk()->assertJsonPath('data.status', 'confirmed');

    expect($flag->fresh()->reviewed_by)->toBe($this->guidance->id)
        ->and(AuditLog::where('action', 'flag_reviewed')->count())->toBe(1);
});

it('hides flags from teachers', function () {
    Sanctum::actingAs($this->adviser);
    $this->getJson('/api/v1/behavior-flags')->assertForbidden();
});
