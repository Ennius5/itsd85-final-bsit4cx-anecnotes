<?php

namespace App\Http\Controllers;

use App\Http\Resources\StudentResource;
use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\Section;
use App\Models\Student;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class StudentController extends Controller
{
    /**
     * Search students.
     *
     * Roles: admin, teacher, guidance (any teacher may write an anecdote about any current student).
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $filters = $request->validate([
            /** Name or LRN. */
            'q' => ['sometimes', 'string', 'max:100'],
            'section_id' => ['sometimes', 'integer'],
            'sort' => ['sometimes', Rule::in(['last_name', '-last_name', 'lrn'])],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $query = Student::query()->with('currentEnrollment.section')
            ->when($filters['q'] ?? null, function (Builder $q, string $term) {
                $like = '%'.mb_strtolower($term).'%';
                $q->where(fn (Builder $q) => $q
                    ->whereRaw('lower(last_name) like ?', [$like])
                    ->orWhereRaw('lower(first_name) like ?', [$like])
                    ->orWhere('lrn', 'like', $term.'%'));
            })
            ->when($filters['section_id'] ?? null, fn (Builder $q, $v) => $q->whereHas('currentEnrollment', fn (Builder $e) => $e->where('section_id', $v)));

        match ($filters['sort'] ?? 'last_name') {
            '-last_name' => $query->orderByDesc('last_name')->orderByDesc('first_name'),
            'lrn' => $query->orderBy('lrn'),
            default => $query->orderBy('last_name')->orderBy('first_name'),
        };

        return StudentResource::collection($query->paginate($filters['per_page'] ?? 20));
    }

    /**
     * Get a student.
     *
     * Roles: admin, teacher, guidance.
     */
    public function show(Student $student): StudentResource
    {
        return new StudentResource($student->load('currentEnrollment.section'));
    }

    /**
     * Add a student.
     *
     * Roles: admin. With `section_id`, the student is enrolled in that section.
     */
    public function store(Request $request): StudentResource
    {
        $this->authorizeAdmin($request);
        $data = $request->validate($this->rules());

        $student = DB::transaction(function () use ($data) {
            $student = Student::create($data);
            if (isset($data['section_id'])) {
                $this->enroll($student, Section::findOrFail($data['section_id']));
            }

            return $student;
        });
        AuditLog::record('created', $student, null, $student->only(['lrn', 'last_name', 'first_name']));

        return new StudentResource($student->load('currentEnrollment.section'));
    }

    /**
     * Update a student or their enrollment.
     *
     * Roles: admin. `section_id` moves the student (the old enrollment is marked transferred, so history is kept).
     * `enrollment_status` marks the current enrollment transferred or dropped. Audit-logged.
     */
    public function update(Request $request, Student $student): StudentResource
    {
        $this->authorizeAdmin($request);
        $data = $request->validate($this->rules($student));
        $fields = array_intersect_key($data, array_flip(['lrn', 'last_name', 'first_name', 'middle_name', 'sex', 'birthdate']));
        $enrollment = array_intersect_key($data, array_flip(['section_id', 'enrollment_status']));
        $old = $student->only(array_keys($fields));

        DB::transaction(function () use ($student, $fields, $enrollment) {
            $student->update($fields);
            if (isset($enrollment['section_id']) && $student->currentEnrollment?->section_id !== (int) $enrollment['section_id']) {
                $this->enroll($student, Section::findOrFail($enrollment['section_id']));
            } elseif (isset($enrollment['enrollment_status'])) {
                $student->currentEnrollment?->update(['status' => $enrollment['enrollment_status']]);
            }
        });
        AuditLog::record('updated', $student, $old, $fields + $enrollment);

        return new StudentResource($student->refresh()->load('currentEnrollment.section'));
    }

    /**
     * Delete a student (soft delete).
     *
     * Roles: admin. Anecdotes and attendance are kept. Audit-logged.
     */
    public function destroy(Request $request, Student $student): Response
    {
        $this->authorizeAdmin($request);
        $student->delete();
        AuditLog::record('deleted', $student);

        return response()->noContent();
    }

    /** Enrolls the student in the section; an active enrollment elsewhere in the same school year becomes transferred. */
    private function enroll(Student $student, Section $section): void
    {
        Enrollment::where('student_id', $student->id)
            ->where('section_id', '!=', $section->id)
            ->where('status', 'active')
            ->whereHas('section', fn (Builder $q) => $q->where('school_year_id', $section->school_year_id))
            ->update(['status' => 'transferred']);

        Enrollment::updateOrCreate(
            ['section_id' => $section->id, 'student_id' => $student->id],
            ['status' => 'active', 'enrolled_on' => now()->toDateString()],
        );
    }

    /** @return array<string, mixed> */
    private function rules(?Student $student = null): array
    {
        $required = $student === null ? 'required' : 'sometimes';

        return [
            'lrn' => [$required, 'string', 'regex:/^\d{12}$/', Rule::unique('students', 'lrn')->ignore($student?->id)],
            'last_name' => [$required, 'string', 'max:80'],
            'first_name' => [$required, 'string', 'max:80'],
            'middle_name' => ['sometimes', 'nullable', 'string', 'max:80'],
            'sex' => [$required, Rule::in(['M', 'F'])],
            'birthdate' => [$required, 'date', 'before:today'],
            'section_id' => ['sometimes', 'integer', 'exists:sections,id'],
            'enrollment_status' => ['sometimes', Rule::in(['active', 'transferred', 'dropped'])],
        ];
    }

    private function authorizeAdmin(Request $request): void
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->isAdmin(), 403, 'Only an admin can change student records.');
    }
}
