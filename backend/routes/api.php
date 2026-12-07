<?php

use App\Http\Controllers\Api\AppAuthController;
use App\Http\Controllers\Api\AuthController;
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

Route::get('/oauth/providers', [OAuthController::class, 'providers']);
Route::get('/oauth/{provider}/url', [OAuthController::class, 'url']);

Route::middleware('auth:sanctum')->group(function () {
    // Both the website and the Mac app.
    Route::get('/me', [AuthController::class, 'me']);
    Route::post('/logout', [AuthController::class, 'logout']);

    // Only the website: a token held by a Mac cannot sign in other Macs or sign them out.
    Route::middleware('ability:web')->group(function () {
        Route::post('/app/authorize', [AppAuthController::class, 'authorizeApp']);
        Route::get('/devices', [AppAuthController::class, 'devices']);
        Route::delete('/devices/{id}', [AppAuthController::class, 'revokeDevice']);
    });
});
