<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AccountTest extends TestCase
{
    use RefreshDatabase;

    private string $publicKey;

    protected function setUp(): void
    {
        parent::setUp();
        $seed = random_bytes(SODIUM_CRYPTO_SIGN_SEEDBYTES);
        $this->publicKey = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
        config(['rackside.signing_key' => base64_encode($seed)]);
    }

    private function challenge(string $verifier): string
    {
        return rtrim(strtr(base64_encode(hash('sha256', $verifier, true)), '+/', '-_'), '=');
    }

    private function register(): string
    {
        return $this->postJson('/api/register', [
            'name' => 'Ada', 'email' => 'ada@example.com',
            'password' => 'correct horse', 'password_confirmation' => 'correct horse',
        ])->assertCreated()->json('token');
    }

    public function test_registering_signs_in_and_reports_the_account_limit(): void
    {
        $token = $this->register();

        $this->withToken($token)->getJson('/api/me')
            ->assertOk()
            ->assertJsonPath('user.email', 'ada@example.com')
            ->assertJsonPath('user.server_limit', null);
    }

    public function test_an_email_can_register_once(): void
    {
        $this->register();
        $this->postJson('/api/register', [
            'name' => 'Other', 'email' => 'ada@example.com',
            'password' => 'another one', 'password_confirmation' => 'another one',
        ])->assertUnprocessable()->assertJsonValidationErrors('email');
    }

    public function test_login_rejects_a_wrong_password_and_accepts_the_right_one(): void
    {
        $this->register();

        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'nope'])
            ->assertUnprocessable();
        $this->postJson('/api/login', ['email' => 'ADA@example.com', 'password' => 'correct horse'])
            ->assertOk()->assertJsonStructure(['token', 'user' => ['id', 'name', 'email', 'server_limit']]);
    }

    public function test_logout_ends_the_session(): void
    {
        $token = $this->register();
        $this->withToken($token)->postJson('/api/logout')->assertNoContent();

        $this->app['auth']->forgetGuards();
        $this->withToken($token)->getJson('/api/me')->assertUnauthorized();
    }

    public function test_the_mac_app_signs_in_with_a_code_and_its_secret(): void
    {
        $web = $this->register();
        $verifier = str_repeat('v', 64);

        $code = $this->withToken($web)->postJson('/api/app/authorize', [
            'challenge' => $this->challenge($verifier), 'device_name' => 'Ada’s MacBook',
        ])->assertCreated()->json('code');

        $response = $this->postJson('/api/app/token', ['code' => $code, 'verifier' => $verifier])
            ->assertOk()->assertJsonPath('user.email', 'ada@example.com');
        $app = $response->json('token');

        // The Mac gets its entitlement signed, with an expiry about a month away.
        $payload = base64_decode($response->json('entitlement.payload'));
        $signature = base64_decode($response->json('entitlement.signature'));
        $this->assertTrue(sodium_crypto_sign_verify_detached($signature, $payload, $this->publicKey));
        $claims = json_decode($payload, true);
        $this->assertSame('ada@example.com', $claims['email']);
        $this->assertNull($claims['server_limit']);
        $this->assertEqualsWithDelta(now()->addDays(30)->timestamp, $claims['expires_at'], 5);

        $this->app['auth']->forgetGuards();
        $this->withToken($app)->getJson('/api/me')->assertOk()->assertJsonStructure(['entitlement' => ['payload', 'signature']]);

        // The website's own session has no use for one.
        $this->app['auth']->forgetGuards();
        $this->withToken($web)->getJson('/api/me')->assertOk()->assertJsonMissingPath('entitlement');

        // The code cannot be used a second time.
        $this->postJson('/api/app/token', ['code' => $code, 'verifier' => $verifier])->assertUnprocessable();

        $this->app['auth']->forgetGuards();
        $this->withToken($web)->getJson('/api/devices')
            ->assertOk()->assertJsonCount(1, 'devices')->assertJsonPath('devices.0.name', 'Ada’s MacBook');
    }

    public function test_a_code_is_useless_without_the_secret_or_after_it_expires(): void
    {
        $web = $this->register();
        $verifier = str_repeat('v', 64);
        $authorize = fn () => $this->withToken($web)->postJson('/api/app/authorize', [
            'challenge' => $this->challenge($verifier),
        ])->json('code');

        $this->postJson('/api/app/token', ['code' => $authorize(), 'verifier' => str_repeat('x', 64)])
            ->assertUnprocessable();

        $code = $authorize();
        $this->travel(6)->minutes();
        $this->postJson('/api/app/token', ['code' => $code, 'verifier' => $verifier])->assertUnprocessable();
    }

    public function test_a_mac_cannot_authorize_or_list_other_macs(): void
    {
        $user = User::factory()->create();
        $app = $user->createToken('app:Mac', ['app'])->plainTextToken;

        $this->withToken($app)->postJson('/api/app/authorize', ['challenge' => str_repeat('a', 43)])->assertForbidden();
        $this->withToken($app)->getJson('/api/devices')->assertForbidden();
    }

    public function test_revoking_a_device_signs_that_mac_out(): void
    {
        $user = User::factory()->create();
        $web = $user->createToken('web', ['web'])->plainTextToken;
        $device = $user->createToken('app:Mac', ['app']);

        $this->withToken($web)->deleteJson('/api/devices/'.$device->accessToken->id)->assertNoContent();

        $this->app['auth']->forgetGuards();
        $this->withToken($device->plainTextToken)->getJson('/api/me')->assertUnauthorized();
    }

    public function test_limits_are_public(): void
    {
        $this->getJson('/api/limits')->assertOk()->assertJsonPath('guest_server_limit', 2);
    }
}
