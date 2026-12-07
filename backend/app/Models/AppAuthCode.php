<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * A short-lived, single-use code that lets the Mac app finish a sign-in started in the browser.
 */
#[Fillable(['user_id', 'code_hash', 'challenge', 'device_name', 'expires_at'])]
class AppAuthCode extends Model
{
    protected function casts(): array
    {
        return ['expires_at' => 'datetime'];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
