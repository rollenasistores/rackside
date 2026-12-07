<?php

namespace App\Notifications;

use App\Models\User;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

/** The email that asks a new account to confirm its address. The link opens the website. */
class VerifyEmail extends Notification
{
    /** Days a confirmation link stays valid. */
    public const LIFETIME_DAYS = 3;

    /** @return array<int, string> */
    public function via(object $notifiable): array
    {
        return ['mail'];
    }

    public function toMail(object $notifiable): MailMessage
    {
        $expires = now()->addDays(self::LIFETIME_DAYS)->timestamp;
        $url = rtrim((string) config('app.url'), '/').'/verify-email?'.http_build_query([
            'id' => $notifiable->id,
            'expires' => $expires,
            'signature' => self::signature($notifiable, $expires),
        ]);

        return (new MailMessage)
            ->subject('Confirm your email address for Rackside')
            ->line('Confirm that this address is yours to finish setting up your Rackside account.')
            ->action('Confirm email address', $url)
            ->line('The link works for '.self::LIFETIME_DAYS.' days.')
            ->line('If you did not create a Rackside account, ignore this email.');
    }

    /** Ties a link to one account, one address and one expiry, so none of them can be swapped. */
    public static function signature(User $user, int $expires): string
    {
        return hash_hmac('sha256', "verify-email|{$user->id}|{$user->email}|{$expires}", (string) config('app.key'));
    }
}
