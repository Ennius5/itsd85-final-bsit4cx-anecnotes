<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AuditLogController extends Controller
{
    /**
     * Browse the audit log.
     *
     * Roles: admin. Read-only for everyone (there is no endpoint to change or delete entries). Newest first; filter by
     * user, date range and action.
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->isAdmin(), 403, 'Only an admin can read the audit log.');

        $filters = $request->validate([
            'user_id' => ['sometimes', 'integer'],
            'action' => ['sometimes', 'string', 'max:50'],
            'from' => ['sometimes', 'date'],
            'to' => ['sometimes', 'date'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $page = AuditLog::query()->with('user')
            ->when($filters['user_id'] ?? null, fn (Builder $q, $v) => $q->where('user_id', $v))
            ->when($filters['action'] ?? null, fn (Builder $q, $v) => $q->where('action', $v))
            ->when($filters['from'] ?? null, fn (Builder $q, $v) => $q->whereDate('created_at', '>=', $v))
            ->when($filters['to'] ?? null, fn (Builder $q, $v) => $q->whereDate('created_at', '<=', $v))
            ->orderByDesc('id')
            ->paginate($filters['per_page'] ?? 50);

        return response()->json([
            'data' => collect($page->items())->map(fn (AuditLog $l) => [
                'id' => $l->id,
                'user' => $l->user ? ['id' => $l->user->id, 'name' => $l->user->name] : null,
                'action' => $l->action,
                /** e.g. "anecdote 9f2c…", "section 5" */
                'record' => $l->auditable_type ? trim("{$l->auditable_type} {$l->auditable_id}") : null,
                'old_values' => $l->old_values,
                'new_values' => $l->new_values,
                'ip_address' => $l->ip_address,
                'created_at' => $l->created_at?->toIso8601String(),
            ]),
            'meta' => ['current_page' => $page->currentPage(), 'last_page' => $page->lastPage(), 'total' => $page->total()],
            /** Every action in the log, for the filter. */
            'actions' => AuditLog::query()->distinct()->orderBy('action')->pluck('action'),
        ]);
    }
}
