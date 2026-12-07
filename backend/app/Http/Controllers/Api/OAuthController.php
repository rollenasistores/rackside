<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Validation\ValidationException;

/**
 * Sign-in with GitHub or Google. The website sends the person to the provider and brings back
 * a code; this exchanges the code, so the client secrets never leave this service.
 */
class OAuthController extends Controller
{
    private const PROVIDERS = [
        'github' => [
            'authorize' => 'https://github.com/login/oauth/authorize',
            'token' => 'https://github.com/login/oauth/access_token',
            'scope' => 'read:user user:email',
        ],
        'google' => [
            'authorize' => 'https://accounts.google.com/o/oauth2/v2/auth',
            'token' => 'https://oauth2.googleapis.com/token',
            'scope' => 'openid email profile',
        ],
    ];

    /** The providers that are set up, for the sign-in page to offer. */
    public function providers(): JsonResponse
    {
        return response()->json([
            'providers' => array_values(array_filter(array_keys(self::PROVIDERS), fn ($name) => $this->credentials($name) !== null)),
        ]);
    }

    /** Where to send the person. The website supplies the state and checks it on the way back. */
    public function url(Request $request, string $provider): JsonResponse
    {
        $credentials = $this->credentialsOrFail($provider);
        $data = $request->validate(['state' => ['required', 'string', 'min:16', 'max:128']]);

        $query = http_build_query([
            'client_id' => $credentials['client_id'],
            'redirect_uri' => $this->callback($provider),
            'scope' => self::PROVIDERS[$provider]['scope'],
            'state' => $data['state'],
            'response_type' => 'code',
        ]);

        return response()->json(['url' => self::PROVIDERS[$provider]['authorize'].'?'.$query]);
    }

    /** Exchanges the code for the person's profile and signs them in, creating the account if needed. */
    public function session(Request $request, string $provider): JsonResponse
    {
        $credentials = $this->credentialsOrFail($provider);
        $data = $request->validate(['code' => ['required', 'string', 'max:2048']]);

        $token = Http::asForm()->acceptJson()->timeout(10)->post(self::PROVIDERS[$provider]['token'], [
            'client_id' => $credentials['client_id'],
            'client_secret' => $credentials['client_secret'],
            'code' => $data['code'],
            'redirect_uri' => $this->callback($provider),
            'grant_type' => 'authorization_code',
        ])->json('access_token');
        if (! is_string($token) || $token === '') {
            $this->fail('That sign-in could not be completed. Try again.');
        }

        $profile = $provider === 'github' ? $this->github($token) : $this->google($token);
        if ($profile === null) {
            $this->fail('Your '.ucfirst($provider).' account has no verified email address to sign in with.');
        }

        $column = $provider.'_id';
        $user = DB::transaction(function () use ($column, $profile) {
            $user = User::where($column, $profile['id'])->first()
                // The provider vouches for the address, so it can sign in to the account that has it.
                ?? User::where('email', $profile['email'])->first();
            if (! $user) {
                $user = new User(['name' => $profile['name'], 'email' => $profile['email']]);
            } elseif ($user->{$column} === null && $user->email_verified_at === null) {
                // Nobody proved they own this address when the account was made, so whoever made it
                // may not be its owner. The provider's word settles it: the old password and
                // sessions stop working.
                $user->password = null;
                $user->tokens()->delete();
            }
            $user->email_verified_at ??= now();
            $user->{$column} = $profile['id'];
            $user->save();

            return $user;
        });

        $session = $user->createToken('web', ['web'], now()->addDays(30));

        return response()->json(['token' => $session->plainTextToken, 'user' => $user->profile()]);
    }

    /** @return array{id: string, name: string, email: string}|null */
    private function github(string $token): ?array
    {
        $api = Http::withToken($token)->acceptJson()->timeout(10);
        $user = $api->get('https://api.github.com/user')->json();
        $emails = $api->get('https://api.github.com/user/emails')->json();
        if (! is_array($user) || ! isset($user['id']) || ! is_array($emails)) {
            return null;
        }
        $email = collect($emails)->first(fn ($item) => ($item['primary'] ?? false) && ($item['verified'] ?? false))['email'] ?? null;
        if (! is_string($email)) {
            return null;
        }

        return [
            'id' => (string) $user['id'],
            'name' => mb_substr((string) ($user['name'] ?? $user['login'] ?? 'GitHub user'), 0, 100),
            'email' => strtolower($email),
        ];
    }

    /** @return array{id: string, name: string, email: string}|null */
    private function google(string $token): ?array
    {
        $user = Http::withToken($token)->acceptJson()->timeout(10)
            ->get('https://openidconnect.googleapis.com/v1/userinfo')->json();
        if (! is_array($user) || ! isset($user['sub'], $user['email']) || ! ($user['email_verified'] ?? false)) {
            return null;
        }

        return [
            'id' => (string) $user['sub'],
            'name' => mb_substr((string) ($user['name'] ?? 'Google user'), 0, 100),
            'email' => strtolower($user['email']),
        ];
    }

    /** The address the provider sends the person back to, on the website. */
    private function callback(string $provider): string
    {
        return rtrim((string) config('app.url'), '/')."/auth/{$provider}/callback";
    }

    /** @return array{client_id: string, client_secret: string}|null */
    private function credentials(string $provider): ?array
    {
        $credentials = config("rackside.oauth.{$provider}");

        return is_array($credentials) && ! empty($credentials['client_id']) && ! empty($credentials['client_secret'])
            ? $credentials
            : null;
    }

    /** @return array{client_id: string, client_secret: string} */
    private function credentialsOrFail(string $provider): array
    {
        return $this->credentials($provider) ?? abort(404);
    }

    private function fail(string $message): never
    {
        throw ValidationException::withMessages(['provider' => $message]);
    }
}
