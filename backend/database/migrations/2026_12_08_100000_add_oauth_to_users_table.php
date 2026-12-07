<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            // The account's id at each provider, once it has signed in that way.
            $table->string('github_id')->nullable()->unique();
            $table->string('google_id')->nullable()->unique();
            // An account made through a provider has no password of its own.
            $table->string('password')->nullable()->change();
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropUnique(['github_id']);
            $table->dropUnique(['google_id']);
            $table->dropColumn(['github_id', 'google_id']);
        });
    }
};
