<?php

namespace App\Http\Resources;

use App\Models\Enrollment;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Enrollment */
class EnrollmentResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            /** active | transferred | dropped */
            'status' => $this->status,
            'seat_row' => $this->seat_row,
            'seat_col' => $this->seat_col,
            'enrolled_on' => $this->enrolled_on->toDateString(),
            'student' => $this->whenLoaded('student', fn () => [
                'id' => $this->student->id,
                'lrn' => $this->student->lrn,
                'last_name' => $this->student->last_name,
                'first_name' => $this->student->first_name,
                'middle_name' => $this->student->middle_name,
                'sex' => $this->student->sex,
                'birthdate' => $this->student->birthdate->toDateString(),
            ]),
        ];
    }
}
