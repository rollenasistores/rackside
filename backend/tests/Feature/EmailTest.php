<?php

namespace Tests\Feature;

use App\Models\User;
use App\Notifications\ResetPassword;
use App\Notifications\VerifyEmail;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class EmailTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config(['mail.default' => 'smtp', 'app.url' => 'https://rackside.test']);
        Notification::fake();
    }

    private function register(): array
    {
        return $this->postJson('/api/register', [
            'name' => 'Ada', 'email' => 'ada@example.com',
            'password' => 'correct horse', 'password_confirmation' => 'correct horse',
        ])->assertCreated()->json();
    }

    /** The query of the link in a sent notification. */
    private function link(string $notification): array
    {
        $url = '';
        Notification::assertSentTo(User::first(), $notification, function ($sent) use (&$url) {
            $url = $sent->toMail(User::first())->actionUrl;

            return true;
        });
        parse_str(parse_url($url, PHP_URL_QUERY), $query);

        return ['path' => parse_url($url, PHP_URL_HOST).parse_url($url, PHP_URL_PATH)] + $query;
    }

    public function test_email_features_are_off_without_a_mailer(): void
    {
        config(['mail.default' => 'log']);

        $this->getJson('/api/features')->assertExactJson(['email' => false]);
        $this->postJson('/api/password/forgot', ['email' => 'ada@example.com'])->assertNotFound();
        $this->register();
        Notification::assertNothingSent();
    }

    public function test_registering_sends_a_link_that_confirms_the_address(): void
    {
        $session = $this->register();
        $this->assertFalse($session['user']['email_verified']);
        $link = $this->link(VerifyEmail::class);
        $this->assertSame('rackside.test/verify-email', $link['path']);

        $this->postJson('/api/email/verify', ['id' => $link['id'], 'expires' => $link['expires'], 'signature' => 'wrong'])
            ->assertUnprocessable();
        $this->postJson('/api/email/verify', ['id' => $link['id'], 'expires' => $link['expires'] + 1, 'signature' => $link['signature']])
            ->assertUnprocessable();
        $this->assertNull(User::first()->email_verified_at);

        $this->postJson('/api/email/verify', $link)->assertOk();
        $this->withToken($session['token'])->getJson('/api/me')->assertJsonPath('user.email_verified', true);
    }

    public function test_an_expired_confirmation_link_is_refused(): void
    {
        $this->register();
        $link = $this->link(VerifyEmail::class);

        $this->travel(VerifyEmail::LIFETIME_DAYS + 1)->days();
        $this->postJson('/api/email/verify', $link)->assertUnprocessable();
    }

    public function test_the_confirmation_can_be_sent_again(): void
    {
        $session = $this->register();

        $this->withToken($session['token'])->postJson('/api/email/resend')->assertOk();
        Notification::assertSentToTimes(User::first(), VerifyEmail::class, 2);
    }

    public function test_a_reset_link_sets_a_new_password_and_signs_everything_out(): void
    {
        $session = $this->register();

        $this->postJson('/api/password/forgot', ['email' => 'Ada@Example.com'])->assertOk();
        $link = $this->link(ResetPassword::class);
        $this->assertSame('rackside.test/reset-password', $link['path']);

        $new = ['email' => $link['email'], 'password' => 'a new password', 'password_confirmation' => 'a new password'];
        $this->postJson('/api/password/reset', $new + ['token' => 'wrong'])->assertUnprocessable();
        $this->postJson('/api/password/reset', $new + ['token' => $link['token']])->assertOk();

        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'correct horse'])->assertUnprocessable();
        $this->postJson('/api/login', ['email' => 'ada@example.com', 'password' => 'a new password'])->assertOk();
        // The link works once, and the old session is gone.
        $this->travel(2)->minutes();
        $this->postJson('/api/password/reset', $new + ['token' => $link['token']])->assertUnprocessable();
        $this->app['auth']->forgetGuards();
        $this->withToken($session['token'])->getJson('/api/me')->assertUnauthorized();
        $this->assertNotNull(User::first()->email_verified_at);
    }

    public function test_asking_for_a_reset_does_not_reveal_whether_an_account_exists(): void
    {
        $this->postJson('/api/password/forgot', ['email' => 'nobody@example.com'])->assertOk()->assertExactJson(['sent' => true]);
        Notification::assertNothingSent();
    }
}
