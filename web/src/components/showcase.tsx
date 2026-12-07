"use client";

import { ClockIcon, CpuIcon, GearIcon, GlobeIcon, LogIcon, PackageIcon, PeopleIcon, PulseIcon } from "@primer/octicons-react";
import Image from "next/image";
import { useState } from "react";

const screens = [
  { id: "overview", icon: PulseIcon, label: "Overview", command: "cat /proc/stat /proc/meminfo", title: "The whole machine at a glance", text: "CPU, memory, network and disks, updated every few seconds and charted as they change." },
  { id: "processes", icon: CpuIcon, label: "Processes", command: "ps -eo pid,user,pcpu,pmem,args", title: "See what is running, and stop it", text: "Sort by CPU or memory, search by name or user, and quit or force quit a process without looking up its PID." },
  { id: "services", icon: GearIcon, label: "Services", command: "systemctl list-units --type=service", title: "systemd without the typing", text: "Every unit with its state and whether it starts at boot. Start, stop, restart, enable, disable, and read its journal." },
  { id: "logs", icon: LogIcon, label: "Logs", command: "journalctl -f -o json", title: "Follow the journal as it happens", text: "The systemd journal filtered by level, or any file under /var/log, with live follow and search." },
  { id: "ports", icon: GlobeIcon, label: "Ports", command: "ss -tulnpH", title: "Know what is exposed", text: "Every listening port, the process behind it, and whether other machines can reach it." },
  { id: "cron", icon: ClockIcon, label: "Cron jobs", command: "crontab -l", title: "Schedules in plain words", text: "Add, edit, pause and delete jobs. “*/15 * * * *” reads as “Every 15 minutes”, and comments in the crontab are left alone." },
  { id: "packages", icon: PackageIcon, label: "Packages", command: "apt list --upgradable", title: "Updates in one place", text: "Installed packages and what can be upgraded, with APT on Debian and Ubuntu or DNF on AlmaLinux, Rocky and Fedora." },
  { id: "users", icon: PeopleIcon, label: "Users", command: "getent passwd", title: "Accounts and groups", text: "Create, lock and remove users, set passwords and manage group membership." },
] as const;

type ScreenID = (typeof screens)[number]["id"];

/** Pick a command on the left; see the screen it becomes on the right. */
export function Showcase() {
  const [active, setActive] = useState<ScreenID>("processes");
  const current = screens.find((screen) => screen.id === active)!;

  return (
    <div className="grid lg:grid-cols-[340px_minmax(0,1fr)]">
      <div
        role="tablist"
        aria-label="Screens"
        aria-orientation="vertical"
        className="flex gap-1 overflow-x-auto border-b border-line p-3 lg:flex-col lg:gap-0 lg:overflow-visible lg:border-r lg:border-b-0 lg:p-0"
      >
        {screens.map((screen) => {
          const selected = screen.id === active;
          return (
            <button
              key={screen.id}
              role="tab"
              type="button"
              id={`tab-${screen.id}`}
              aria-selected={selected}
              aria-controls="showcase-panel"
              onClick={() => setActive(screen.id)}
              className="group relative shrink-0 rounded-md px-3.5 py-2 text-left transition-colors hover:bg-surface focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-accent aria-selected:bg-surface lg:rounded-none lg:border-b lg:border-line lg:px-7 lg:py-4 lg:last:border-b-0"
            >
              <span aria-hidden="true" className={`absolute inset-y-0 left-0 hidden w-0.5 bg-accent transition-opacity lg:block ${selected ? "opacity-100" : "opacity-0"}`} />
              <span className={`flex items-center gap-2.5 text-[15px] font-medium whitespace-nowrap transition-colors ${selected ? "text-foreground" : "text-muted group-hover:text-foreground"}`}>
                <screen.icon size={16} className={selected ? "text-accent" : "text-faint"} />
                {screen.label}
              </span>
              <span className={`mt-1 hidden truncate font-mono text-[12px] transition-colors lg:block lg:pl-[26px] ${selected ? "text-accent" : "text-faint"}`}>
                $ {screen.command}
              </span>
            </button>
          );
        })}
      </div>

      <div id="showcase-panel" role="tabpanel" aria-labelledby={`tab-${current.id}`} className="min-w-0 p-5 sm:p-8 lg:p-10">
        <div className="flex min-h-[5.5rem] flex-col justify-end">
          <p className="font-mono text-[12px] text-accent lg:hidden">$ {current.command}</p>
          <h3 className="mt-1 text-xl font-semibold tracking-tight sm:text-2xl">{current.title}</h3>
          <p className="mt-2 max-w-2xl text-[15px] text-muted text-pretty">{current.text}</p>
        </div>
        {/* Every screen stays mounted so switching is instant and nothing shifts. */}
        <div className="relative mt-7 grid">
          {screens.map((screen) => (
            <Image
              key={screen.id}
              src={`/shots/${screen.id}.png`}
              alt={screen.id === active ? `The ${screen.label} screen of Rackside` : ""}
              aria-hidden={screen.id !== active}
              width={2360}
              height={1520}
              sizes="(min-width: 1200px) 780px, 100vw"
              className={`col-start-1 row-start-1 h-auto w-full drop-shadow-[0_24px_50px_rgba(0,0,0,0.6)] transition-opacity duration-300 ${
                screen.id === active ? "opacity-100" : "pointer-events-none opacity-0"
              }`}
            />
          ))}
        </div>
      </div>
    </div>
  );
}
