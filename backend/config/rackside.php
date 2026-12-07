<?php

return [
    /*
     | How many servers the Mac app may hold. The app enforces the guest limit on its own while
     | signed out; the account limit is sent to it after sign-in. Null means no limit.
     */
    'guest_server_limit' => (int) env('RACKSIDE_GUEST_SERVER_LIMIT', 2),
    'account_server_limit' => env('RACKSIDE_ACCOUNT_SERVER_LIMIT') === null
        ? null
        : (int) env('RACKSIDE_ACCOUNT_SERVER_LIMIT'),

    /*
     | The Ed25519 seed (base64, 32 bytes) that signs what an account is entitled to. The Mac app
     | only believes an entitlement signed with it, so a look-alike service cannot lift the limit.
     | Create one with `php artisan rackside:keygen`.
     */
    'signing_key' => env('RACKSIDE_SIGNING_KEY'),

    // Days a signed entitlement stays valid. The app renews it whenever it is opened.
    'entitlement_lifetime' => 30,

    // The custom URL scheme the Mac app registers, used to hand a sign-in back to it.
    'app_scheme' => 'rackside',

    // Minutes a sign-in code for the Mac app stays valid.
    'app_code_lifetime' => 5,

    /*
     | Sign-in with another account. A provider is offered only when both of its values are set.
     | Register the callback as <site>/auth/github/callback or <site>/auth/google/callback.
     */
    'oauth' => [
        'github' => ['client_id' => env('GITHUB_CLIENT_ID'), 'client_secret' => env('GITHUB_CLIENT_SECRET')],
        'google' => ['client_id' => env('GOOGLE_CLIENT_ID'), 'client_secret' => env('GOOGLE_CLIENT_SECRET')],
    ],
];
