<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Carbon;

/**
 * One roll call: a section, a date and a period (US-07, US-08).
 *
 * @property string $id
 * @property int $section_id
 * @property int $taken_by
 * @property Carbon $session_date
 * @property string $period
 * @property Carbon $device_started_at
 * @property Carbon $server_received_at
 * @property Carbon $edit_window_ends_at
 * @property bool $clock_skew
 * @property Section $section
 */
class AttendanceSession extends Model
{
    use HasUuids;

    protected $fillable = ['id', 'section_id', 'taken_by', 'session_date', 'period', 'device_started_at', 'server_received_at', 'edit_window_ends_at', 'clock_skew'];

    /** @return array<string, string> */
    protected function casts(): array
    {
        return [
            'session_date' => 'date',
            'device_started_at' => 'datetime',
            'server_received_at' => 'datetime',
            'edit_window_ends_at' => 'datetime',
            'clock_skew' => 'boolean',
        ];
    }

    /** @return BelongsTo<Section, $this> */
    public function section(): BelongsTo
    {
        return $this->belongsTo(Section::class);
    }

    /** @return BelongsTo<User, $this> */
    public function takenBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'taken_by');
    }

    /** @return HasMany<AttendanceRecord, $this> */
    public function records(): HasMany
    {
        return $this->hasMany(AttendanceRecord::class);
    }
}
