<?php

namespace App\Http\Controllers;

use App\Enums\Role;
use App\Http\Resources\AttendanceSessionResource;
use App\Models\AttendanceRecord;
use App\Models\AttendanceSession;
use App\Models\AuditLog;
use App\Models\Section;
use App\Models\User;
use App\Services\Flags\AbsenceDetector;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class AttendanceSessionController extends Controller
{
    /**
     * List roll calls for a section.
     *
     * Roles: admin, guidance, or the section's adviser. Newest first, with every record.
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $filters = $request->validate([
            'section_id' => ['required', 'integer', 'exists:sections,id'],
            'from' => ['sometimes', 'date'],
            'to' => ['sometimes', 'date'],
        ]);
        $section = Section::findOrFail($filters['section_id']);
        $user = $this->user($request);
        abort_unless($user->hasRole(Role::Admin, Role::Guidance) || $section->adviser_id === $user->id, 403, 'Only the adviser, guidance and admins can see this section\'s attendance.');

        $sessions = AttendanceSession::where('section_id', $section->id)
            ->when($filters['from'] ?? null, fn ($q, $v) => $q->whereDate('session_date', '>=', $v))
            ->when($filters['to'] ?? null, fn ($q, $v) => $q->whereDate('session_date', '<=', $v))
            ->with(['records', 'takenBy'])
            ->orderByDesc('session_date')
            ->orderBy('period')
            ->limit(200)
            ->get();

        return AttendanceSessionResource::collection($sessions);
    }

    /**
     * Save a roll call (create, or edit within the window).
     *
     * Roles: the section's adviser; admin at any time (a `reason` is required after the window). Idempotent on `id`, and
     * one roll call per section, date and period: a second save for the same slot edits the first. The adviser may edit
     * while the phone time (`device_time`) is within 15 minutes of the first save; after that the request is refused with
     * `403`. A save whose phone clock is more than 10 minutes off the server clock is flagged `clock_skew`. Every edit is
     * audit-logged with the old and new marks.
     */
    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'id' => ['required', 'uuid'],
            'section_id' => ['required', 'integer', 'exists:sections,id'],
            'session_date' => ['required', 'date_format:Y-m-d', 'before_or_equal:tomorrow'],
            'period' => ['required', Rule::in(['am', 'pm', 'whole_day'])],
            /** The phone's clock at this save. */
            'device_time' => ['required', 'date'],
            /** The phone's clock when this request was actually sent. Differs from `device_time` for a roll call
             * queued offline; the clock-skew check uses it so a late sync is not mistaken for a wrong clock. */
            'device_sent_at' => ['sometimes', 'date'],
            /** Apply anyway after the user chose their version in the conflict screen (window rules still apply). */
            'force' => ['sometimes', 'boolean'],
            /** Required for admin edits after the correction window. */
            'reason' => ['sometimes', 'nullable', 'string', 'max:500'],
            'records' => ['required', 'array', 'min:1'],
            'records.*.id' => ['required', 'uuid'],
            'records.*.enrollment_id' => ['required', 'integer', 'distinct'],
            'records.*.status' => ['required', Rule::in(AttendanceRecord::STATUSES)],
        ]);
        $user = $this->user($request);
        $section = Section::findOrFail($data['section_id']);
        $isAdmin = $user->isAdmin();
        abort_unless($isAdmin || $section->adviser_id === $user->id, 403, 'Only the section\'s adviser or an admin can take attendance.');

        $enrollmentIds = $section->enrollments()->pluck('id')->all();
        foreach ($data['records'] as $i => $r) {
            if (! in_array($r['enrollment_id'], $enrollmentIds, true)) {
                throw ValidationException::withMessages(["records.{$i}.enrollment_id" => 'This student is not in this section.']);
            }
        }

        $now = CarbonImmutable::now();
        $deviceTime = CarbonImmutable::parse($data['device_time']);
        $sentAt = CarbonImmutable::parse($data['device_sent_at'] ?? $data['device_time']);
        $skewed = abs($now->diffInMinutes($sentAt)) > config('attendance.clock_skew_minutes');

        $session = AttendanceSession::find($data['id'])
            ?? AttendanceSession::where(['section_id' => $section->id, 'period' => $data['period']])
                ->whereDate('session_date', $data['session_date'])->first();

        if ($session !== null && $session->section_id !== $section->id) {
            abort(422, 'This roll call belongs to another section.');
        }

        if ($session === null) {
            $session = DB::transaction(function () use ($data, $section, $user, $deviceTime, $now, $skewed) {
                $session = AttendanceSession::create([
                    'id' => $data['id'],
                    'section_id' => $section->id,
                    'taken_by' => $user->id,
                    'session_date' => $data['session_date'],
                    'period' => $data['period'],
                    'device_started_at' => $deviceTime,
                    'server_received_at' => $now,
                    'edit_window_ends_at' => $deviceTime->addMinutes(config('attendance.edit_window_minutes')),
                    'clock_skew' => $skewed,
                ]);
                foreach ($data['records'] as $r) {
                    $session->records()->create($r + ['device_updated_at' => $deviceTime, 'server_updated_at' => $now, 'updated_by' => $user->id]);
                }

                return $session;
            });
            AuditLog::record('attendance_taken', $session, null, ['period' => $data['period'], 'records' => count($data['records'])]);
            app(AbsenceDetector::class)->checkSession($session);

            return (new AttendanceSessionResource($session->load(['records', 'takenBy'])))->response()->setStatusCode(201);
        }

        // Offline sync: a save taken before the latest save of this roll call (for example from a phone that was lost
        // while the teacher re-took it online) is stale. The newest version wins unless the user chose theirs in the
        // conflict screen; then the window is judged by when it was sent, so "force" never bypasses it.
        $latest = $session->records()->max('device_updated_at');
        $stale = $deviceTime->lessThan(CarbonImmutable::parse($latest ?? $session->device_started_at));
        if ($stale && ! $request->boolean('force')) {
            return response()->json([
                'message' => 'This roll call was changed after this phone took it.',
                'current' => (new AttendanceSessionResource($session->load(['records', 'takenBy'])))->resolve($request),
            ], 409);
        }

        $windowOpen = ($stale ? $sentAt : $deviceTime)->lessThanOrEqualTo($session->edit_window_ends_at);
        if (! $isAdmin && ! $windowOpen) {
            abort(403, 'The 15-minute correction window for this roll call has closed. Ask an admin to change it.');
        }
        if ($isAdmin && ! $windowOpen && blank($data['reason'] ?? null)) {
            throw ValidationException::withMessages(['reason' => 'Give a reason for changing attendance after the correction window.']);
        }

        $changes = DB::transaction(function () use ($data, $session, $user, $deviceTime, $now, $skewed) {
            $existing = $session->records()->get()->keyBy('enrollment_id');
            $old = [];
            $new = [];
            foreach ($data['records'] as $r) {
                $record = $existing->get($r['enrollment_id']);
                if ($record?->status === $r['status']) {
                    continue;
                }
                $old[$r['enrollment_id']] = $record?->status;
                $new[$r['enrollment_id']] = $r['status'];
                $values = ['status' => $r['status'], 'device_updated_at' => $deviceTime, 'server_updated_at' => $now, 'updated_by' => $user->id];
                $record ? $record->update($values) : $session->records()->create($values + ['id' => $r['id'], 'enrollment_id' => $r['enrollment_id']]);
            }
            if ($skewed && ! $session->clock_skew) {
                $session->update(['clock_skew' => true]);
            }

            return [$old, $new];
        });

        if ($changes[1] !== []) {
            AuditLog::record('attendance_edited', $session, ['statuses' => $changes[0]], array_filter([
                'statuses' => $changes[1],
                'reason' => $data['reason'] ?? null,
                'after_window' => ! $windowOpen,
            ]));
        }

        app(AbsenceDetector::class)->checkSession($session);

        return (new AttendanceSessionResource($session->load(['records', 'takenBy'])))->response()->setStatusCode(200);
    }

    private function user(Request $request): User
    {
        $user = $request->user();
        abort_unless($user instanceof User, 401);

        return $user;
    }
}
