import {
  ArrowSwitchIcon,
  BellIcon,
  CheckIcon,
  ClockIcon,
  CodeIcon,
  ContainerIcon,
  CpuIcon,
  DashIcon,
  DeviceDesktopIcon,
  DownloadIcon,
  EyeClosedIcon,
  EyeIcon,
  FileDirectoryIcon,
  GearIcon,
  GlobeIcon,
  HomeIcon,
  type Icon,
  IssueOpenedIcon,
  KeyIcon,
  LawIcon,
  LockIcon,
  LogIcon,
  MarkGithubIcon,
  PackageIcon,
  PeopleIcon,
  PulseIcon,
  RepoForkedIcon,
  RocketIcon,
  SearchIcon,
  ServerIcon,
  ShieldCheckIcon,
  ShieldLockIcon,
  StackIcon,
  StarIcon,
  TerminalIcon,
  XIcon,
} from "@primer/octicons-react";
import { cacheLife } from "next/cache";
import Image from "next/image";
import Link from "next/link";
import { Suspense } from "react";
import { Footer, Header, NavLink } from "@/components/shell";
import { Showcase } from "@/components/showcase";
import type { Metadata } from "next";
import { faq, site } from "@/lib/site";

export const metadata: Metadata = {
  title: { absolute: `${site.name}: a Mac app for managing Linux servers over SSH` },
  description: site.description,
  alternates: { canonical: "/" },
};

const structuredData = {
  "@context": "https://schema.org",
  "@graph": [
    {
      "@type": "WebSite",
      "@id": `${site.url}/#website`,
      url: site.url,
      name: site.name,
      description: site.description,
      inLanguage: "en",
    },
    {
      "@type": "SoftwareApplication",
      "@id": `${site.url}/#app`,
      name: site.name,
      description: site.description,
      url: site.url,
      applicationCategory: "DeveloperApplication",
      applicationSubCategory: "Server management",
      operatingSystem: "macOS 15 or later",
      downloadUrl: `${site.repo}/releases/latest/download/Rackside.dmg`,
      license: "https://opensource.org/licenses/MIT",
      isAccessibleForFree: true,
      codeRepository: site.repo,
      screenshot: ["overview", "processes", "services", "logs"].map((name) => `${site.url}/shots/${name}.png`),
      image: `${site.url}/opengraph-image`,
      offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
      featureList: [
        "Live CPU, memory, network and disk stats",
        "Process manager",
        "systemd services",
        "Docker containers, images, volumes and networks",
        "SFTP file browser and editor",
        "Terminal",
        "Journal and log viewer",
        "Listening ports",
        "Cron jobs",
        "Users and groups",
        "APT and DNF packages",
        "Jump hosts",
      ],
    },
    {
      "@type": "FAQPage",
      "@id": `${site.url}/#faq`,
      mainEntity: faq.map((item) => ({
        "@type": "Question",
        name: item.question,
        acceptedAnswer: { "@type": "Answer", text: item.answer },
      })),
    },
  ],
};

/** The installer in the newest release; the file keeps the same name in every release. */
const download = `${site.repo}/releases/latest/download/Rackside.dmg`;

const ticker = [
  "head -n 1 /proc/stat",
  "cat /proc/loadavg",
  "df -kP",
  "ps -eo pid,user,pcpu,pmem,rss,args",
  "systemctl list-units --type=service --all",
  "docker ps -a --format '{{json .}}'",
  "journalctl -n 500 -o json",
  "ss -tulnpH",
  "crontab -l",
  "apt list --upgradable",
  "getent passwd",
];

const facts = [
  { value: "0", label: "agents to install on the server" },
  { value: "1", label: "SSH connection per server" },
  { value: "13", label: "screens, from stats to a terminal" },
  { value: "MIT", label: "licensed, source on GitHub" },
];

