<p align="center"><img src="Resources/logo.svg" width="96" height="96" alt="Rackside logo"></p>

# Rackside

A native macOS app for looking after Linux servers over SSH.

Nothing is installed on the server. Rackside logs in over SSH, runs ordinary commands (`ps`, `systemctl`, `docker`, `df`) and shows the results as an interface.

## Features

- **Overview**: CPU, memory, swap, network and disk usage with live charts, plus OS, kernel, uptime and load.
- **Processes**: sortable, searchable list; quit or force quit.
- **Services**: systemd units with state and start-at-boot; start, stop, restart, enable, disable, read the journal.
- **Docker**: containers with CPU and memory, images, volumes and networks; create a container from an image, start, stop, restart, remove, read logs.
- **Files**: browse over SFTP, upload and download files or whole folders with their permissions (drag and drop works), rename, delete, and edit text files in place.
- **Terminal**: tabbed shells on the same connection.
- **Logs**: the systemd journal by level, or any log file under `/var/log`, with live follow and filtering.
- **Ports**: listening ports with the process behind each one and whether other machines can reach it, plus open connections.
- **Firewall**: the ufw firewall: whether it is on, its rules in order, add and delete rules, turn it on or off. Rackside warns before a change that would shut SSH out.
- **Certificates**: the TLS certificates Let's Encrypt, nginx and Apache use, with the days each has left; renew a Let's Encrypt one with certbot.
- **Cron jobs**: add, edit, pause and delete scheduled jobs for the login user or root, with schedules explained in plain words. Comments and variables in the crontab are left as they are. Jobs in `/etc/crontab` and `/etc/cron.d` are listed for reference.
- **Users**: create, edit, lock and delete users, set passwords, manage group membership, create and delete groups.
- **Packages**: installed packages and available updates with APT (Debian, Ubuntu) or DNF (AlmaLinux, Rocky, Fedora); refresh, upgrade, search, install, remove.
- **Servers**: organised in groups, searchable by name, host, group or tag. Connections that drop are retried automatically.
- **Alerts**: a Mac notification when CPU or memory stays over a limit, a disk fills up or a connection drops, and another when it recovers. Limits are in Settings (⌘,).
- **Menu bar**: every server with its state, CPU, memory and load. Rackside keeps running there when its window is closed, so alerts keep arriving.
- **Connections**: Ed25519, ECDSA and RSA keys, keys held by an SSH agent (the system's, or one named by `IdentityAgent` such as 1Password's), or a password; servers behind a jump host; new servers can be filled in from `~/.ssh/config`.
- **Accounts**: two servers without an account, no limit after signing in with a free one. See [Accounts](#accounts).

## Install

1. Download **Rackside.dmg** from the [latest release](https://github.com/rollenasistores/rackside/releases/latest) and open it.
2. Drag Rackside to Applications, then open it from there.

Rackside is not notarized by Apple yet, so macOS says it "could not verify" the download, and then the app, the first time you open each one. To allow it:

1. In the warning, choose **Done**. Do not move the file to the Trash.
2. Open **System Settings › Privacy & Security** and scroll down to **Security**.
3. Next to "Rackside was blocked", choose **Open Anyway** and enter your password.

Or run this in Terminal before you open the download, and macOS will not ask at all:

```sh
xattr -d com.apple.quarantine ~/Downloads/Rackside.dmg
```

You only do this once. Later versions install themselves from inside the app.

### With Homebrew

```sh
brew install --cask rollenasistores/rackside/rackside
```

Homebrew asks you to trust the tap the first time. Installed this way, Rackside opens without the warning above. The cask lives in [rollenasistores/homebrew-rackside](https://github.com/rollenasistores/homebrew-rackside); `scripts/bump-cask.sh` updates it after a release.

## Requirements

- macOS 15 or later. Developed and tested on Apple Silicon.
- Xcode to build (developed with Xcode 27).
- A Linux server reachable over SSH. Services and the journal need systemd, Docker needs the `docker` CLI, Ports needs `ss` (iproute2), Packages needs APT or DNF, Firewall needs `ufw`, and Certificates needs `openssl`.

## Build and run

```sh
./scripts/build-app.sh      # produces build/Rackside.app
open build/Rackside.app
./scripts/build-dmg.sh      # optional: packs it into build/Rackside.dmg, the installer attached to releases
```

While developing, `swift run Rackside` also works. Set `RACKSIDE_DATA_DIR=/some/folder` to keep a development run away from your real server list.

## Releases and updates

The app updates itself with [Sparkle](https://sparkle-project.org). It asks `https://rackside.cloud/appcast.xml` for the newest release, checks that the download is signed with the project's key, replaces itself and reopens.

```sh
VERSION=0.2.0 ./scripts/release.sh
```

That builds `Rackside.dmg` (the first install), `Rackside-0.2.0.zip` (what installed copies download) and `appcast.xml` into `build/`, and prints the `gh release create` command that publishes all three. Installed copies see the update within a day, or at once from **Rackside › Check for Updates…**.

The zip is signed with a private key that is not in this repository (`~/.config/rackside/sparkle_private_key`, or `SPARKLE_KEY_FILE`). Its public half is `SUPublicEDKey` in `scripts/build-app.sh`. If you fork the project, make your own pair with Sparkle's `generate_keys` and set `RACKSIDE_UPDATE_KEY` and `RACKSIDE_FEED_URL` when building.

To try an update before publishing, build an older number against a local feed and open it with `--args --check-for-updates`.

Without an account the app holds two servers. Signing in removes the limit. The app opens the website, you sign in or register there, and the website hands the sign-in back to the app through the `rackside://` URL scheme. The code it passes is single-use, expires after five minutes, and only works together with a secret that never left the app.

What an account allows reaches the app as an entitlement signed by the service (Ed25519), valid for 30 days and renewed whenever the app is opened. The app only believes a signature made with the service's key, so editing the app's files, or pointing it at another service, does not lift the limit. Signing a Mac out on the website takes effect the next time the app checks in.

The app is open source, so someone who changes the code and builds their own copy can remove the check. The lock holds for the app as it is distributed.

The account service is the `backend` (Laravel) and `web` (Next.js) folders. A build of the app talks to the site named by `RACKSIDE_WEB_URL` when `scripts/build-app.sh` runs; the same variable overrides it at run time. The key the app trusts is in `Sources/Rackside/Services/Account.swift`. To run your own service, create a pair with `php artisan rackside:keygen`, give the API the secret half and put the public half there.

### Run the website and API locally

```sh
cd backend && composer install && cp .env.example .env && php artisan key:generate
php artisan rackside:keygen                        # put RACKSIDE_SIGNING_KEY in .env
touch database/database.sqlite && php artisan migrate
php artisan serve --port=8090

cd web && npm install
API_URL=http://127.0.0.1:8090 npm run dev          # http://localhost:3000

# Debug builds accept a development key in place of the built-in one.
RACKSIDE_WEB_URL=http://localhost:3000 RACKSIDE_ENTITLEMENT_KEY=<public key from keygen> swift run Rackside
```

### Deploy

`deploy/docker-compose.yml` runs both on one machine and publishes the website on `127.0.0.1`. Put a reverse proxy with TLS in front of it.

```sh
cp deploy/.env.example deploy/.env      # set SITE_URL, APP_KEY and RACKSIDE_SIGNING_KEY
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
```

Sign-in with GitHub is optional: set `GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET` in `deploy/.env` and register `<SITE_URL>/auth/github/callback` as the callback of a GitHub OAuth App, or of a GitHub App with read access to email addresses. The button appears once both values are set.

Password reset and email confirmation need a way to send email: set `MAIL_MAILER=smtp` and the other `MAIL_` values in `deploy/.env`. Until then both are switched off and the links to them are hidden.

Accounts live in one SQLite file on the `data` volume. `deploy/backup.sh` copies it out, compressed and dated, and keeps the newest 30; run it from cron.

Server limits are set with `RACKSIDE_GUEST_SERVER_LIMIT` and `RACKSIDE_ACCOUNT_SERVER_LIMIT` (unset means no limit) on the API.

## The launch film

`video/` is a [Remotion](https://www.remotion.dev) project that renders the film on the website, wide and vertical, plus a short cut of each. The music, the sound effects and the voiceover are generated by scripts, so nothing in it is licensed from anyone.

```sh
cd video
npm install
npm run sound      # writes the two soundtracks
npm run voice      # speaks the voiceover with the Mac's own voices; VOICE="Zoe (Premium)" picks another
npm run render     # writes four videos into video/out
```

`src/timeline.json` holds the length of every scene and `src/voiceover.json` what is said and when. Remotion is free for individuals and small teams; larger companies need a licence.

## Security

- Passwords and key passphrases are stored in the macOS Keychain. The server list (host, port, user, key *path*, tags) is a JSON file in `~/Library/Application Support/Rackside`.
- Host keys are trusted on first use: the first connection shows the server's SHA256 fingerprint and asks. If the key later changes, Rackside refuses to connect until you accept the new one.
- Actions that need root run through `sudo` when you are not logged in as root. With password login, the same password answers sudo and is sent over the command's standard input, so it never appears in a process list. With key login, sudo must not ask for a password.
- A new user password, and an edited crontab, reach the server as a short-lived file in your home folder that only you can read; it is removed as soon as the command has used it.
- Rackside connects to your servers and, for sign-in, to the account service. The account service learns your name, email and the name of your Mac. It is never sent your servers, keys or passwords.
- A host key trusted for a server behind a jump host is trusted for that route only.

## Known limits

- Private key files must be in OpenSSH format (`-----BEGIN OPENSSH PRIVATE KEY-----`). RSA login, from a file or an agent, can be refused by servers that have disabled the old `ssh-rsa` signature; use Ed25519 or ECDSA.
- With an SSH agent, the first `IdentityAgent` in `~/.ssh/config` is used whatever host it is listed under, then `SSH_AUTH_SOCK`. Up to five of the agent's keys are tried, each on its own connection. Agent sign-in is tested against OpenSSH's `ssh-agent`; other agents speak the same protocol but are not covered by tests. Certificates and FIDO keys in an agent are skipped.
- From `~/.ssh/config`, only `HostName`, `User`, `Port`, `IdentityFile` and `ProxyJump` are read, and only when you import a host into a new server. `Include` and `Match` are not followed.
- A failed connection attempt is only closed by the server when its login grace time ends. Many failed attempts in a row can make sshd refuse new connections for a couple of minutes.
- The file editor opens UTF-8 text files up to 512 KB.
- System cron jobs (`/etc/crontab`, `/etc/cron.d`) are read-only; edit those files in Files.
- Package operations show their output when they finish, not line by line.
- Tested against Ubuntu 24.04, and Packages also against Rocky Linux 9. Other distributions should work but are not covered by tests.
- Firewall covers ufw only; firewalld and hand-written nftables or iptables rules are not shown. New rules are for incoming connections. Certificates are found in `/etc/letsencrypt/live` and in nginx and Apache configuration; other places (Caddy, Traefik, containers) are not searched. Renewing has only been tested as far as running certbot, not against a real Let's Encrypt certificate.
- Alerts only cover servers Rackside is connected to while it is running; nothing runs on the server, so a closed app sees nothing. The Settings window and notification delivery have not been covered by automated tests.
- Builds are signed ad hoc. To hand the app to other people without a Gatekeeper warning it must be signed with a Developer ID certificate and notarised.

## Project layout

| Path | What it holds |
| --- | --- |
| `Sources/RacksideCore` | Models, the remote commands, and parsers for their output. No UI or networking. |
| `Resources` | The logo (`logo.svg`) and the app icon made from it. |
| `Sources/Rackside/Services` | Account sign-in, SSH connection (commands, sudo, SFTP, shell), Keychain, known hosts, session state. |
| `Sources/Rackside/Views` | SwiftUI screens. |
| `Tests/RacksideCoreTests` | Parser tests. Run anywhere. |
| `Tests/RacksideLiveTests` | Tests against a real server. Skipped unless `RACKSIDE_LIVE=1`. |
| `dev/test-server` | A disposable Ubuntu container with sshd, systemd, the Docker CLI, ufw and two sample certificates. |
| `backend` | The account API: Laravel, Sanctum tokens, SQLite by default. |
| `web` | The website: Next.js. It also passes `/api` on to the backend, so one domain serves both. |
| `deploy` | Docker Compose for the website and API. |

## Tests

```sh
swift test                                  # parser tests only
```

To run everything, start the test server and point the tests at two keys (one without a passphrase, one with the passphrase `secret pass`):

```sh
ssh-keygen -t ed25519 -N '' -f /tmp/rackside-key
ssh-keygen -t ed25519 -N 'secret pass' -f /tmp/rackside-key-enc
cat /tmp/rackside-key.pub /tmp/rackside-key-enc.pub > /tmp/rackside-authorized
./dev/test-server/run.sh /tmp/rackside-authorized

RACKSIDE_LIVE=1 RACKSIDE_DATA_DIR=/tmp/rackside-data \
RACKSIDE_TEST_KEY=/tmp/rackside-key RACKSIDE_TEST_ENCRYPTED_KEY=/tmp/rackside-key-enc \
swift test

docker rm -f rackside-test-server
```

More tests run when their variables are set: `RACKSIDE_TEST_KEYS_DIR` (a folder with `id_ecdsa256`, `id_ecdsa384`, `id_ecdsa521` and `id_ecdsa_enc`, authorised for root, for ECDSA keys and jump hosts), `RACKSIDE_TEST_DNF_PORT` (an sshd on a DNF distribution that accepts the test key for root), and `RACKSIDE_ACCOUNT_LIVE=1` with `RACKSIDE_WEB_URL` and `RACKSIDE_ENTITLEMENT_KEY` (a running website and API and its public key, for sign-in).

The API has its own tests: `cd backend && php artisan test`.

The test server is privileged and is given your machine's Docker socket so the Docker screen has something to show. It listens on `127.0.0.1:2222` only and has well-known passwords; remove it when you are done.

## Built with

[Citadel](https://github.com/orlandos-nl/Citadel) for SSH and SFTP, [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for the terminal, and [Laravel](https://laravel.com) and [Next.js](https://nextjs.org) for the account service.

## License

MIT. See [LICENSE](LICENSE).
