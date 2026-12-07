<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable(['name', 'email', 'password'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
        ];
    }

    /**
     * What the website and the Mac app are told about an account.
     *
     * @return array<string, mixed>
     */
    public function profile(): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'email' => $this->email,
            'server_limit' => config('rackside.account_server_limit'),
        ];
    }

    /**
     * The profile with an expiry, signed so the Mac app can tell it came from this service.
     *
     * @return array{payload: string, signature: string}
     */
    public function entitlement(): array
    {
        $seed = base64_decode((string) config('rackside.signing_key'), true);
        if ($seed === false || strlen($seed) !== SODIUM_CRYPTO_SIGN_SEEDBYTES) {
            throw new \RuntimeException('RACKSIDE_SIGNING_KEY is not set. Create one with: php artisan rackside:keygen');
        }
        $secret = sodium_crypto_sign_secretkey(sodium_crypto_sign_seed_keypair($seed));

        $payload = json_encode($this->profile() + [
            'issued_at' => now()->timestamp,
            'expires_at' => now()->addDays(config('rackside.entitlement_lifetime'))->timestamp,
        ]);

        return [
            'payload' => base64_encode($payload),
            'signature' => base64_encode(sodium_crypto_sign_detached($payload, $secret)),
        ];
    }
}
