import Image from "next/image";
import Link from "next/link";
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
      downloadUrl: `${site.repo}/releases/latest`,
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

const download = `${site.repo}/releases/latest`;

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
  { value: "11", label: "screens, from stats to a terminal" },
  { value: "MIT", label: "licensed, source on GitHub" },
];

const features = [
  { title: "Docker", text: "Containers with live CPU and memory, images, volumes and networks. Create a container from an image, start, stop, restart, and read its logs." },
  { title: "Files", text: "Browse over SFTP, drag files and folders in and out with their permissions, and edit text files in place." },
  { title: "Terminal", text: "Tabbed shells on the connection that is already open. No second login, no second window." },
  { title: "Jump hosts", text: "Reach servers that sit behind a bastion. Each hop checks its own host key." },
  { title: "Your SSH setup", text: "Ed25519, ECDSA and RSA keys or a password, and new servers filled in from ~/.ssh/config." },
  { title: "Groups and search", text: "Keep production apart from staging, and find a server by name, host, group or tag." },
];

const steps = [
  ["Add a server", "Host, user, and a key or password. Or pick a host from your SSH config."],
  ["Check the fingerprint", "The first connection shows the server's host key. After that, a changed key stops the connection."],
  ["Manage it", "Actions that need root go through sudo, with the password you already use."],
];

/** One shelf of the page: a ruled section with its unit label. */
function Unit({
  id,
  number,
  label,
  children,
  className = "",
}: {
  id?: string;
  number: string;
  label: string;
  children: React.ReactNode;
  className?: string;
}) {
  return (
    <section id={id} className={`rails border-t border-line ${className}`}>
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

function DownloadIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d="M12 4v11m0 0 4.5-4.5M12 15l-4.5-4.5M5 20h14" />
    </svg>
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

export default function Home() {
  return (
    <>
      <Header>
        <span className="hidden sm:contents">
          <NavLink href="/#screens">Screens</NavLink>
          <NavLink href="/#security">Security</NavLink>
          <NavLink href="/#faq">FAQ</NavLink>
          <NavLink href={site.repo}>GitHub</NavLink>
        </span>
        <NavLink href="/login">Sign in</NavLink>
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
              <h1 className="display animate-rise text-[clamp(2.7rem,7.4vw,6.1rem)] font-bold lg:whitespace-nowrap [animation-delay:60ms]">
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
                    <DownloadIcon />
                    Download for Mac
                  </a>
                  <a href={site.repo} className="button-secondary h-12 px-6 text-[15px]">
                    View the source
                  </a>
                </div>
                <p className="mt-4 text-[13px] text-faint">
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

        {/* Screens */}
        <Unit id="screens" number="01" label="Every screen">
          <div className="border-b border-line px-5 py-14 sm:px-8 sm:py-20">
            <h2 className="display max-w-4xl text-4xl font-bold text-balance sm:text-6xl">
              The commands you know, <span className="text-muted">turned into an interface.</span>
            </h2>
            <p className="mt-5 max-w-xl text-[17px] text-muted text-pretty">
              Pick a command. This is what {site.name} runs for you, and the screen it becomes.
            </p>
          </div>
          <Showcase />
        </Unit>

        {/* Features */}
        <Unit number="02" label="And the rest">
          <div className="grid lg:grid-cols-[340px_minmax(0,1fr)]">
            <div className="border-b border-line px-5 py-12 sm:px-8 lg:border-r lg:border-b-0 lg:py-14">
              <h2 className="display text-4xl font-bold text-balance sm:text-5xl">Built for the way you already work.</h2>
            </div>
            <ul className="grid sm:grid-cols-2">
              {features.map((item, index) => (
                <li
                  key={item.title}
                  className={`group border-line px-5 py-9 transition-colors hover:bg-surface sm:px-8 ${index % 2 ? "sm:border-l" : ""} ${index > 0 ? "border-t" : ""} ${index === 1 ? "sm:border-t-0" : ""}`}
                >
                  <p className="font-mono text-[11px] tracking-[0.16em] text-faint transition-colors group-hover:text-accent">
                    {String(index + 1).padStart(2, "0")}
                  </p>
                  <h3 className="mt-4 text-lg font-semibold tracking-tight">{item.title}</h3>
                  <p className="mt-2 text-[15px] text-muted text-pretty">{item.text}</p>
                </li>
              ))}
            </ul>
          </div>
        </Unit>

        {/* Security */}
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
                {steps.map(([title, text], index) => (
                  <li key={title} className="flex gap-5">
                    <span className="font-mono text-[12px] leading-6 text-accent">{String(index + 1).padStart(2, "0")}</span>
                    <div>
                      <h3 className="font-medium">{title}</h3>
                      <p className="mt-1 max-w-md text-[15px] text-muted text-pretty">{text}</p>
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
                  <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                    <path d="M12 3 5 6v5c0 4.5 2.9 8.3 7 10 4.1-1.7 7-5.5 7-10V6l-7-3Z" />
                    <path d="M10 11V9.5a2 2 0 1 1 4 0V11m-5 0h6v4.5H9V11Z" />
                  </svg>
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

        {/* Accounts */}
        <Unit id="pricing" number="04" label="Free">
          <div className="border-b border-line px-5 py-14 sm:px-8 sm:py-16">
            <h2 className="display max-w-3xl text-4xl font-bold text-balance sm:text-5xl">
              Start without an account. <span className="text-muted">Add one when you need more.</span>
            </h2>
          </div>
          <div className="grid sm:grid-cols-2">
            <div className="flex flex-col px-5 py-10 sm:px-8 sm:py-12">
              <h3 className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">Without an account</h3>
              <p className="mt-5 flex items-baseline gap-3">
                <span className="display text-7xl font-bold sm:text-8xl">{site.guestServerLimit}</span>
                <span className="text-muted">servers</span>
              </p>
              <ul className="mt-7 mb-9 space-y-2.5 text-[15px] text-muted">
                <Check>Every feature included</Check>
                <Check>No sign-up, no email</Check>
                <Check>Never contacts our service</Check>
              </ul>
              <a href={download} className="button-secondary mt-auto w-full sm:w-fit">
                <DownloadIcon />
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
                <Check>Every feature included</Check>
                <Check>Sign in on every Mac you use</Check>
                <Check>Your servers and credentials are never sent to us</Check>
              </ul>
              <Link href="/register" className="button-primary relative mt-auto w-full sm:w-fit">
                Create account
              </Link>
            </div>
          </div>
        </Unit>

        {/* Questions */}
        <Unit id="faq" number="05" label="Questions">
          <div className="grid lg:grid-cols-[340px_minmax(0,1fr)]">
            <div className="border-b border-line px-5 py-12 sm:px-8 lg:border-r lg:border-b-0 lg:py-14">
              <h2 className="display text-4xl font-bold text-balance sm:text-5xl">Before you download.</h2>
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
                <DownloadIcon />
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
