<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Support\Carbon;

/**
 * A repeated or serious behavior for guidance to review (US-14). The system never acts on it by itself.
 *
 * @property int $id
 * @property int $student_id
 * @property string $category
 * @property string $trigger count_rule | high_severity
 * @property int $anecdote_count
 * @property Carbon $window_start
 * @property Carbon $window_end
 * @property string $status pending | confirmed | dismissed
 * @property int|null $reviewed_by
 * @property Carbon|null $reviewed_at
 * @property string|null $review_note
 * @property Carbon $created_at
 * @property Student $student
 */
class BehaviorFlag extends Model
{
    protected $fillable = ['student_id', 'category', 'trigger', 'anecdote_count', 'window_start', 'window_end', 'status', 'reviewed_by', 'reviewed_at', 'review_note'];

    /** @return array<string, string> */
    protected function casts(): array
    {
        return ['window_start' => 'date', 'window_end' => 'date', 'reviewed_at' => 'datetime'];
    }

    /** @return BelongsTo<Student, $this> */
    public function student(): BelongsTo
    {
        return $this->belongsTo(Student::class);
    }

    /** @return BelongsTo<User, $this> */
    public function reviewer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reviewed_by');
    }

    /** @return BelongsToMany<Anecdote, $this> */
    public function anecdotes(): BelongsToMany
    {
        return $this->belongsToMany(Anecdote::class, 'behavior_flag_anecdote');
    }

    /**
     * Newest AI summary of this flag (US-15).
     *
     * @return HasOne<AiAnalysis, $this>
     */
    public function latestSummary(): HasOne
    {
        return $this->hasOne(AiAnalysis::class)->where('kind', 'summary')->latestOfMany();
    }
}
