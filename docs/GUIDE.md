# Rackside User Guide & Tutorials

Welcome to **Rackside** — a native macOS app for managing Linux servers over SSH without installing any agent on your servers.

---

## 1. Installation

### Option A: DMG Installer (Signed & Notarized)
1. Download **Rackside.dmg** from [GitHub Releases](https://github.com/rollenasistores/rackside/releases/latest).
2. Open the DMG and drag **Rackside.app** into **Applications**.
3. Open Rackside — it is signed with Developer ID and notarized by Apple, so it opens cleanly with no Gatekeeper warnings.

### Option B: Homebrew
```bash
brew install --cask rollenasistores/rackside/rackside
```

---

## 2. Adding Your First Server

1. Click **+** (or press `⌘N`) to add a server.
2. **Import from `~/.ssh/config`:** Pick an existing host alias to auto-fill hostname, user, port, key path, and `ProxyJump` jump host.
3. **Choose authentication:**
   - **SSH Key** (Ed25519, ECDSA, or RSA in OpenSSH or PuTTY `.ppk` format — passphrases are stored securely in macOS Keychain).
   - **SSH Agent** (system `ssh-agent` or 1Password via `IdentityAgent`).
   - **Password** (stored in macOS Keychain).
4. On first connection, verify and accept the server's **SHA-256 host key fingerprint**.

---

## 3. Managing Your Servers

Once connected, use the sidebar to switch between live tools (all powered by standard Linux commands over SSH):

- **Overview:** Real-time CPU, memory, swap, disk, and network charts plus OS, kernel, and uptime.
- **Processes:** Search, sort, and quit/force-quit running processes.
- **Services:** Inspect `systemd` units; start, stop, restart, enable/disable, and read unit journals.
- **Docker:** View container CPU/memory, logs, images, volumes, and networks; create, start, stop, or remove containers.
- **Files (SFTP):** Browse remote directories, drag-and-drop files/folders with permissions preserved, and edit UTF-8 text files in place.
- **Terminal:** Open multiple tabbed SSH shells on the same connection.
- **Logs:** Filter `journalctl` by severity or follow any file under `/var/log`.
- **Ports & Firewall:** Inspect listening ports (`ss`) and manage `ufw` rules (Rackside warns before any change that would lock out SSH).
- **Certificates, Cron, Users & Packages:** Monitor Let's Encrypt/nginx/Apache TLS expiry, edit crontabs with plain-English schedules, manage users/groups, and upgrade APT/DNF packages.

---

## 4. Alerts, Menu Bar & Accounts

- **Menu bar & Alerts:** Closing the main window keeps Rackside running in the menu bar so CPU, memory, disk, and disconnect alerts keep arriving. Configure thresholds in **Settings (`⌘,`)**.
- **Accounts:** Manage up to 2 servers without an account, or sign in with a free account for unlimited servers. Your server list, SSH keys, and passwords never leave your Mac.
- **Updates:** Rackside updates itself via Sparkle (**Rackside → Check for Updates…**).
