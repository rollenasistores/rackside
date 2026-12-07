<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppAuthCode;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * Signing the Mac app in through the browser.
 *
 * The app opens the website with a challenge: the SHA-256 of a secret only it knows. After the
 * person signs in, the website asks for a code bound to that challenge and sends it to the app
 * through its URL scheme. The app trades the code plus the secret for a token. Another program
 * that catches the URL has the code but not the secret, so the code is useless to it.
 */
class AppAuthController extends Controller
{
    public function authorizeApp(Request $request): JsonResponse
    {
        $data = $request->validate([
            'challenge' => ['required', 'string', 'regex:/^[A-Za-z0-9_-]{43}$/'],
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        $code = Str::random(48);
        AppAuthCode::create([
            'user_id' => $request->user()->id,
            'code_hash' => hash('sha256', $code),
            'challenge' => $data['challenge'],
            'device_name' => $data['device_name'] ?? 'Mac',
            'expires_at' => now()->addMinutes(config('rackside.app_code_lifetime')),
        ]);

        return response()->json(['code' => $code, 'scheme' => config('rackside.app_scheme')], 201);
    }

    public function token(Request $request): JsonResponse
    {
        $data = $request->validate([
            'code' => ['required', 'string', 'max:100'],
            'verifier' => ['required', 'string', 'min:43', 'max:128'],
        ]);

        $record = AppAuthCode::where('code_hash', hash('sha256', $data['code']))->first();
        // A code works once, whether or not the attempt succeeds.
        $record?->delete();

        $challenge = rtrim(strtr(base64_encode(hash('sha256', $data['verifier'], true)), '+/', '-_'), '=');
        if (! $record || $record->expires_at->isPast() || ! hash_equals($record->challenge, $challenge)) {
            throw ValidationException::withMessages(['code' => 'This sign-in has expired. Start again from the app.']);
        }

        $user = $record->user;
        $token = $user->createToken('app:'.$record->device_name, ['app']);

        return response()->json([
            'token' => $token->plainTextToken,
            'user' => $user->profile(),
            'entitlement' => $user->entitlement(),
        ]);
    }

    /** The Macs signed in to this account. */
    public function devices(Request $request): JsonResponse
    {
        $devices = $request->user()->tokens()
            ->where('name', 'like', 'app:%')
            ->latest()
            ->get()
            ->map(fn ($token) => [
                'id' => $token->id,
                'name' => Str::after($token->name, 'app:'),
                'signed_in_at' => $token->created_at,
                'last_used_at' => $token->last_used_at,
            ]);

        return response()->json(['devices' => $devices]);
    }

    public function revokeDevice(Request $request, int $id): JsonResponse
    {
        $request->user()->tokens()->where('name', 'like', 'app:%')->whereKey($id)->delete();

        return response()->json(null, 204);
    }
}
