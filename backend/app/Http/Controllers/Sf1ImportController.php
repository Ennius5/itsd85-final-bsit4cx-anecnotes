<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\SchoolYear;
use App\Models\Section;
use App\Models\Student;
use App\Models\User;
use App\Services\Sf1\Sf1Exception;
use App\Services\Sf1\Sf1Parser;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class Sf1ImportController extends Controller
{
    /** How long a preview can be confirmed. */
    private const PREVIEW_MINUTES = 60;

    /**
     * Upload an SF1 file and preview the import.
     *
     * Roles: admin. Nothing is saved until the preview is confirmed. Rows with errors are listed with
     * their spreadsheet row number and skipped; the rest can still be imported.
     */
    public function preview(Request $request, Sf1Parser $parser): JsonResponse
    {
        $this->authorizeAdmin($request);
        $data = $request->validate([
            /** SF1 .xlsx, max 10 MB. */
            'file' => ['required', 'file', 'extensions:xlsx', 'max:10240'],
            /** Defaults to the current school year. */
            'school_year_id' => ['sometimes', 'integer', 'exists:school_years,id'],
            'adviser_id' => ['sometimes', 'nullable', 'integer', Rule::exists('users', 'id')->where('is_active', true)],
            /** Overrides the grade level read from the file. */
            'grade_level' => ['sometimes', 'integer', 'between:1,12'],
            /** Overrides the section name read from the file. */
            'section_name' => ['sometimes', 'string', 'max:60'],
        ]);

        try {
            $parsed = $parser->parse($data['file']->getRealPath());
        } catch (Sf1Exception $e) {
            throw ValidationException::withMessages(['file' => $e->getMessage()]);
        }

        $year = isset($data['school_year_id']) ? SchoolYear::findOrFail($data['school_year_id']) : SchoolYear::current();
        $grade = $data['grade_level'] ?? $parsed->gradeLevel;
        $sectionName = $data['section_name'] ?? $parsed->section;

        $missing = array_filter([
            'school_year_id' => $year === null ? 'No current school year is set; choose one.' : null,
            'grade_level' => $grade === null ? 'The grade level was not found in the file; enter it.' : null,
            'section_name' => $sectionName === null ? 'The section was not found in the file; enter it.' : null,
        ]);
        if ($missing !== []) {
            throw ValidationException::withMessages($missing);
        }
        /** @var SchoolYear $year */
        $existing = Student::withTrashed()->whereIn('lrn', array_column($parsed->learners, 'lrn'))->pluck('lrn')->all();
        $section = Section::where(['school_year_id' => $year->id, 'grade_level' => $grade, 'name' => $sectionName])->first();

        $id = (string) Str::uuid();
        Cache::put("sf1-import:{$id}", [
            'user_id' => $request->user()?->id,
            'school_year_id' => $year->id,
            'adviser_id' => $data['adviser_id'] ?? null,
            'grade_level' => $grade,
            'section_name' => $sectionName,
            'learners' => $parsed->learners,
        ], now()->addMinutes(self::PREVIEW_MINUTES));

        return response()->json([
            'import_id' => $id,
            'school_year' => ['id' => $year->id, 'name' => $year->name],
            /** The school year printed on the file, to compare with the chosen one. */
            'file_school_year' => $parsed->schoolYear,
            'section' => ['id' => $section?->id, 'grade_level' => $grade, 'name' => $sectionName, 'exists' => $section !== null],
            'to_add' => count($parsed->learners) - count($existing),
            'already_present' => count($existing),
            'errors' => $parsed->errors,
            'learners' => array_map(fn (array $l) => [
                'row' => $l['row'],
                'lrn' => $l['lrn'],
                'name' => "{$l['last_name']}, {$l['first_name']}".($l['middle_name'] ? " {$l['middle_name']}" : ''),
                'sex' => $l['sex'],
                'birthdate' => $l['birthdate'],
                'status' => in_array($l['lrn'], $existing, true) ? 'already_present' : 'new',
            ], $parsed->learners),
            'expires_at' => now()->addMinutes(self::PREVIEW_MINUTES)->toIso8601String(),
        ]);
    }

    /**
     * Confirm a previewed SF1 import.
     *
     * Roles: admin (the one who uploaded it). Runs in one transaction. Re-running is safe: students
     * are matched by LRN and existing records are not overwritten. A student actively enrolled in
     * another section of the same school year is marked transferred.
     */
    public function confirm(Request $request, string $import): JsonResponse
    {
        $this->authorizeAdmin($request);
        $key = "sf1-import:{$import}";
        $p = Cache::get($key);
        abort_if(! is_array($p) || $p['user_id'] !== $request->user()?->id, 404, 'This import preview has expired or does not exist. Upload the file again.');

        $result = DB::transaction(function () use ($p) {
            $section = Section::withTrashed()->firstOrNew([
                'school_year_id' => $p['school_year_id'],
                'grade_level' => $p['grade_level'],
                'name' => $p['section_name'],
            ]);
            $sectionCreated = ! $section->exists;
            if ($section->trashed()) {
                $section->restore();
            }
            if ($p['adviser_id'] !== null) {
                $section->adviser_id = $p['adviser_id'];
            }
            $section->save();

            $studentsCreated = 0;
            $enrollmentsCreated = 0;
            $transferred = 0;
            $today = now()->toDateString();

            foreach ($p['learners'] as $l) {
                $student = Student::withTrashed()->firstOrNew(['lrn' => $l['lrn']]);
                if (! $student->exists) {
                    $student->fill($l)->save();
                    $studentsCreated++;
                } elseif ($student->trashed()) {
                    $student->restore();
                }

                $transferred += Enrollment::where('student_id', $student->id)
                    ->where('section_id', '!=', $section->id)
                    ->where('status', 'active')
                    ->whereHas('section', fn ($q) => $q->where('school_year_id', $p['school_year_id']))
                    ->update(['status' => 'transferred']);

                $enrollment = Enrollment::firstOrCreate(
                    ['section_id' => $section->id, 'student_id' => $student->id],
                    ['enrolled_on' => $today, 'status' => 'active'],
                );
                if ($enrollment->wasRecentlyCreated) {
                    $enrollmentsCreated++;
                } elseif ($enrollment->status !== 'active') {
                    $enrollment->update(['status' => 'active']);
                }
            }

            $counts = [
                'section_id' => $section->id,
                'section_created' => $sectionCreated,
                'students_created' => $studentsCreated,
                'enrollments_created' => $enrollmentsCreated,
                'transferred' => $transferred,
            ];
            AuditLog::record('sf1_imported', $section, null, $counts + ['rows' => count($p['learners'])]);

            return $counts;
        });

        Cache::forget($key);

        return response()->json($result);
    }

    private function authorizeAdmin(Request $request): void
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->isAdmin(), 403, 'Only an admin can import class lists.');
    }
}