const features: { icon: Icon; title: string; text: string; points: string[] }[] = [
  { icon: PulseIcon, title: "Overview", text: "The state of the machine, charted as it changes.", points: ["CPU, memory and swap", "Network in and out", "Disks, load, uptime, kernel"] },
  { icon: CpuIcon, title: "Processes", text: "What is running and what it costs.", points: ["Sort by CPU or memory", "Search by name, user or PID", "Quit or force quit"] },
  { icon: GearIcon, title: "Services", text: "systemd units without the typing.", points: ["Start, stop, restart", "Enable or disable at boot", "Read a unit's journal"] },
  { icon: ContainerIcon, title: "Docker", text: "Containers and everything around them.", points: ["Live CPU and memory per container", "Images, volumes and networks", "Create, start, stop, read logs"] },
  { icon: FileDirectoryIcon, title: "Files", text: "The server's disk, in a Mac file browser.", points: ["Browse over SFTP", "Drag files and folders in and out", "Edit text files in place"] },
  { icon: TerminalIcon, title: "Terminal", text: "A shell when a screen is not enough.", points: ["Tabs on the open connection", "No second login", "Full colour and cursor keys"] },
  { icon: LogIcon, title: "Logs", text: "The journal, live.", points: ["Filter by level", "Any file under /var/log", "Follow and search"] },
  { icon: GlobeIcon, title: "Ports", text: "What the server exposes.", points: ["Every listening port", "The process behind each", "Local only or reachable"] },
  { icon: ClockIcon, title: "Cron jobs", text: "Schedules in plain words.", points: ["Add, edit, pause, delete", "“Every 15 minutes”, not */15", "System jobs shown too"] },
  { icon: PeopleIcon, title: "Users", text: "Accounts and groups.", points: ["Create, lock and remove", "Set passwords", "Manage group membership"] },
  { icon: PackageIcon, title: "Packages", text: "Updates in one place.", points: ["APT on Debian and Ubuntu", "DNF on Rocky, Alma and Fedora", "Install, remove, upgrade all"] },
  { icon: ShieldCheckIcon, title: "Firewall", text: "ufw without the syntax.", points: ["Rules in the order they apply", "Add, delete, turn on or off", "Warns before SSH is shut out"] },
  { icon: LockIcon, title: "Certificates", text: "Know before one expires.", points: ["Let's Encrypt, nginx and Apache", "Days left for each", "Renew with certbot"] },
  { icon: BellIcon, title: "Alerts", text: "Hear about it first.", points: ["CPU, memory and disk limits", "A lost connection", "Mac notifications, and when it recovers"] },
  { icon: DeviceDesktopIcon, title: "Menu bar", text: "Every server at a glance.", points: ["State, CPU, memory and load", "Keeps watching with the window closed", "One click to the server"] },
  { icon: ArrowSwitchIcon, title: "Jump hosts", text: "Servers behind a bastion.", points: ["Connect through another server", "Each hop checks its host key", "One click, not a ProxyJump line"] },
  { icon: KeyIcon, title: "Your SSH setup", text: "Works with what you have.", points: ["Ed25519, ECDSA and RSA keys", "SSH agents, 1Password included", "Import from ~/.ssh/config"] },
  { icon: SearchIcon, title: "Groups and search", text: "A fleet you can find things in.", points: ["Group by environment", "Tag servers", "Search name, host, group or tag"] },
  { icon: ShieldLockIcon, title: "sudo, handled", text: "Root actions without a root login.", points: ["Uses your sudo password", "Kept in the Keychain", "Only when an action needs it"] },
];

const steps: { icon: Icon; title: string; text: string }[] = [
  { icon: ServerIcon, title: "Add a server", text: "Host, user, and a key or password. Or pick a host from your SSH config." },
  { icon: ShieldCheckIcon, title: "Check the fingerprint", text: "The first connection shows the server's host key. After that, a changed key stops the connection." },
  { icon: RocketIcon, title: "Manage it", text: "Actions that need root go through sudo, with the password you already use." },
];

const comparison = {
  columns: ["Rackside", "Terminal tabs", "Monitoring agents", "Web control panels"],
  rows: [
    { label: "Nothing installed on the server", values: [true, true, false, false] },
    { label: "No extra port open to the internet", values: [true, true, "varies", false] },
    { label: "The whole machine on one screen", values: [true, false, true, true] },
    { label: "Works on a server you just created", values: [true, true, false, false] },
    { label: "Manage, not only watch", values: [true, true, false, true] },
    { label: "Credentials stay on your computer", values: [true, true, "varies", false] },
    { label: "Free and open source", values: [true, true, "varies", "varies"] },
  ] as { label: string; values: (boolean | string)[] }[],
};

const audiences: { icon: Icon; title: string; text: string }[] = [
  { icon: CodeIcon, title: "A VPS for your side project", text: "You deploy to one or two servers and only log in when something is wrong. See what is wrong in seconds, without relearning the commands." },
  { icon: StackIcon, title: "A small fleet", text: "Production, staging and a few workers. Group them, tag them, and move between them in one window instead of a wall of tabs." },
  { icon: HomeIcon, title: "A homelab", text: "A NAS, a Pi and a mini PC in a closet. Check containers, disks and updates from the Mac on your desk." },
];

const privacy = {
  sees: ["Your name and email address", "A password hash, or your GitHub account ID", "The names of the Macs you signed in on"],
  never: ["Your servers, hosts or IP addresses", "Passwords, passphrases or SSH keys", "Commands, files or anything on a server", "Anything at all, if you do not sign in"],
};

const stack = ["Swift", "SwiftUI", "Swift Charts", "Citadel (SSH)", "SwiftTerm", "Laravel", "Next.js"];

const distros = ["Ubuntu", "Debian", "Rocky Linux", "AlmaLinux", "Fedora", "Raspberry Pi OS", "Any Linux with SSH"];

/** What to do when macOS will not open the download. */
const allow = [
  "In the warning, choose Done. Do not move the file to the Trash.",
  "Open System Settings › Privacy & Security and scroll down to Security.",
  "Next to “Rackside was blocked”, choose Open Anyway and enter your password.",
];
const allowCommand = "xattr -d com.apple.quarantine ~/Downloads/Rackside.dmg";
const brewCommand = "brew install --cask rollenasistores/rackside/rackside";

