import Image from "next/image";
import Link from "next/link";
import { Footer, Header, NavLink } from "@/components/shell";
import { Showcase } from "@/components/showcase";
import { site } from "@/lib/site";

function Icon({ d }: { d: string }) {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d={d} />
    </svg>
  );
}

const more = [
  { title: "Docker", text: "Containers with live CPU and memory, images, volumes and networks. Create a container from an image, start, stop, restart, and read its logs.", icon: "M21 8.5 12 3 3 8.5v7L12 21l9-5.5v-7ZM3 8.5l9 5.5 9-5.5M12 14v7", wide: true },
  { title: "Files", text: "Browse over SFTP, drag files and folders in and out with their permissions, and edit text files in place.", icon: "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7Z" },
  { title: "Terminal", text: "Tabbed shells on the connection that is already open. No second login.", icon: "M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1Zm3 4 3 3-3 3m5 0h4" },
  { title: "Jump hosts", text: "Reach servers that sit behind a bastion. Each hop checks its own host key.", icon: "M5 12h6m0 0-3-3m3 3-3 3m6-9h3a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-3" },
  { title: "Your SSH setup", text: "Ed25519, ECDSA and RSA keys or a password, and new servers filled in from ~/.ssh/config.", icon: "M15 7a4 4 0 1 1-3.9 5H8v2H6v2H3v-3l5.1-5.1A4 4 0 0 1 15 7Zm1 3h.01" },
  { title: "Groups and search", text: "Keep production apart from staging, and find a server by name, host, group or tag.", icon: "M4 6h16M4 12h10M4 18h6m8-4 3 3m-1.5-4.5a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z", wide: true },
];

const principles = [
  { title: "Nothing on the server", text: "No agent, no daemon, no open port. Rackside logs in over SSH and runs the commands you would run yourself." },
  { title: "Secrets stay on your Mac", text: "Passwords and passphrases live in the macOS Keychain. Host keys are checked on first use and again every time." },
  { title: "Open source", text: "MIT licensed. Read how it works, build it yourself, or change it." },
];

