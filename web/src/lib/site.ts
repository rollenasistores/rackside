export const site = {
  name: "Rackside",
  /** The public address, without a trailing slash. Used for canonical links, the sitemap and share images. */
  url: (process.env.NEXT_PUBLIC_SITE_URL ?? "https://rackside.rollenasistores.cloud").replace(/\/$/, ""),
  repo: process.env.NEXT_PUBLIC_REPO_URL ?? "https://github.com/rollenasistores/rackside",
  tagline: "manage Linux servers from your Mac",
  description:
    "Rackside is a free, open source Mac app for managing Linux servers over SSH: live stats, processes, systemd services, Docker, files, logs, cron jobs, packages and a terminal. Nothing to install on the server.",
  guestServerLimit: 2,
};

export const faq = [
  {
    question: "What is Rackside?",
    answer:
      "Rackside is a native Mac app that manages Linux servers over SSH. It shows CPU, memory, network and disk usage, and gives you screens for processes, systemd services, Docker, files, logs, ports, cron jobs, users, packages and a terminal.",
  },
  {
    question: "Do I need to install anything on my server?",
    answer:
      "No. There is no agent, daemon or open port. Rackside logs in over SSH and runs ordinary commands such as ps, systemctl, journalctl and docker, then turns their output into screens.",
  },
  {
    question: "Which Linux distributions does it work with?",
    answer:
      "Any Linux server you can reach over SSH. Packages are managed with APT on Debian and Ubuntu and with DNF on AlmaLinux, Rocky Linux and Fedora. Services and the journal need systemd.",
  },
  {
    question: "Is Rackside free?",
    answer:
      "Yes. Every feature is free. You can manage 2 servers without an account, and an unlimited number with a free account, which you can create with an email address, GitHub or Google.",
  },
  {
    question: "Where are my passwords and SSH keys kept?",
    answer:
      "On your Mac. Passwords and key passphrases are stored in the macOS Keychain and your private keys stay where they are. Your servers and credentials are never sent to the Rackside service.",
  },
  {
    question: "Does it support SSH keys, jump hosts and my SSH config?",
    answer:
      "Yes. Rackside signs in with Ed25519, ECDSA and RSA keys or a password, can reach servers behind a bastion through a jump host, and can fill in new servers from ~/.ssh/config.",
  },
  {
    question: "Which version of macOS do I need?",
    answer: "macOS 15 or later, on Apple silicon or Intel.",
  },
  {
    question: "Is it open source?",
    answer: "Yes. Rackside is MIT licensed and the source for the app, the website and the account service is on GitHub.",
  },
];
