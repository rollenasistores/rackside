"use client";

import Image from "next/image";
import { useState } from "react";

const screens = [
  { id: "processes", label: "Processes", title: "See what is running, and stop it", text: "Sort by CPU or memory, search by name or user, and quit or force quit a process without remembering its PID." },
  { id: "services", label: "Services", title: "systemd without the typing", text: "Every unit with its state and whether it starts at boot. Start, stop, restart, enable, disable, and read its journal." },
  { id: "logs", label: "Logs", title: "Follow the journal as it happens", text: "The systemd journal filtered by level, or any file under /var/log, with live follow and search." },
  { id: "ports", label: "Ports", title: "Know what is exposed", text: "Every listening port, the process behind it, and whether other machines can reach it." },
  { id: "cron", label: "Cron", title: "Schedules in plain words", text: "Add, edit, pause and delete jobs. “*/15 * * * *” reads as “Every 15 minutes”, and comments in the crontab are left alone." },
  { id: "packages", label: "Packages", title: "Updates in one place", text: "Installed packages and what can be upgraded, with APT on Debian and Ubuntu or DNF on AlmaLinux, Rocky and Fedora." },
  { id: "users", label: "Users", title: "Accounts and groups", text: "Create, lock and remove users, set passwords and manage group membership." },
] as const;

export function Showcase() {
  const [active, setActive] = useState<(typeof screens)[number]["id"]>("processes");
  const current = screens.find((screen) => screen.id === active)!;

  return (
    <div>
      <div role="tablist" aria-label="Screens" className="flex flex-wrap justify-center gap-1.5">
        {screens.map((screen) => (
          <button
            key={screen.id}
            role="tab"
            type="button"
            id={`tab-${screen.id}`}
            aria-selected={screen.id === active}
            aria-controls="showcase-panel"
            onClick={() => setActive(screen.id)}
            className="rounded-full border border-transparent px-3.5 py-1.5 text-sm text-muted transition-colors hover:text-foreground focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-accent aria-selected:border-line aria-selected:bg-raised aria-selected:text-foreground"
          >
            {screen.label}
          </button>
        ))}
      </div>

      <div id="showcase-panel" role="tabpanel" aria-labelledby={`tab-${current.id}`} className="mt-8">
        <div className="mx-auto max-w-xl text-center">
          <h3 className="text-xl font-semibold tracking-tight">{current.title}</h3>
          <p className="mt-2 text-[15px] text-muted text-pretty">{current.text}</p>
        </div>
        <div className="relative mt-9">
          <div aria-hidden="true" className="glow pointer-events-none absolute inset-x-[10%] -top-10 bottom-0 opacity-60" />
          {/* Every screen stays mounted so switching is instant and nothing shifts. */}
          <div className="relative grid">
            {screens.map((screen) => (
              <Image
                key={screen.id}
                src={`/shots/${screen.id}.png`}
                alt={screen.id === active ? `The ${screen.label} screen of Rackside` : ""}
                aria-hidden={screen.id !== active}
                width={2360}
                height={1520}
                sizes="(min-width: 1152px) 1088px, 100vw"
                className={`col-start-1 row-start-1 h-auto w-full drop-shadow-[0_30px_60px_rgba(0,0,0,0.55)] transition-opacity duration-300 ${
                  screen.id === active ? "opacity-100" : "pointer-events-none opacity-0"
                }`}
              />
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
