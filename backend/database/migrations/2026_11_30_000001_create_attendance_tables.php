<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('attendance_sessions', function (Blueprint $table) {
            $table->uuid('id')->primary(); // generated on the phone, so a retried sync is not a duplicate
            $table->foreignId('section_id')->constrained()->cascadeOnDelete();
            $table->foreignId('taken_by')->constrained('users');
            $table->date('session_date');
            $table->string('period', 10); // am | pm | whole_day
            $table->timestampTz('device_started_at');
            $table->timestampTz('server_received_at');
            $table->timestampTz('edit_window_ends_at');
            $table->boolean('clock_skew')->default(false);
            $table->timestamps();
            $table->unique(['section_id', 'session_date', 'period']);
        });

        Schema::create('attendance_records', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->foreignUuid('attendance_session_id')->constrained()->cascadeOnDelete();
            $table->foreignId('enrollment_id')->constrained()->cascadeOnDelete();
            $table->string('status', 8); // present | absent | late | excused
            $table->timestampTz('device_updated_at');
            $table->timestampTz('server_updated_at');
            $table->foreignId('updated_by')->constrained('users');
            $table->timestamps();
            $table->unique(['attendance_session_id', 'enrollment_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('attendance_records');
        Schema::dropIfExists('attendance_sessions');
    }
};
