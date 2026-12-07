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

    // The custom URL scheme the Mac app registers, used to hand a sign-in back to it.
    'app_scheme' => 'rackside',

    // Minutes a sign-in code for the Mac app stays valid.
    'app_code_lifetime' => 5,
];