const install: { title: string; text: string }[] = [
  { title: "Download", text: "Get Rackside.dmg and open it." },
  { title: "Drag it to Applications", text: "Then open it from there. macOS asks you to allow it the first time; the note below shows how." },
  { title: "Add your first server", text: "Press the plus button, enter the host and user, and connect." },
];

/** One shelf of the page: a ruled section with its unit label. */
function Unit({
  id,
  number,
  label,
  children,
}: {
  id?: string;
  number: string;
  label: string;
  children: React.ReactNode;
}) {
  return (
    <section id={id} className="rails border-t border-line">
      <span aria-hidden="true" className="cross -top-[6px] -left-[6px]" />
      <span aria-hidden="true" className="cross -top-[6px] -right-[6px]" />
      <p className="flex items-center gap-3 border-b border-line px-5 py-3 font-mono text-[11px] tracking-[0.16em] text-faint uppercase sm:px-8">
        <span className="led" />
        <span className="text-muted">U{number}</span>
        <span>{label}</span>
      </p>
      {children}
    </section>
  );
}

/** The heading block most sections open with. */
function Lead({ title, muted, text }: { title: string; muted?: string; text?: string }) {
  return (
    <div className="border-b border-line px-5 py-14 sm:px-8 sm:py-16">
      <h2 className="display max-w-4xl text-4xl font-bold text-balance sm:text-5xl lg:text-6xl">
        {title} {muted ? <span className="text-muted">{muted}</span> : null}
      </h2>
      {text ? <p className="mt-5 max-w-xl text-[17px] text-muted text-pretty">{text}</p> : null}
    </div>
  );
}

function Tick({ children }: { children: React.ReactNode }) {
  return (
    <li className="flex gap-2.5">
      <CheckIcon size={16} className="mt-1 shrink-0 text-accent" />
      <span>{children}</span>
    </li>
  );
}

/** The repository's numbers, read from GitHub at most once an hour. Null if GitHub does not answer. */
async function repoStats(): Promise<{ stars: number; forks: number; downloads: number } | null> {
  "use cache";
  cacheLife("hours");
  const match = site.repo.match(/github\.com\/([^/]+\/[^/]+)/);
  if (!match) return null;
  const headers = { Accept: "application/vnd.github+json" };
  try {
    const [repoResponse, releasesResponse] = await Promise.all([
      fetch(`https://api.github.com/repos/${match[1]}`, { headers }),
      fetch(`https://api.github.com/repos/${match[1]}/releases?per_page=100`, { headers }),
    ]);
    if (!repoResponse.ok || !releasesResponse.ok) return null;
    const repo = await repoResponse.json();
    const releases: { assets?: { download_count?: number }[] }[] = await releasesResponse.json();
    // Every file of every release: the installer and the zip both count as a download.
    const downloads = releases
      .flatMap((release) => release.assets ?? [])
      .reduce((total, asset) => total + (asset.download_count ?? 0), 0);
    return { stars: repo.stargazers_count ?? 0, forks: repo.forks_count ?? 0, downloads };
  } catch {
    return null;
  }
}

const count = new Intl.NumberFormat("en", { notation: "compact", maximumFractionDigits: 1 });

/** "1.2K downloads", next to the download button. */
async function DownloadCount() {
  const stats = await repoStats();
  if (!stats) return null;
  return (
    <span className="inline-flex items-center gap-1.5 text-muted">
      <DownloadIcon size={14} className="text-accent" />
      <span className="font-medium text-foreground tabular-nums">{count.format(stats.downloads)}</span>
      {stats.downloads === 1 ? "download" : "downloads"}
      <span aria-hidden="true" className="text-faint">
        ·
      </span>
    </span>
  );
}

async function RepoStats() {
  const stats = await repoStats();
  if (!stats) return null;
  const items: [Icon, number, string][] = [
    [DownloadIcon, stats.downloads, "downloads"],
    [StarIcon, stats.stars, "stars"],
    [RepoForkedIcon, stats.forks, "forks"],
  ];
  return (
    <dl className="mt-6 flex flex-wrap gap-x-6 gap-y-2 text-sm text-muted">
      {items.map(([ItemIcon, value, label]) => (
        <div key={label} className="flex items-center gap-1.5">
          <ItemIcon size={16} className="text-faint" />
          <dd className="font-medium text-foreground tabular-nums">{count.format(value)}</dd>
          <dt>{label}</dt>
        </div>
      ))}
    </dl>
  );
}

function Cell({ value }: { value: boolean | string }) {
  if (value === true) {
    return (
      <>
        <CheckIcon size={18} className="mx-auto text-accent" />
        <span className="sr-only">Yes</span>
      </>
    );
  }
  if (value === false) {
    return (
      <>
        <XIcon size={18} className="mx-auto text-faint" />
        <span className="sr-only">No</span>
      </>
    );
  }
  return (
    <span className="inline-flex items-center gap-1.5 text-[13px] text-muted">
      <DashIcon size={14} className="text-amber" />
      {value}
    </span>
  );
}

