<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Notifications\VerifyEmail;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;

/**
 * Accounts for the website. Its sessions are Sanctum tokens with the "web" ability,
 * which the website keeps in an HTTP-only cookie.
 */
class AuthController extends Controller
{
    public function register(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'email' => ['required', 'string', 'lowercase', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'confirmed', Password::min(8)],
        ]);

        $user = User::create($data);
        if (EmailController::enabled()) {
            try {
                $user->notify(new VerifyEmail);
            } catch (\Throwable $error) {
                // The account exists either way; the confirmation can be sent again from the account page.
                report($error);
            }
        }

        return $this->session($user, 201);
    }

    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string'],
        ]);

        $user = User::where('email', strtolower($data['email']))->first();
        // An account made with GitHub has no password to check.
        if (! $user || $user->password === null || ! Hash::check($data['password'], $user->password)) {
            // The same answer for an unknown address and a wrong password.
            throw ValidationException::withMessages(['email' => 'The email or password is not correct.']);
        }

        return $this->session($user);
    }

    public function me(Request $request): JsonResponse
    {
        $user = $request->user();
        $body = ['user' => $user->profile()];
        // Only a Mac needs the signed copy.
        if ($user->currentAccessToken()->can('app')) {
            $body['entitlement'] = $user->entitlement();
        }

        return response()->json($body);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()->delete();

        return response()->json(null, 204);
    }

    private function session(User $user, int $status = 200): JsonResponse
    {
        $token = $user->createToken('web', ['web'], now()->addDays(30));

        return response()->json(['token' => $token->plainTextToken, 'user' => $user->profile()], $status);
    }
}
