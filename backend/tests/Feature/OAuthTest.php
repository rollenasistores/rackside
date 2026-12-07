<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class OAuthTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config([
            'app.url' => 'https://rackside.test',
            'rackside.oauth.github' => ['client_id' => 'gh-id', 'client_secret' => 'gh-secret'],
        ]);
    }

    private function fakeGitHub(array $emails = [['email' => 'Ada@Example.com', 'primary' => true, 'verified' => true]]): void
    {
        Http::fake([
            'github.com/login/oauth/access_token' => Http::response(['access_token' => 'gh-token']),
            'api.github.com/user' => Http::response(['id' => 4242, 'login' => 'ada', 'name' => 'Ada Lovelace']),
            'api.github.com/user/emails' => Http::response($emails),
        ]);
    }

    public function test_only_configured_providers_are_offered(): void
    {
        $this->getJson('/api/oauth/providers')->assertOk()->assertExactJson(['providers' => ['github']]);
        $this->getJson('/api/oauth/google/url?state='.str_repeat('a', 32))->assertNotFound();

        config(['rackside.oauth.github.client_secret' => null]);
        $this->getJson('/api/oauth/providers')->assertOk()->assertExactJson(['providers' => []]);
        $this->getJson('/api/oauth/github/url?state='.str_repeat('a', 32))->assertNotFound();
        $this->postJson('/api/oauth/gitlab/session', ['code' => 'x'])->assertNotFound();
    }

    public function test_the_sign_in_address_returns_to_the_website(): void
    {
        $url = $this->getJson('/api/oauth/github/url?state='.str_repeat('a', 32))->assertOk()->json('url');
        parse_str(parse_url($url, PHP_URL_QUERY), $query);

        $this->assertStringStartsWith('https://github.com/login/oauth/authorize?', $url);
        $this->assertSame('gh-id', $query['client_id']);
        $this->assertSame('https://rackside.test/auth/github/callback', $query['redirect_uri']);
        $this->assertSame(str_repeat('a', 32), $query['state']);
        $this->assertStringNotContainsString('gh-secret', $url);
    }

    public function test_a_first_sign_in_creates_an_account_and_the_next_one_reuses_it(): void
    {
        $this->fakeGitHub();

        $token = $this->postJson('/api/oauth/github/session', ['code' => 'abc'])
            ->assertOk()->assertJsonPath('user.email', 'ada@example.com')->assertJsonPath('user.name', 'Ada Lovelace')
            ->json('token');
        $this->withToken($token)->getJson('/api/devices')->assertOk();

        $this->postJson('/api/oauth/github/session', ['code' => 'def'])->assertOk();
        $this->assertSame(1, User::count());
        $this->assertSame('4242', User::first()->github_id);
        $this->assertNull(User::first()->password);
    }

    public function test_it_signs_in_to_the_existing_account_with_the_same_address(): void
    {
        $user = User::create(['name' => 'Ada', 'email' => 'ada@example.com', 'password' => 'correct horse']);
        $user->forceFill(['email_verified_at' => now()])->save();
        $this->fakeGitHub();

        $this->postJson('/api/oauth/github/session', ['code' => 'abc'])->assertOk()->assertJsonPath('user.id', $user->id);
        $this->assertSame(1, User::count());
        // The password still works.
        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'correct horse'])->assertOk();
    }

    public function test_an_account_made_with_someone_elses_address_is_handed_to_its_owner(): void
    {
        // Somebody registers with an address they do not own and keeps a session.
        $squatter = $this->postJson('/api/register', [
            'name' => 'Mallory', 'email' => 'ada@example.com',
            'password' => 'known to mallory', 'password_confirmation' => 'known to mallory',
        ])->assertCreated()->json('token');
        $this->fakeGitHub();

        $this->postJson('/api/oauth/github/session', ['code' => 'abc'])->assertOk();

        $this->assertSame(1, User::count());
        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'known to mallory'])->assertUnprocessable();
        $this->app['auth']->forgetGuards();
        $this->withToken($squatter)->getJson('/api/me')->assertUnauthorized();
    }

    public function test_an_unverified_address_is_refused(): void
    {
        $this->fakeGitHub([['email' => 'ada@example.com', 'primary' => true, 'verified' => false]]);

        $this->postJson('/api/oauth/github/session', ['code' => 'abc'])->assertUnprocessable();
        $this->assertSame(0, User::count());
    }

    public function test_a_refused_code_signs_nobody_in(): void
    {
        Http::fake(['github.com/login/oauth/access_token' => Http::response(['error' => 'bad_verification_code'])]);

        $this->postJson('/api/oauth/github/session', ['code' => 'abc'])->assertUnprocessable();
    }

    public function test_an_account_without_a_password_cannot_sign_in_with_one(): void
    {
        $this->fakeGitHub();
        $this->postJson('/api/oauth/github/session', ['code' => 'abc'])->assertOk();

        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => ''])->assertUnprocessable();
        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'anything'])->assertUnprocessable();
    }
}
