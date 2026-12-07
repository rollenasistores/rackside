<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Notifications\VerifyEmail;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Password;
use Illuminate\Validation\Rules\Password as PasswordRule;
use Illuminate\Validation\ValidationException;

/**
 * Everything that depends on sending email: confirming an address and resetting a password.
 * It is all switched off until a real mailer is configured.
 */
class EmailController extends Controller
{
    /** True once MAIL_MAILER points at something that delivers mail. */
    public static function enabled(): bool
    {
        return ! in_array(config('mail.default'), [null, '', 'log', 'array'], true);
    }

    /** What the website should offer. */
    public function features(): JsonResponse
    {
        return response()->json(['email' => self::enabled()]);
    }

    /** Sends a reset link. The answer is the same whether or not the address has an account. */
    public function forgot(Request $request): JsonResponse
    {
        abort_unless(self::enabled(), 404);
        $data = $request->validate(['email' => ['required', 'string', 'email']]);

        try {
            Password::sendResetLink(['email' => strtolower($data['email'])]);
        } catch (\Throwable $error) {
            report($error);
        }

        return response()->json(['sent' => true]);
    }

    public function reset(Request $request): JsonResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string'],
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'confirmed', PasswordRule::min(8)],
        ]);
        $data['email'] = strtolower($data['email']);

        $status = Password::reset($data, function (User $user, string $password) {
            $user->password = $password;
            // Opening the link proved the address is theirs.
            $user->email_verified_at ??= now();
            $user->save();
            // Whoever knew the old password is signed out, on the website and on every Mac.
            $user->tokens()->delete();
        });

        if ($status !== Password::PASSWORD_RESET) {
            throw ValidationException::withMessages(['token' => 'This link is not valid any more. Ask for a new one.']);
        }

        return response()->json(['reset' => true]);
    }

    /** Confirms an address from the link in the email. */
    public function verify(Request $request): JsonResponse
    {
        $data = $request->validate([
            'id' => ['required', 'integer'],
            'expires' => ['required', 'integer'],
            'signature' => ['required', 'string'],
        ]);

        $user = User::find($data['id']);
        $valid = $user
            && (int) $data['expires'] >= now()->timestamp
            && hash_equals(VerifyEmail::signature($user, (int) $data['expires']), $data['signature']);
        if (! $valid) {
            throw ValidationException::withMessages(['signature' => 'This link is not valid any more. Ask for a new one from your account page.']);
        }

        $user->email_verified_at ??= now();
        $user->save();

        return response()->json(['verified' => true]);
    }

    /** Sends the confirmation email again. */
    public function resend(Request $request): JsonResponse
    {
        abort_unless(self::enabled(), 404);
        $user = $request->user();
        if ($user->email_verified_at === null) {
            $user->notify(new VerifyEmail);
        }

        return response()->json(['sent' => true]);
    }
}
