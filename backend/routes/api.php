<?php

use App\Http\Controllers\AnecdoteController;
use App\Http\Controllers\AttendanceSessionController;
use App\Http\Controllers\AuditLogController;
use App\Http\Controllers\AuthController;
use App\Http\Controllers\BehaviorFlagController;
use App\Http\Controllers\HealthController;
use App\Http\Controllers\SeatPlanController;
use App\Http\Controllers\SectionController;
use App\Http\Controllers\Sf1ImportController;
use App\Http\Controllers\Sf2ExportController;
use App\Http\Controllers\StatsController;
use App\Http\Controllers\StudentController;
use App\Http\Controllers\UserController;
use App\Http\Middleware\EnsureAccountIsActive;
use Illuminate\Support\Facades\Route;

Route::get('/health', HealthController::class)->name('health');

Route::prefix('v1')->group(function () {
    Route::post('/auth/login', [AuthController::class, 'login'])->name('auth.login');
    Route::get('/sf2-download/{section}', [Sf2ExportController::class, 'signedDownload'])->middleware('signed:relative')->name('sf2.download');

    Route::middleware(['auth:sanctum', EnsureAccountIsActive::class, 'throttle:api'])->group(function () {
        Route::post('/auth/logout', [AuthController::class, 'logout'])->name('auth.logout');
        Route::get('/auth/me', [AuthController::class, 'me'])->name('auth.me');
        Route::post('/auth/password', [AuthController::class, 'changePassword'])->name('auth.password');

        Route::post('/imports/sf1', [Sf1ImportController::class, 'preview'])->name('imports.sf1.preview');
        Route::post('/imports/sf1/{import}/confirm', [Sf1ImportController::class, 'confirm'])->whereUuid('import')->name('imports.sf1.confirm');

        Route::get('/users', [UserController::class, 'index'])->name('users.index');
        Route::post('/users', [UserController::class, 'store'])->name('users.store');
        Route::patch('/users/{user}', [UserController::class, 'update'])->name('users.update');
        Route::get('/audit-logs', [AuditLogController::class, 'index'])->name('audit-logs.index');
        Route::get('/stats', StatsController::class)->name('stats');

        Route::get('/behavior-flags', [BehaviorFlagController::class, 'index'])->name('flags.index');
        Route::get('/behavior-flags/{flag}', [BehaviorFlagController::class, 'show'])->name('flags.show');
        Route::patch('/behavior-flags/{flag}', [BehaviorFlagController::class, 'update'])->name('flags.update');

        Route::apiResource('sections', SectionController::class);
        Route::put('/sections/{section}/seat-plan', SeatPlanController::class)->name('sections.seat-plan');
        Route::get('/sections/{section}/sf2', [Sf2ExportController::class, 'export'])->name('sections.sf2');
        Route::get('/sections/{section}/sf2-link', [Sf2ExportController::class, 'link'])->name('sections.sf2-link');

        Route::get('/attendance-sessions', [AttendanceSessionController::class, 'index'])->name('attendance.index');
        Route::post('/attendance-sessions', [AttendanceSessionController::class, 'store'])->name('attendance.store');
        Route::apiResource('students', StudentController::class);
        Route::get('/students/{student}/attendance', [StudentController::class, 'attendance'])->name('students.attendance');

        Route::apiResource('anecdotes', AnecdoteController::class);
        Route::post('/anecdotes/{anecdote}/resolve', [AnecdoteController::class, 'resolve'])->name('anecdotes.resolve');
        Route::get('/anecdotes/{anecdote}/analysis', [AnecdoteController::class, 'analysis'])->name('anecdotes.analysis');
    });
});
