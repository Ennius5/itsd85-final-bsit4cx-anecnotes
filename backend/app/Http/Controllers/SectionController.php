<?php

namespace App\Http\Controllers;

use App\Enums\Role;
use App\Http\Resources\SectionResource;
use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\SchoolYear;
use App\Models\Section;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Validation\Rule;

class SectionController extends Controller
{
    /**
     * List sections.
     *
     * Roles: admin and guidance see all; teachers see the sections they advise. Defaults to the current school year.
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $filters = $request->validate([
            /** Section name. */
            'q' => ['sometimes', 'string', 'max:60'],
            'school_year_id' => ['sometimes', 'integer'],
            'grade_level' => ['sometimes', 'integer', 'between:1,12'],
            'sort' => ['sometimes', Rule::in(['name', '-name', 'grade_level', '-grade_level'])],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $user = $this->user($request);

        $query = Section::query()
            ->with(['adviser', 'schoolYear'])
            ->withCount(['enrollments as student_count' => fn (Builder $q) => $q->where('status', 'active')])
            ->where('school_year_id', $filters['school_year_id'] ?? SchoolYear::current()?->id)
            ->when(! $user->hasRole(Role::Admin, Role::Guidance), fn (Builder $q) => $q->where('adviser_id', $user->id))
            ->when($filters['q'] ?? null, fn (Builder $q, string $v) => $q->whereRaw('lower(name) like ?', ['%'.mb_strtolower($v).'%']))
            ->when($filters['grade_level'] ?? null, fn (Builder $q, $v) => $q->where('grade_level', $v));

        match ($filters['sort'] ?? 'grade_level') {
            'name' => $query->orderBy('name'),
            '-name' => $query->orderByDesc('name'),
            '-grade_level' => $query->orderByDesc('grade_level')->orderBy('name'),
            default => $query->orderBy('grade_level')->orderBy('name'),
        };

        return SectionResource::collection($query->paginate($filters['per_page'] ?? 50));
    }

    /**
     * Get a section with its students.
     *
     * Roles: admin, guidance, or the section's adviser. Students are listed males first, then females, by surname
     * (the SF2 order). Transferred and dropped students are included with their status.
     */
    public function show(Request $request, Section $section): SectionResource
    {
        $user = $this->user($request);
        abort_unless($user->hasRole(Role::Admin, Role::Guidance) || $section->adviser_id === $user->id, 403, 'Only the adviser, guidance and admins can open this section.');

        $section->load(['adviser', 'schoolYear', 'enrollments.student'])
            ->loadCount(['enrollments as student_count' => fn (Builder $q) => $q->where('status', 'active')]);
        $section->setRelation('enrollments', $section->enrollments
            ->filter(fn (Enrollment $e) => $e->student !== null)
            ->sortBy(fn (Enrollment $e) => [$e->status === 'active' ? 0 : 1, $e->student->sex === 'M' ? 0 : 1, mb_strtolower($e->student->last_name), mb_strtolower($e->student->first_name)])
            ->values());

        return new SectionResource($section);
    }

    /**
     * Create a section.
     *
     * Roles: admin.
     */
    public function store(Request $request): SectionResource
    {
        $this->authorizeAdmin($request);
        $data = $request->validate($this->rules($request));
        $data['school_year_id'] ??= SchoolYear::current()?->id;
        abort_if($data['school_year_id'] === null, 422, 'No current school year is set.');

        $section = Section::create($data);
        AuditLog::record('created', $section, null, $section->only(['grade_level', 'name', 'adviser_id']));

        return new SectionResource($section->load(['adviser', 'schoolYear'])->loadCount('enrollments as student_count'));
    }

    /**
     * Update a section.
     *
     * Roles: admin. Use this to assign or change the adviser.
     */
    public function update(Request $request, Section $section): SectionResource
    {
        $this->authorizeAdmin($request);
        $data = $request->validate($this->rules($request, $section));

        $old = $section->only(array_keys($data));
        $section->update($data);
        AuditLog::record('updated', $section, $old, $section->only(array_keys($data)));

        return new SectionResource($section->load(['adviser', 'schoolYear'])
            ->loadCount(['enrollments as student_count' => fn (Builder $q) => $q->where('status', 'active')]));
    }

    /**
     * Delete a section (soft delete).
     *
     * Roles: admin. Students, attendance and anecdotes are kept. Audit-logged.
     */
    public function destroy(Request $request, Section $section): Response
    {
        $this->authorizeAdmin($request);
        $section->delete();
        AuditLog::record('deleted', $section);

        return response()->noContent();
    }

    /** @return array<string, mixed> */
    private function rules(Request $request, ?Section $section = null): array
    {
        $required = $section === null ? 'required' : 'sometimes';
        $yearId = $request->integer('school_year_id') ?: ($section->school_year_id ?? SchoolYear::current()?->id);
        $grade = $request->integer('grade_level') ?: $section?->grade_level;

        return [
            'school_year_id' => ['sometimes', 'integer', 'exists:school_years,id'],
            'grade_level' => [$required, 'integer', 'between:1,12'],
            'name' => [$required, 'string', 'max:60',
                Rule::unique('sections')->where('school_year_id', $yearId)->where('grade_level', $grade)->ignore($section?->id)],
            'adviser_id' => ['sometimes', 'nullable', 'integer', Rule::exists('users', 'id')->where('is_active', true)],
            'seat_rows' => ['sometimes', 'integer', 'between:1,12'],
            'seat_cols' => ['sometimes', 'integer', 'between:1,12'],
        ];
    }

    private function user(Request $request): User
    {
        $user = $request->user();
        abort_unless($user instanceof User, 401);

        return $user;
    }

    private function authorizeAdmin(Request $request): void
    {
        abort_unless($this->user($request)->isAdmin(), 403, 'Only an admin can change sections.');
    }
}
