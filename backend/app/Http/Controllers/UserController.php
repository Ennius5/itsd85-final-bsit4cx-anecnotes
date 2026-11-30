<?php

namespace App\Http\Controllers;

use App\Enums\Role;
use App\Http\Resources\UserResource;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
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
}
