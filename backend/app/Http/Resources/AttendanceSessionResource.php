<?php

namespace App\Http\Resources;

use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin AttendanceSession */
class AttendanceSessionResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $records = $this->whenLoaded('records');

        return [
            'id' => $this->id,
            'section_id' => $this->section_id,
            'session_date' => $this->session_date->toDateString(),
            /** am | pm | whole_day */
            'period' => $this->period,
            'taken_by' => $this->whenLoaded('takenBy', fn () => ['id' => $this->takenBy->id, 'name' => $this->takenBy->name]),
            'device_started_at' => $this->device_started_at->toIso8601String(),
            'server_received_at' => $this->server_received_at->toIso8601String(),
            /** After this (by the phone's clock), only an admin can change the roll call. */
            'edit_window_ends_at' => $this->edit_window_ends_at->toIso8601String(),
            'clock_skew' => $this->clock_skew,
            'counts' => $this->whenLoaded('records', fn () => array_merge(
                array_fill_keys(AttendanceRecord::STATUSES, 0),
                $this->records->countBy('status')->all(),
            )),
            'records' => $this->whenLoaded('records', fn () => $this->records->map(fn (AttendanceRecord $r) => [
                'id' => $r->id,
                'enrollment_id' => $r->enrollment_id,
                'status' => $r->status,
                'updated_by' => $r->updated_by,
            ])->values()),
        ];
    }
}
