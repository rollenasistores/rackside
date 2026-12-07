<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Artisan::command('rackside:keygen', function () {
    $seed = random_bytes(SODIUM_CRYPTO_SIGN_SEEDBYTES);
    $public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
    $this->line('Keep this secret, in the API\'s environment:');
    $this->line('RACKSIDE_SIGNING_KEY='.base64_encode($seed));
    $this->newLine();
    $this->line('Build the Mac app with this public key:');
    $this->line('RACKSIDE_ENTITLEMENT_KEY='.base64_encode($public));
})->purpose('Create the key pair that signs account entitlements');