export default function Home() {
  return (
    <>
      <Header>
        <span className="hidden sm:contents">
          <NavLink href="/#features">Features</NavLink>
          <NavLink href="/#how">How it works</NavLink>
          <NavLink href={site.repo}>GitHub</NavLink>
        </span>
        <NavLink href="/login">Sign in</NavLink>
        <Link href="/register" className="button-primary ml-1 h-9 px-3.5">
          Create account
        </Link>
      </Header>

      <main>
        {/* Hero */}
        <section className="relative overflow-hidden">
          <div aria-hidden="true" className="grid-backdrop pointer-events-none absolute inset-0" />
          <div aria-hidden="true" className="glow pointer-events-none absolute -top-56 left-1/2 h-[640px] w-[1100px] -translate-x-1/2" />

          <div className="relative mx-auto w-full max-w-6xl px-5 pt-20 sm:px-8 sm:pt-28">
            <div className="mx-auto max-w-3xl text-center">
              <a
                href={site.repo}
                className="inline-flex animate-rise items-center gap-2 rounded-full border border-line bg-surface/70 py-1 pr-3.5 pl-2.5 text-[13px] text-muted backdrop-blur transition-colors hover:border-faint hover:text-foreground"
              >
                <span className="size-1.5 rounded-full bg-accent shadow-[0_0_10px_var(--accent)]" />
                Open source · native for macOS 15 and later
              </a>
              <h1 className="mt-7 animate-rise text-[2.6rem] leading-[1.04] font-semibold tracking-[-0.035em] text-balance [animation-delay:60ms] sm:text-7xl">
                Your Linux servers,
                <br />
                <span className="bg-gradient-to-br from-foreground via-foreground to-accent bg-clip-text text-transparent">
                  one Mac app.
                </span>
              </h1>
              <p className="mx-auto mt-6 max-w-xl animate-rise text-lg text-muted text-pretty [animation-delay:120ms]">
                {site.name} connects over SSH and shows you the whole machine: load, processes, services, containers,
                files and logs. Nothing to install on the server.
              </p>
              <div className="mt-9 flex animate-rise flex-wrap justify-center gap-3 [animation-delay:180ms]">
                <a href={`${site.repo}/releases/latest`} className="button-primary h-12 px-6 text-[15px]">
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                    <path d="M12 4v11m0 0 4.5-4.5M12 15l-4.5-4.5M5 20h14" />
                  </svg>
                  Download for Mac
                </a>
                <a href={site.repo} className="button-secondary h-12 px-6 text-[15px]">
                  View the source
                </a>
              </div>
              <p className="mt-5 animate-rise text-[13px] text-faint [animation-delay:220ms]">
                Free. {site.guestServerLimit} servers without an account, unlimited with one.
              </p>
            </div>

            <div className="relative mt-16 animate-rise [animation-delay:280ms] sm:mt-20">
              <div aria-hidden="true" className="glow pointer-events-none absolute inset-x-[8%] -top-16 bottom-[20%]" />
              <Image
                src="/shots/overview.png"
                alt="Rackside showing a server's CPU, memory, network and disk usage"
                width={2360}
                height={1520}
                priority
                sizes="(min-width: 1152px) 1088px, 100vw"
                className="relative h-auto w-full drop-shadow-[0_40px_80px_rgba(0,0,0,0.6)]"
              />
              <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 h-1/3 bg-gradient-to-t from-background to-transparent" />
            </div>
          </div>
        </section>

        {/* Principles */}
        <section className="mx-auto w-full max-w-6xl px-5 sm:px-8">
          <dl className="grid gap-px overflow-hidden rounded-2xl border border-line bg-line sm:grid-cols-3">
            {principles.map((item) => (
              <div key={item.title} className="bg-surface p-7">
                <dt className="font-medium">{item.title}</dt>
                <dd className="mt-2 text-[15px] text-muted text-pretty">{item.text}</dd>
              </div>
            ))}
          </dl>
        </section>

        {/* Showcase */}
        <section id="features" className="mx-auto w-full max-w-6xl px-5 py-24 sm:px-8 sm:py-32">
          <div className="mx-auto mb-10 max-w-2xl text-center">
            <p className="eyebrow">Every screen</p>
            <h2 className="mt-3 text-3xl font-semibold tracking-tight text-balance sm:text-5xl">
              The commands you know, as an interface.
            </h2>
          </div>
          <Showcase />
        </section>

        {/* More */}
        <section className="border-y border-line bg-surface/40">
          <div className="mx-auto w-full max-w-6xl px-5 py-24 sm:px-8">
            <div className="max-w-2xl">
              <p className="eyebrow">And the rest</p>
              <h2 className="mt-3 text-3xl font-semibold tracking-tight text-balance sm:text-4xl">
                Built for the way you already work.
              </h2>
            </div>
            <ul className="mt-12 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
              {more.map((item) => (
                <li
                  key={item.title}
                  className={`group rounded-2xl border border-line bg-surface p-6 transition-colors hover:border-faint ${item.wide ? "lg:col-span-2" : ""}`}
                >
                  <span className="inline-flex size-10 items-center justify-center rounded-xl border border-line bg-raised text-accent">
                    <Icon d={item.icon} />
                  </span>
                  <h3 className="mt-5 font-medium">{item.title}</h3>
                  <p className="mt-2 text-[15px] text-muted text-pretty">{item.text}</p>
                </li>
              ))}
            </ul>
          </div>
        </section>

        {/* How it works */}
        <section id="how" className="mx-auto w-full max-w-6xl px-5 py-24 sm:px-8 sm:py-32">
          <div className="grid items-center gap-14 lg:grid-cols-2">
            <div>
              <p className="eyebrow">How it works</p>
              <h2 className="mt-3 text-3xl font-semibold tracking-tight text-balance sm:text-4xl">
                It is just SSH. That is the point.
              </h2>
              <p className="mt-5 text-[17px] text-muted text-pretty">
                Rackside opens one SSH connection and runs ordinary commands on it, then turns their output into
                screens. Disconnect and nothing is left behind.
              </p>
              <ol className="mt-9 space-y-6">
                {[
                  ["Add a server", "Host, user, and a key or password. Or pick a host from your SSH config."],
                  ["Check the fingerprint", "The first connection shows the server's host key. After that, a changed key stops the connection."],
                  ["Manage it", "Actions that need root go through sudo, with the password you already use."],
                ].map(([title, text], index) => (
                  <li key={title} className="flex gap-4">
                    <span className="flex size-7 shrink-0 items-center justify-center rounded-full border border-line bg-raised font-mono text-[12px] text-accent">
                      {index + 1}
                    </span>
                    <div>
                      <h3 className="font-medium">{title}</h3>
                      <p className="mt-1 text-[15px] text-muted text-pretty">{text}</p>
                    </div>
                  </li>
                ))}
              </ol>
            </div>

            <div className="relative">
              <div aria-hidden="true" className="glow pointer-events-none absolute -inset-10 opacity-70" />
              <div className="relative overflow-hidden rounded-2xl border border-line bg-[#0e1112] shadow-2xl shadow-black/50">
                <div className="flex items-center gap-2 border-b border-line px-4 py-3">
                  <span className="size-2.5 rounded-full bg-[#ff5f57]" />
                  <span className="size-2.5 rounded-full bg-[#febc2e]" />
                  <span className="size-2.5 rounded-full bg-[#28c840]" />
                  <span className="ml-3 font-mono text-[12px] text-faint">some of what Rackside runs for you</span>
                </div>
                <pre className="overflow-x-auto p-5 font-mono text-[13px] leading-7 text-muted">
                  <code>
                    {[
                      ["Overview", "head -n 1 /proc/stat; cat /proc/loadavg; df -kP"],
                      ["Processes", "ps -eo pid=,user=,pcpu=,pmem=,rss=,args="],
                      ["Services", "systemctl list-units --type=service --all"],
                      ["Docker", "docker ps -a --format '{{json .}}'"],
                      ["Logs", "journalctl -n 500 --no-pager -o json"],
                      ["Ports", "ss -tulnpH"],
                      ["Cron", "crontab -l"],
                    ].map(([label, command]) => (
                      <span key={label} className="block">
                        <span className="text-faint"># {label}</span>
                        {"\n"}
                        <span className="text-accent">$</span> <span className="text-foreground">{command}</span>
                        {"\n"}
                      </span>
                    ))}
                    <span className="text-accent">$</span>{" "}
                    <span className="inline-block h-4 w-2 translate-y-0.5 animate-blink bg-foreground/80" />
                  </code>
                </pre>
              </div>
            </div>
          </div>
        </section>

        {/* Accounts */}
        <section id="pricing" className="border-t border-line">
          <div className="mx-auto w-full max-w-6xl px-5 py-24 sm:px-8">
            <div className="mx-auto max-w-2xl text-center">
              <p className="eyebrow">Free</p>
              <h2 className="mt-3 text-3xl font-semibold tracking-tight text-balance sm:text-4xl">
                Start without an account. Add one when you need more.
              </h2>
            </div>
            <div className="mx-auto mt-12 grid max-w-4xl gap-5 sm:grid-cols-2">
              <div className="rounded-2xl border border-line bg-surface p-8">
                <h3 className="text-sm font-medium text-muted">Without an account</h3>
                <p className="mt-4 flex items-baseline gap-2">
                  <span className="text-6xl font-semibold tracking-tight">{site.guestServerLimit}</span>
                  <span className="text-muted">servers</span>
                </p>
                <ul className="mt-6 space-y-2.5 text-[15px] text-muted">
                  <Check>Every feature included</Check>
                  <Check>No sign-up, no email</Check>
                  <Check>Never contacts our service</Check>
                </ul>
                <a href={`${site.repo}/releases/latest`} className="button-secondary mt-8 w-full">
                  Download for Mac
                </a>
              </div>
              <div className="relative rounded-2xl border border-accent/40 bg-surface p-8 shadow-[0_0_60px_-20px_var(--accent)]">
                <span className="absolute -top-3 left-8 rounded-full bg-accent px-2.5 py-0.5 text-[12px] font-semibold text-accent-ink">
                  Free account
                </span>
                <h3 className="text-sm font-medium text-muted">With an account</h3>
                <p className="mt-4 flex items-baseline gap-2">
                  <span className="text-6xl font-semibold tracking-tight">Unlimited</span>
                  <span className="text-muted">servers</span>
                </p>
                <ul className="mt-6 space-y-2.5 text-[15px] text-muted">
                  <Check>Every feature included</Check>
                  <Check>Sign in on every Mac you use</Check>
                  <Check>Your servers and credentials are never sent to us</Check>
                </ul>
                <Link href="/register" className="button-primary mt-8 w-full">
                  Create account
                </Link>
              </div>
            </div>
          </div>
        </section>

        {/* Closing */}
        <section className="relative overflow-hidden border-t border-line">
          <div aria-hidden="true" className="glow pointer-events-none absolute -bottom-72 left-1/2 h-[560px] w-[900px] -translate-x-1/2" />
          <div className="relative mx-auto w-full max-w-3xl px-5 py-28 text-center sm:px-8">
            <h2 className="text-4xl font-semibold tracking-tight text-balance sm:text-5xl">
              Stop keeping six terminal tabs open per server.
            </h2>
            <div className="mt-9 flex flex-wrap justify-center gap-3">
              <a href={`${site.repo}/releases/latest`} className="button-primary h-12 px-6 text-[15px]">
                Download for Mac
              </a>
              <a href={site.repo} className="button-secondary h-12 px-6 text-[15px]">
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

function Check({ children }: { children: React.ReactNode }) {
  return (
    <li className="flex gap-2.5">
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" className="mt-0.5 shrink-0 text-accent">
        <path d="m5 12.5 4.5 4.5L19 7.5" />
      </svg>
      <span>{children}</span>
    </li>
  );
}