export default function Home() {
  return (
    <>
      <Header>
        <span className="hidden md:contents">
          <NavLink href="/#screens">Screens</NavLink>
          <NavLink href="/#features">Features</NavLink>
          <NavLink href="/#security">How it works</NavLink>
          <NavLink href="/#faq">FAQ</NavLink>
        </span>
        <a
          href={site.repo}
          aria-label="Rackside on GitHub"
          className="rounded-md p-2 text-muted transition-colors hover:text-foreground"
        >
          <MarkGithubIcon size={18} />
        </a>
        <span className="hidden sm:contents">
          <NavLink href="/login">Sign in</NavLink>
        </span>
        <Link href="/register" className="button-primary ml-1 h-9 px-3.5">
          Create account
        </Link>
      </Header>

      <script
        type="application/ld+json"
        // Escaped so that text in the data can never close the script element.
        dangerouslySetInnerHTML={{ __html: JSON.stringify(structuredData).replace(/</g, "\\u003c") }}
      />

      <main>
        {/* Hero */}
        <section className="rails overflow-hidden">
          <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 top-0 h-[520px] bg-[radial-gradient(ellipse_60%_100%_at_20%_0%,color-mix(in_oklab,var(--accent)_13%,transparent),transparent_70%)]" />

          <div className="relative px-5 pt-14 sm:px-8 sm:pt-20">
            <a
              href={site.repo}
              className="inline-flex animate-rise items-center gap-2.5 font-mono text-[12px] tracking-[0.08em] text-muted uppercase transition-colors hover:text-foreground"
            >
              <span className="led animate-pulse-led" />
              Open source · native for macOS 15+
            </a>

            <div className="mt-7 grid items-end gap-x-12 gap-y-8 lg:grid-cols-[minmax(0,1fr)_380px]">
              <h1 className="display animate-rise text-[clamp(2.7rem,7.4vw,6.1rem)] font-bold [animation-delay:60ms] lg:whitespace-nowrap">
                <span className="text-muted">SSH in once.</span>
                <br />
                See everything.
              </h1>
              <div className="animate-rise pb-2 [animation-delay:140ms]">
                <p className="text-[17px] text-muted text-pretty">
                  {site.name} is a Mac app that turns one SSH connection into the whole picture of a Linux server:
                  load, processes, services, containers, files and logs. Nothing to install on the server.
                </p>
                <div className="mt-6 flex flex-wrap gap-3">
                  <a href={download} className="button-primary h-12 px-6 text-[15px]">
                    <DownloadIcon size={16} />
                    Download for Mac
                  </a>
                  <a href={site.repo} className="button-secondary h-12 px-6 text-[15px]">
                    <MarkGithubIcon size={16} />
                    View the source
                  </a>
                </div>
                <p className="mt-4 flex flex-wrap items-center gap-x-1.5 gap-y-1 text-[13px] text-faint">
                  <Suspense fallback={null}>
                    <DownloadCount />
                  </Suspense>
                  Free. {site.guestServerLimit} servers without an account, unlimited with one.
                </p>
              </div>
            </div>
          </div>

          <div className="relative mt-14 animate-rise px-3 [animation-delay:240ms] sm:mt-16 sm:px-8">
            <Image
              src="/shots/overview.png"
              alt="The Rackside Mac app showing a Linux server's CPU, memory, network and disk usage over SSH"
              width={2360}
              height={1520}
              priority
              sizes="(min-width: 1200px) 1136px, 100vw"
              className="relative -mb-[9%] h-auto w-full drop-shadow-[0_-10px_60px_rgba(86,214,150,0.10)]"
            />
          </div>
        </section>

        {/* Commands ticker */}
        <div className="relative z-10 border-y border-line bg-background">
          <div className="rails overflow-hidden py-3.5" aria-hidden="true">
            <div className="flex w-max animate-ticker gap-10 font-mono text-[12.5px] whitespace-nowrap text-faint">
              {[...ticker, ...ticker].map((command, index) => (
                <span key={index}>
                  <span className="text-accent">$</span> {command}
                </span>
              ))}
            </div>
            <div className="pointer-events-none absolute inset-y-0 left-0 w-24 bg-gradient-to-r from-background to-transparent" />
            <div className="pointer-events-none absolute inset-y-0 right-0 w-24 bg-gradient-to-l from-background to-transparent" />
          </div>
        </div>

        {/* Facts */}
        <section className="rails">
          <dl className="grid grid-cols-2 lg:grid-cols-4">
            {facts.map((fact, index) => (
              <div
                key={fact.label}
                className={`flex flex-col-reverse gap-2 border-line px-5 py-9 sm:px-8 ${index % 2 ? "border-l" : ""} ${index > 1 ? "border-t lg:border-t-0" : ""} ${index === 2 ? "lg:border-l" : ""}`}
              >
                <dt className="text-sm text-muted text-pretty">{fact.label}</dt>
                <dd className="display text-5xl font-bold sm:text-6xl">{fact.value}</dd>
              </div>
            ))}
          </dl>
        </section>

        {/* The film */}
        <Unit id="film" number="00" label="Fifty seconds">
          <Lead
            title="2:07 AM."
            muted="Your server is on fire."
            text="A runaway process found and quit, the service started again, and the logs back to normal."
          />
          <div className="px-5 py-8 sm:px-8 sm:py-10">
            <video
              controls
              playsInline
              preload="none"
              poster="/launch-poster.jpg"
              className="aspect-video w-full rounded-xl border border-line bg-surface"
            >
              <source src="/launch.mp4" type="video/mp4" />
            </video>
            <p className="mt-4 text-sm text-faint text-pretty">
              The window in the film is an animation of the app&apos;s own screens, drawn so it could be timed to
              the music. The screenshots further down are the app itself.
            </p>
          </div>
        </Unit>

        {/* Screens */}
        <Unit id="screens" number="01" label="Every screen">
          <Lead
            title="The commands you know,"
            muted="turned into an interface."
            text={`Pick a command. This is what ${site.name} runs for you, and the screen it becomes.`}
          />
          <Showcase />
        </Unit>

        {/* Features */}
        <Unit id="features" number="02" label="Everything it does">
          <Lead
            title="Fifteen jobs,"
            muted="one window."
            text="Everything you would otherwise do in a terminal, a file transfer app and a monitoring dashboard."
          />
          <ul className="grid sm:grid-cols-2 lg:grid-cols-3">
            {features.map((item) => (
              <li
                key={item.title}
                className="group -mt-px -ml-px border-t border-l border-line px-5 py-8 transition-colors hover:bg-surface sm:px-8"
              >
                <span className="inline-flex size-10 items-center justify-center rounded-lg border border-line bg-raised text-muted transition-colors group-hover:border-accent/40 group-hover:text-accent">
                  <item.icon size={18} />
                </span>
                <h3 className="mt-5 text-lg font-semibold tracking-tight">{item.title}</h3>
                <p className="mt-1 text-[15px] text-muted">{item.text}</p>
                <ul className="mt-4 space-y-1.5 text-sm text-muted">
                  {item.points.map((point) => (
                    <li key={point} className="flex gap-2">
                      <span aria-hidden="true" className="mt-[9px] size-1 shrink-0 rounded-full bg-faint" />
                      {point}
                    </li>
                  ))}
                </ul>
              </li>
            ))}
          </ul>
        </Unit>

        {/* How it works */}
        <Unit id="security" number="03" label="How it works">
          <div className="grid lg:grid-cols-2">
            <div className="px-5 py-14 sm:px-8 sm:py-20">
              <h2 className="display text-4xl font-bold text-balance sm:text-6xl">
                It is just SSH. <span className="text-muted">That is the point.</span>
              </h2>
              <p className="mt-6 max-w-lg text-[17px] text-muted text-pretty">
                No agent, no daemon, no open port. {site.name} logs in the way you do and runs ordinary commands.
                Passwords and passphrases stay in the macOS Keychain. Disconnect and nothing is left behind.
              </p>
              <ol className="mt-10 space-y-6">
                {steps.map((step, index) => (
                  <li key={step.title} className="flex gap-4">
                    <span className="flex size-9 shrink-0 items-center justify-center rounded-lg border border-line bg-raised text-accent">
                      <step.icon size={16} />
                    </span>
                    <div>
                      <h3 className="font-medium">
                        <span className="mr-2 font-mono text-[12px] text-faint">{String(index + 1).padStart(2, "0")}</span>
                        {step.title}
                      </h3>
                      <p className="mt-1 max-w-md text-[15px] text-muted text-pretty">{step.text}</p>
                    </div>
                  </li>
                ))}
              </ol>
            </div>

            {/* What the first connection looks like */}
            <div className="relative flex items-center justify-center overflow-hidden border-t border-line bg-surface/50 px-5 py-14 sm:px-8 lg:border-t-0 lg:border-l">
              <div aria-hidden="true" className="grid-backdrop pointer-events-none absolute inset-0 [mask-image:radial-gradient(ellipse_70%_70%_at_50%_50%,black_20%,transparent_75%)]" />
              <div className="relative w-full max-w-[420px] rounded-2xl border border-line bg-raised p-7 text-center shadow-2xl shadow-black/60">
                <span className="mx-auto flex size-14 items-center justify-center rounded-2xl bg-accent/12 text-accent">
                  <ShieldLockIcon size={24} />
                </span>
                <p className="mt-5 text-lg font-semibold tracking-tight">Trust this server?</p>
                <p className="mt-2 text-sm text-muted text-pretty">
                  This is the first time you are connecting to web-01. Compare the fingerprint with the one your
                  provider shows.
                </p>
                <p className="mt-5 rounded-lg border border-line bg-background px-3 py-3 font-mono text-[12px] leading-5 break-all text-foreground">
                  <span className="text-faint">ED25519</span>
                  <br />
                  SHA256:nThbg6kXUpJWGl7E1IGOCspRomTxdCARLviKw6E5SY8
                </p>
                <div className="mt-6 flex justify-center gap-2.5 text-sm font-medium">
                  <span className="rounded-lg border border-line bg-surface px-4 py-2">Cancel</span>
                  <span className="rounded-lg bg-accent px-4 py-2 text-accent-ink">Trust and Connect</span>
                </div>
                <p className="mt-5 flex items-center justify-center gap-2 font-mono text-[11px] text-faint">
                  <span className="inline-block size-1.5 rounded-full bg-amber" />
                  a changed key stops the connection
                </p>
              </div>
            </div>
          </div>
        </Unit>

        {/* Compare */}
        <Unit id="compare" number="04" label="Compare">
          <Lead
            title="The view of a dashboard,"
            muted="the footprint of a terminal."
            text="Other ways to look after a server ask you to install something on it, or to keep it all in your head."
          />
          <div className="overflow-x-auto">
            <table className="w-full min-w-[720px] border-collapse text-left text-[15px]">
              <thead>
                <tr>
                  <th scope="col" className="px-5 py-4 sm:px-8">
                    <span className="sr-only">Property</span>
                  </th>
                  {comparison.columns.map((column, index) => (
                    <th
                      key={column}
                      scope="col"
                      className={`border-l border-line px-4 py-4 text-center text-sm font-medium ${index === 0 ? "bg-surface text-accent" : "text-muted"}`}
                    >
                      {column}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {comparison.rows.map((row) => (
                  <tr key={row.label} className="border-t border-line">
                    <th scope="row" className="px-5 py-4 font-normal text-muted sm:px-8">
                      {row.label}
                    </th>
                    {row.values.map((value, index) => (
                      <td key={index} className={`border-l border-line px-4 py-4 text-center ${index === 0 ? "bg-surface" : ""}`}>
                        <Cell value={value} />
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </Unit>

        {/* Who it is for */}
        <Unit number="05" label="Who it is for">
          <div className="grid md:grid-cols-3">
            {audiences.map((item, index) => (
              <div key={item.title} className={`border-line px-5 py-12 sm:px-8 ${index > 0 ? "border-t md:border-t-0 md:border-l" : ""}`}>
                <item.icon size={24} className="text-accent" />
                <h3 className="display mt-6 text-2xl font-bold sm:text-3xl">{item.title}</h3>
                <p className="mt-3 text-[15px] text-muted text-pretty">{item.text}</p>
              </div>
            ))}
          </div>
        </Unit>

        {/* Privacy */}
        <Unit id="privacy" number="06" label="Privacy">
          <Lead
            title="The account knows who you are."
            muted="Not what you run."
            text="An account only lifts the server limit. Your servers never leave your Mac."
          />
          <div className="grid sm:grid-cols-2">
            <div className="px-5 py-10 sm:px-8 sm:py-12">
              <h3 className="flex items-center gap-2.5 font-mono text-[11px] tracking-[0.16em] text-faint uppercase">
                <EyeIcon size={16} />
                What the account service stores
              </h3>
              <ul className="mt-6 space-y-3 text-[15px] text-muted">
                {privacy.sees.map((item) => (
                  <li key={item} className="flex gap-2.5">
                    <DashIcon size={16} className="mt-1 shrink-0 text-faint" />
                    {item}
                  </li>
                ))}
              </ul>
            </div>
            <div className="border-t border-line bg-surface px-5 py-10 sm:border-t-0 sm:border-l sm:px-8 sm:py-12">
              <h3 className="flex items-center gap-2.5 font-mono text-[11px] tracking-[0.16em] text-accent uppercase">
                <EyeClosedIcon size={16} />
                What it never receives
              </h3>
              <ul className="mt-6 space-y-3 text-[15px]">
                {privacy.never.map((item) => (
                  <li key={item} className="flex gap-2.5">
                    <LockIcon size={16} className="mt-1 shrink-0 text-accent" />
                    {item}
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </Unit>

        {/* Open source */}
        <Unit id="open-source" number="07" label="Open source">
          <div className="grid lg:grid-cols-2">
            <div className="px-5 py-14 sm:px-8 sm:py-16">
              <h2 className="display text-4xl font-bold text-balance sm:text-5xl">
                Read it. Build it. <span className="text-muted">Change it.</span>
              </h2>
              <p className="mt-5 max-w-lg text-[17px] text-muted text-pretty">
                The app, this website and the account service are in one repository under the MIT license. You do
                not have to trust a description of what it does.
              </p>
              <Suspense fallback={null}>
                <RepoStats />
              </Suspense>
              <div className="mt-7 flex flex-wrap gap-3">
                <a href={site.repo} className="button-secondary">
                  <MarkGithubIcon size={16} />
                  Star on GitHub
                </a>
                <a href={`${site.repo}/blob/main/LICENSE`} className="button-secondary">
                  <LawIcon size={16} />
                  MIT license
                </a>
              </div>
              <ul className="mt-9 flex flex-wrap gap-2">
                {stack.map((item) => (
                  <li key={item} className="rounded-full border border-line px-3 py-1 font-mono text-[12px] text-muted">
                    {item}
                  </li>
                ))}
              </ul>
            </div>
            <div className="border-t border-line bg-surface/50 px-5 py-14 sm:px-8 lg:border-t-0 lg:border-l">
              <div className="overflow-hidden rounded-xl border border-line bg-background">
                <p className="flex items-center gap-2 border-b border-line px-4 py-2.5 font-mono text-[12px] text-faint">
                  <TerminalIcon size={14} />
                  build it yourself
                </p>
                <pre className="overflow-x-auto p-5 font-mono text-[13px] leading-7">
                  <code>
                    {[
                      ["# needs Xcode on macOS 15 or later", ""],
                      ["$", `git clone ${site.repo}`],
                      ["$", "cd rackside"],
                      ["$", "./scripts/build-app.sh"],
                      ["$", "open build/Rackside.app"],
                    ].map(([prompt, command]) => (
                      <span key={prompt + command} className="block">
                        <span className={command ? "text-accent" : "text-faint"}>{prompt}</span>
                        {command ? <span className="text-foreground"> {command}</span> : null}
                      </span>
                    ))}
                  </code>
                </pre>
              </div>
            </div>
          </div>
        </Unit>

        {/* Get started */}
        <Unit id="install" number="08" label="Get started">
          <div className="grid lg:grid-cols-[340px_minmax(0,1fr)]">
            <div className="border-b border-line px-5 py-12 sm:px-8 lg:border-r lg:border-b-0 lg:py-14">
              <h2 className="display text-4xl font-bold text-balance sm:text-5xl">Running in a minute.</h2>
              <p className="mt-6 flex items-center gap-2.5 text-sm text-muted">
                <DeviceDesktopIcon size={16} className="text-faint" />
                macOS 15 or later
              </p>
              <p className="mt-2 flex items-start gap-2.5 text-sm text-muted">
                <ServerIcon size={16} className="mt-0.5 shrink-0 text-faint" />
                A Linux server you can reach over SSH
              </p>
              <a href={download} className="button-primary mt-8">
                <DownloadIcon size={16} />
                Download for Mac
              </a>
            </div>
            <div>
              <ol className="grid md:grid-cols-3">
                {install.map((step, index) => (
                  <li key={step.title} className={`border-line px-5 py-10 sm:px-8 ${index > 0 ? "border-t md:border-t-0 md:border-l" : ""}`}>
                    <p className="display text-5xl font-bold text-faint">{index + 1}</p>
                    <h3 className="mt-5 text-lg font-semibold tracking-tight">{step.title}</h3>
                    <p className="mt-2 text-[15px] text-muted text-pretty">{step.text}</p>
                  </li>
                ))}
              </ol>
              <div id="homebrew" className="scroll-mt-20 border-t border-line px-5 py-9 sm:px-8">
                <h3 className="text-lg font-semibold tracking-tight">Or install it with Homebrew</h3>
                <pre className="mt-4 max-w-2xl overflow-x-auto rounded-lg border border-line bg-surface px-4 py-3 font-mono text-[13px] text-foreground">
                  <code>{brewCommand}</code>
                </pre>
                <p className="mt-4 max-w-2xl text-[15px] text-muted text-pretty">
                  Homebrew asks you to trust the tap the first time. Installed this way, {site.name} opens without
                  the warning described below.
                </p>
              </div>
              <div id="open-anyway" className="scroll-mt-20 border-t border-line px-5 py-9 sm:px-8">
                <h3 className="text-lg font-semibold tracking-tight">If macOS says it “could not verify” Rackside</h3>
                <p className="mt-2 max-w-2xl text-[15px] text-muted text-pretty">
                  This is expected. {site.name} is not notarized by Apple yet, so macOS stops the download, and then
                  the app, the first time you open each one. To allow it:
                </p>
                <ol className="mt-5 max-w-2xl space-y-2.5 text-[15px] text-muted">
                  {allow.map((step, index) => (
                    <li key={step} className="flex gap-3">
                      <span className="font-mono text-sm text-accent">{index + 1}</span>
                      <span className="text-pretty">{step}</span>
                    </li>
                  ))}
                </ol>
                <p className="mt-5 max-w-2xl text-[15px] text-muted text-pretty">
                  Or run this in Terminal before you open the download, and macOS will not ask at all:
                </p>
                <pre className="mt-3 max-w-2xl overflow-x-auto rounded-lg border border-line bg-surface px-4 py-3 font-mono text-[13px] text-foreground">
                  <code>{allowCommand}</code>
                </pre>
                <p className="mt-4 max-w-2xl text-sm text-faint text-pretty">
                  You only do this once. Later versions install themselves from inside the app. You can check the
                  download against the checksums on the{" "}
                  <a href={`${site.repo}/releases/latest`} className="text-muted underline underline-offset-4 hover:text-foreground">
                    release page
                  </a>
                  , or build the app from source.
                </p>
              </div>
              <div className="border-t border-line px-5 py-7 sm:px-8">
                <h3 className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">Works with</h3>
                <ul className="mt-4 flex flex-wrap gap-2">
                  {distros.map((item) => (
                    <li key={item} className="rounded-full border border-line px-3 py-1 text-sm text-muted">
                      {item}
                    </li>
                  ))}
                </ul>
              </div>
            </div>
          </div>
        </Unit>

        {/* Accounts */}
        <Unit id="pricing" number="09" label="Free">
          <Lead title="Start without an account." muted="Add one when you need more." />
          <div className="grid sm:grid-cols-2">
            <div className="flex flex-col px-5 py-10 sm:px-8 sm:py-12">
              <h3 className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">Without an account</h3>
              <p className="mt-5 flex items-baseline gap-3">
                <span className="display text-7xl font-bold sm:text-8xl">{site.guestServerLimit}</span>
                <span className="text-muted">servers</span>
              </p>
              <ul className="mt-7 mb-9 space-y-2.5 text-[15px] text-muted">
                <Tick>Every feature included</Tick>
                <Tick>No sign-up, no email</Tick>
                <Tick>Never contacts our service</Tick>
              </ul>
              <a href={download} className="button-secondary mt-auto w-full sm:w-fit">
                <DownloadIcon size={16} />
                Download for Mac
              </a>
            </div>
            <div className="relative flex flex-col overflow-hidden border-t border-line bg-surface px-5 py-10 sm:border-t-0 sm:border-l sm:px-8 sm:py-12">
              <div aria-hidden="true" className="pointer-events-none absolute -top-24 -right-24 size-72 rounded-full bg-accent/10 blur-3xl" />
              <h3 className="relative font-mono text-[11px] tracking-[0.16em] text-accent uppercase">With a free account</h3>
              <p className="relative mt-5 flex items-baseline gap-3">
                <span className="display text-7xl font-bold sm:text-8xl">Unlimited</span>
              </p>
              <ul className="relative mt-7 mb-9 space-y-2.5 text-[15px] text-muted">
                <Tick>Every feature included</Tick>
                <Tick>Sign in on every Mac you use</Tick>
                <Tick>Your servers and credentials are never sent to us</Tick>
              </ul>
              <Link href="/register" className="button-primary relative mt-auto w-full sm:w-fit">
                Create account
              </Link>
            </div>
          </div>
        </Unit>

        {/* Questions */}
        <Unit id="faq" number="10" label="Questions">
          <div className="grid lg:grid-cols-[340px_minmax(0,1fr)]">
            <div className="border-b border-line px-5 py-12 sm:px-8 lg:border-r lg:border-b-0 lg:py-14">
              <h2 className="display text-4xl font-bold text-balance sm:text-5xl">Before you download.</h2>
              <a href={`${site.repo}/issues`} className="mt-6 inline-flex items-center gap-2 text-sm text-muted transition-colors hover:text-foreground">
                <IssueOpenedIcon size={16} />
                Ask something else
              </a>
            </div>
            <div>
              {faq.map((item, index) => (
                <details key={item.question} className={`group border-line px-5 sm:px-8 ${index > 0 ? "border-t" : ""}`}>
                  <summary className="flex cursor-pointer list-none items-center justify-between gap-6 py-5 text-[17px] font-medium transition-colors hover:text-accent focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-accent [&::-webkit-details-marker]:hidden">
                    <h3>{item.question}</h3>
                    <span aria-hidden="true" className="font-mono text-lg text-faint transition-transform group-open:rotate-45">
                      +
                    </span>
                  </summary>
                  <p className="max-w-2xl pb-6 text-[15px] text-muted text-pretty">{item.answer}</p>
                </details>
              ))}
            </div>
          </div>
        </Unit>

        {/* Closing */}
        <section className="rails overflow-hidden border-t border-line">
          <span aria-hidden="true" className="cross -top-[6px] -left-[6px]" />
          <span aria-hidden="true" className="cross -top-[6px] -right-[6px]" />
          <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 h-full bg-[radial-gradient(ellipse_55%_80%_at_50%_100%,color-mix(in_oklab,var(--accent)_16%,transparent),transparent_70%)]" />
          <div className="relative px-5 py-24 text-center sm:px-8 sm:py-32">
            <h2 className="display mx-auto max-w-4xl text-5xl font-bold text-balance sm:text-7xl">
              Close the six terminal tabs.
            </h2>
            <p className="mx-auto mt-5 max-w-md text-[17px] text-muted text-pretty">
              One window per fleet, one connection per server.
            </p>
            <div className="mt-9 flex flex-wrap justify-center gap-3">
              <a href={download} className="button-primary h-12 px-6 text-[15px]">
                <DownloadIcon size={16} />
                Download for Mac
              </a>
              <a href={site.repo} className="button-secondary h-12 px-6 text-[15px]">
                <StarIcon size={16} />
                Star on GitHub
              </a>
            </div>
          </div>
        </section>
      </main>
      <Footer />
    </>
  );
}
