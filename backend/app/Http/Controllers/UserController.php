<?php

namespace App\Http\Controllers;

use App\Enums\Role;
use App\Http\Resources\UserResource;
use App\Models\AuditLog;
use App\Models\User;
use DateTimeInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Validation\Rule;

class UserController extends Controller
{
    /**
     * List staff accounts.
     *
     * Roles: admin. Used to choose a section's adviser.
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->isAdmin(), 403, 'Only an admin can list accounts.');

        $filters = $request->validate([
            /** Name or email. */
            'q' => ['sometimes', 'string', 'max:100'],
            'role' => ['sometimes', Rule::enum(Role::class)],
            'is_active' => ['sometimes', 'boolean'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $query = User::query()
            ->when($filters['q'] ?? null, function (Builder $q, string $term) {
                $like = '%'.mb_strtolower($term).'%';
                $q->where(fn (Builder $q) => $q->whereRaw('lower(name) like ?', [$like])->orWhereRaw('lower(email) like ?', [$like]));
            })
            ->when($filters['role'] ?? null, fn (Builder $q, $v) => $q->where('role', $v))
            ->when(array_key_exists('is_active', $filters), fn (Builder $q) => $q->where('is_active', (bool) $filters['is_active']))
            ->orderBy('name');

        return UserResource::collection($query->paginate($filters['per_page'] ?? 50));
    }

    /**
     * Create a staff account with a temporary password.
     *
     * Roles: admin. Audit-logged (the password is never logged).
     */
    public function store(Request $request): JsonResponse
    {
        $this->authorizeAdmin($request);

        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'],
            'role' => ['required', Rule::enum(Role::class)],
            /** Temporary password; the user changes it after signing in. */
            'password' => ['required', 'string', 'min:10', 'max:255'],
        ]);

        $user = User::create($data)->refresh();
        AuditLog::record('user_created', $user, null, $user->only(['name', 'email', 'role']));

        return (new UserResource($user))->response()->setStatusCode(201);
    }

    /**
     * Update, lock, deactivate or reset the password of an account.
     *
     * Roles: admin. Locking (`locked_until` in the future), deactivating (`is_active: false`) or resetting the
     * password revokes the user's tokens at once. An admin cannot lock or deactivate their own account. Audit-logged.
     */
    public function update(Request $request, User $user): UserResource
    {
        $admin = $this->authorizeAdmin($request);

        $data = $request->validate([
            'name' => ['sometimes', 'string', 'max:255'],
            'role' => ['sometimes', Rule::enum(Role::class)],
            'is_active' => ['sometimes', 'boolean'],
            'locked_until' => ['sometimes', 'nullable', 'date'],
            /** New temporary password (reset). */
            'password' => ['sometimes', 'string', 'min:10', 'max:255'],
        ]);
        abort_if(
            $user->is($admin) && (($data['is_active'] ?? true) === false || ! empty($data['locked_until']) || isset($data['role'])),
            422,
            'You cannot lock, deactivate or change the role of your own account.',
        );

        $fields = array_keys(array_diff_key($data, ['password' => 1]));
        $old = $user->only($fields);
        $user->update($data);
        $user->refresh();

        if (isset($data['password']) || ! $user->canSignIn()) {
            $user->tokens()->delete();
        }
        if ($fields !== []) {
            AuditLog::record('user_updated', $user, $this->plain($old), $this->plain($user->only($fields)));
        }
        if (isset($data['password'])) {
            AuditLog::record('user_password_reset', $user);
        }

        return new UserResource($user);
    }

    private function authorizeAdmin(Request $request): User
    {
        $user = $request->user();
        abort_unless($user instanceof User && $user->isAdmin(), 403, 'Only an admin can manage accounts.');

        return $user;
    }

    /**
     * @param  array<string, mixed>  $values
     * @return array<string, mixed>
     */
    private function plain(array $values): array
    {
        return array_map(fn ($v) => $v instanceof Role ? $v->value : ($v instanceof DateTimeInterface ? $v->format(DATE_ATOM) : $v), $values);
    }
}
