<?php

use App\Http\Controllers\Api\AppAuthController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\EmailController;
use App\Http\Controllers\Api\OAuthController;
use Illuminate\Support\Facades\Route;

Route::get('/limits', fn () => [
    'guest_server_limit' => config('rackside.guest_server_limit'),
    'account_server_limit' => config('rackside.account_server_limit'),
]);

Route::middleware('throttle:10,1')->group(function () {
    Route::post('/register', [AuthController::class, 'register']);
    Route::post('/login', [AuthController::class, 'login']);
    Route::post('/app/token', [AppAuthController::class, 'token']);
    Route::post('/oauth/{provider}/session', [OAuthController::class, 'session']);
});

Route::get('/features', [EmailController::class, 'features']);

// Each of these can send an email or try a secret, so they are limited harder.
Route::middleware('throttle:5,1,email')->group(function () {
    Route::post('/password/forgot', [EmailController::class, 'forgot']);
    Route::post('/password/reset', [EmailController::class, 'reset']);
    Route::post('/email/verify', [EmailController::class, 'verify']);
});

Route::get('/oauth/providers', [OAuthController::class, 'providers']);
Route::get('/oauth/{provider}/url', [OAuthController::class, 'url']);

Route::middleware('auth:sanctum')->group(function () {
    // Both the website and the Mac app.
    Route::get('/me', [AuthController::class, 'me']);
    Route::post('/logout', [AuthController::class, 'logout']);

    // Only the website: a token held by a Mac cannot sign in other Macs or sign them out.
    Route::middleware('ability:web')->group(function () {
        Route::post('/email/resend', [EmailController::class, 'resend'])->middleware('throttle:3,1,resend');
        Route::post('/app/authorize', [AppAuthController::class, 'authorizeApp']);
        Route::get('/devices', [AppAuthController::class, 'devices']);
        Route::delete('/devices/{id}', [AppAuthController::class, 'revokeDevice']);
    });
});
