<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('behavior_flags', function (Blueprint $table) {
            $table->id();
            $table->foreignId('student_id')->constrained()->cascadeOnDelete();
            $table->string('category', 24);
            $table->string('trigger', 16); // count_rule | high_severity
            $table->unsignedSmallInteger('anecdote_count');
            $table->date('window_start');
            $table->date('window_end');
            $table->string('status', 10)->default('pending'); // pending | confirmed | dismissed
            $table->foreignId('reviewed_by')->nullable()->constrained('users');
            $table->timestampTz('reviewed_at')->nullable();
            $table->text('review_note')->nullable();
            $table->timestamps();
            $table->index(['status', 'created_at']);
        });

        Schema::create('behavior_flag_anecdote', function (Blueprint $table) {
            $table->foreignId('behavior_flag_id')->constrained()->cascadeOnDelete();
            $table->foreignUuid('anecdote_id')->constrained()->cascadeOnDelete();
            $table->primary(['behavior_flag_id', 'anecdote_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('behavior_flag_anecdote');
        Schema::dropIfExists('behavior_flags');
    }
};
