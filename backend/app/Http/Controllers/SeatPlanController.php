<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\Enrollment;
use App\Models\Section;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class SeatPlanController extends Controller
{
    /**
     * Save the seat plan.
     *
     * Roles: admin or the section's adviser. Replaces the whole plan: active students not listed (or listed with null
     * seats) become unseated. `seat_rows` and `seat_cols` resize the grid. Two students cannot share a seat, and every
     * seat must be inside the grid. Rows and columns start at 1; row 1 is the front of the classroom.
     */
    public function __invoke(Request $request, Section $section): Response
    {
        $user = $request->user();
        abort_unless($user instanceof User && ($user->isAdmin() || $section->adviser_id === $user->id), 403, 'Only the adviser or an admin can arrange seats.');

        $data = $request->validate([
            'seat_rows' => ['sometimes', 'integer', 'between:1,12'],
            'seat_cols' => ['sometimes', 'integer', 'between:1,12'],
            'seats' => ['present', 'array'],
            'seats.*.enrollment_id' => ['required', 'integer', 'distinct'],
            'seats.*.seat_row' => ['present', 'nullable', 'integer', 'min:1'],
            'seats.*.seat_col' => ['present', 'nullable', 'integer', 'min:1'],
        ]);
        $rows = $data['seat_rows'] ?? $section->seat_rows;
        $cols = $data['seat_cols'] ?? $section->seat_cols;

        $active = $section->enrollments()->where('status', 'active')->pluck('id')->all();
        $taken = [];
        $errors = [];
        foreach ($data['seats'] as $i => $seat) {
            if (! in_array($seat['enrollment_id'], $active, true)) {
                $errors["seats.{$i}.enrollment_id"] = 'This student is not active in this section.';

                continue;
            }
            if (($seat['seat_row'] === null) !== ($seat['seat_col'] === null)) {
                $errors["seats.{$i}"] = 'Give both a row and a column, or neither.';

                continue;
            }
            if ($seat['seat_row'] === null) {
                continue;
            }
            if ($seat['seat_row'] > $rows || $seat['seat_col'] > $cols) {
                $errors["seats.{$i}"] = "Row {$seat['seat_row']}, column {$seat['seat_col']} is outside the {$rows} × {$cols} grid.";

                continue;
            }
            $key = "{$seat['seat_row']}-{$seat['seat_col']}";
            if (isset($taken[$key])) {
                $errors["seats.{$i}"] = "Two students cannot share row {$seat['seat_row']}, column {$seat['seat_col']}.";

                continue;
            }
            $taken[$key] = true;
        }
        if ($errors !== []) {
            throw ValidationException::withMessages($errors);
        }

        DB::transaction(function () use ($section, $data, $rows, $cols) {
            $section->update(['seat_rows' => $rows, 'seat_cols' => $cols]);
            // Clear first so that swapping two students never trips the unique seat index.
            Enrollment::where('section_id', $section->id)->update(['seat_row' => null, 'seat_col' => null]);
            foreach ($data['seats'] as $seat) {
                if ($seat['seat_row'] !== null) {
                    Enrollment::whereKey($seat['enrollment_id'])->update(['seat_row' => $seat['seat_row'], 'seat_col' => $seat['seat_col']]);
                }
            }
        });
        AuditLog::record('seat_plan_saved', $section, null, [
            'seat_rows' => $rows,
            'seat_cols' => $cols,
            'seated' => count($taken),
        ]);

        return response()->noContent();
    }
}
