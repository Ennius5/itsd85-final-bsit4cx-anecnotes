<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Carbon;

/**
 * One student's mark in a roll call.
 *
 * @property string $id
 * @property string $attendance_session_id
 * @property int $enrollment_id
 * @property string $status
 * @property Carbon $device_updated_at
 * @property Carbon $server_updated_at
 * @property int $updated_by
 */
class AttendanceRecord extends Model
{
    use HasUuids;

    public const STATUSES = ['present', 'absent', 'late', 'excused'];

    protected $fillable = ['id', 'attendance_session_id', 'enrollment_id', 'status', 'device_updated_at', 'server_updated_at', 'updated_by'];

    /** @return array<string, string> */
    protected function casts(): array
    {
        return ['device_updated_at' => 'datetime', 'server_updated_at' => 'datetime'];
    }

    /** @return BelongsTo<AttendanceSession, $this> */
    public function session(): BelongsTo
    {
        return $this->belongsTo(AttendanceSession::class, 'attendance_session_id');
    }

    /** @return BelongsTo<Enrollment, $this> */
    public function enrollment(): BelongsTo
    {
        return $this->belongsTo(Enrollment::class);
    }
}
