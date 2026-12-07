<?php

namespace App\Notifications;

use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

/** The email with a link to choose a new password. The link opens the website. */
class ResetPassword extends Notification
{
    public function __construct(private string $token) {}

    /** @return array<int, string> */
    public function via(object $notifiable): array
    {
        return ['mail'];
    }

    public function toMail(object $notifiable): MailMessage
    {
        $url = rtrim((string) config('app.url'), '/').'/reset-password?'.http_build_query([
            'token' => $this->token,
            'email' => $notifiable->email,
        ]);
        $minutes = (int) config('auth.passwords.users.expire');

        return (new MailMessage)
            ->subject('Reset your Rackside password')
            ->line('Someone asked to reset the password of your Rackside account. If that was you, choose a new one:')
            ->action('Choose a new password', $url)
            ->line("The link works for {$minutes} minutes and only once.")
            ->line('If you did not ask for this, ignore this email. Your password has not changed.');
    }
}
