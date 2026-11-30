<?php

namespace App\Http\Controllers;

use App\Enums\Category;
use App\Enums\Role;
use App\Models\Anecdote;
use App\Models\AuditLog;
use App\Models\BehaviorFlag;
use App\Models\User;
use App\Services\Flags\FlagSummarizer;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class BehaviorFlagController extends Controller
{
    /**
     * List behavior flags.
     *
     * Roles: guidance and admin. Newest first; filter by status, section and category.
     */
    public function index(Request $request): JsonResponse
    {
        $this->authorizeView($request);
        $filters = $request->validate([
            'status' => ['sometimes', Rule::in(['pending', 'confirmed', 'dismissed'])],
            'section_id' => ['sometimes', 'integer'],
            'category' => ['sometimes', Rule::enum(Category::class)],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $page = BehaviorFlag::with('student.currentEnrollment.section')
            ->when($filters['status'] ?? null, fn (Builder $q, $v) => $q->where('status', $v))
            ->when($filters['category'] ?? null, fn (Builder $q, $v) => $q->where('category', $v))
            ->when($filters['section_id'] ?? null, fn (Builder $q, $v) => $q->whereHas('student.enrollments', fn (Builder $e) => $e->where('section_id', $v)->where('status', 'active')))
            ->orderByDesc('id')
            ->paginate($filters['per_page'] ?? 50);

        return response()->json([
            'data' => collect($page->items())->map(fn (BehaviorFlag $f) => $this->flag($f)),
            'meta' => ['current_page' => $page->currentPage(), 'last_page' => $page->lastPage(), 'total' => $page->total()],
        ]);
    }

    /**
     * Get a flag with its anecdotes and AI summary.
     *
     * Roles: guidance and admin. The summary is generated on first view (and again when the anecdotes change) from
     * redacted text; each sentence lists the anecdotes (by position in `anecdotes`) it is based on. It is labeled
     * AI-generated; verify against the records.
     */
    public function show(Request $request, BehaviorFlag $flag, FlagSummarizer $summarizer): JsonResponse
    {
        $this->authorizeView($request);
        $flag->load(['student.currentEnrollment.section', 'anecdotes.author', 'reviewer']);
        $anecdotes = $flag->anecdotes->sortBy('occurred_at')->values();
        $summary = $summarizer->summaryFor($flag, $request->user()?->id);
        $first = $flag->student->first_name;

        return response()->json(['data' => $this->flag($flag) + [
            'reviewed_by' => $flag->reviewer ? ['id' => $flag->reviewer->id, 'name' => $flag->reviewer->name] : null,
            'anecdotes' => $anecdotes->map(fn (Anecdote $a) => [
                'id' => $a->id,
                'occurred_at' => $a->occurred_at->toIso8601String(),
                'location' => $a->location,
                'description' => $a->description,
                'author' => $a->author->name,
            ]),
            'summary' => $summary === null ? null : [
                'label' => 'AI-generated, verify against the records',
                'provider' => $summary->provider,
                'model' => $summary->model,
                'outcome' => $summary->outcome,
                // Placeholders are restored for display only; the AI never saw the names.
                'sentences' => $this->sentences((string) $summary->output, $first),
            ],
        ]]);
    }

    /**
     * Confirm or dismiss a flag.
     *
     * Roles: guidance and admin. A note is required. Audit-logged. The system takes no action by itself.
     */
    public function update(Request $request, BehaviorFlag $flag): JsonResponse
    {
        $user = $this->authorizeView($request);
        $data = $request->validate([
            'status' => ['required', Rule::in(['confirmed', 'dismissed'])],
            'review_note' => ['required', 'string', 'min:3', 'max:2000'],
        ]);

        $old = $flag->only(['status', 'review_note']);
        $flag->update($data + ['reviewed_by' => $user->id, 'reviewed_at' => now()]);
        AuditLog::record('flag_reviewed', $flag, $old, $data);

        return response()->json(['data' => $this->flag($flag->load('student.currentEnrollment.section'))]);
    }

    /**
     * The stored summary sentences with placeholders restored for display.
     *
     * @return list<array{text: string, sources: list<int>}>
     */
    private function sentences(string $json, string $firstName): array
    {
        $decoded = json_decode($json, true);
        $out = [];
        foreach (is_array($decoded) ? $decoded : [] as $s) {
            if (is_array($s) && is_array($s['sources'] ?? null)) {
                $out[] = [
                    'text' => str_replace(['[STUDENT]', '[TEACHER]'], [$firstName, 'a teacher'], (string) ($s['text'] ?? '')),
                    'sources' => array_values(array_map('intval', $s['sources'])),
                ];
            }
        }

        return $out;
    }

    /** @return array<string, mixed> */
    private function flag(BehaviorFlag $f): array
    {
        return [
            'id' => $f->id,
            'student' => [
                'id' => $f->student->id,
                'last_name' => $f->student->last_name,
                'first_name' => $f->student->first_name,
                'section' => $f->student->currentEnrollment?->section?->label(),
            ],
            'category' => $f->category,
            'trigger' => $f->trigger,
            'anecdote_count' => $f->anecdote_count,
            'window_start' => $f->window_start->toDateString(),
            'window_end' => $f->window_end->toDateString(),
            'status' => $f->status,
            'review_note' => $f->review_note,
            'reviewed_at' => $f->reviewed_at?->toIso8601String(),
            'created_at' => $f->created_at->toIso8601String(),
        ];
    }

    private function authorizeView(Request $request): User
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->hasRole(Role::Guidance, Role::Admin), 403, 'Only guidance and admins can see behavior flags.');

        return $user;
    }
}
