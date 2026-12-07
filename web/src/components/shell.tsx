import { MarkGithubIcon } from "@primer/octicons-react";
import Link from "next/link";
import { site } from "@/lib/site";

/** The logo: an R built from rack units. */
export function Mark({ size = 26 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 512 512" aria-hidden="true">
      <rect width="512" height="512" rx="116" className="fill-raised" />
      <rect x="6" y="6" width="500" height="500" rx="110" fill="none" className="stroke-line" strokeWidth="12" />
      <g className="fill-foreground">
        <path d="M132 120h188a60 60 0 0 1 60 60a12 12 0 0 1-12 12H132a12 12 0 0 1-12-12v-48a12 12 0 0 1 12-12z" />
        <path d="M132 220h236a12 12 0 0 1 12 12a60 60 0 0 1-60 60H132a12 12 0 0 1-12-12v-48a12 12 0 0 1 12-12z" />
        <rect x="120" y="320" width="96" height="72" rx="12" />
      </g>
      <path d="M268 320h70l54 72h-76a12 12 0 0 1-9.6-4.8z" className="fill-accent" />
      <circle cx="330" cy="156" r="13" fill="#2fb878" />
      <circle cx="330" cy="256" r="13" fill="#2fb878" />
    </svg>
  );
}

export function Logo() {
  return (
    <Link href="/" className="flex items-center gap-2.5 text-[15px] font-semibold tracking-tight">
      <Mark />
      {site.name}
    </Link>
  );
}

export function Header({ children }: { children?: React.ReactNode }) {
  return (
    <header className="sticky top-0 z-40 border-b border-line/70 bg-background/75 backdrop-blur-xl">
      <div className="mx-auto flex h-15 w-full max-w-[1200px] items-center justify-between px-5 sm:px-8">
        <Logo />
        <nav className="flex items-center gap-1 text-sm sm:gap-2">{children}</nav>
      </div>
    </header>
  );
}

export function NavLink({ href, children }: { href: string; children: React.ReactNode }) {
  const className = "rounded-md px-3 py-1.5 text-muted transition-colors hover:text-foreground";
  return href.startsWith("/") && !href.startsWith("/#") ? (
    <Link href={href} className={className}>
      {children}
    </Link>
  ) : (
    <a href={href} className={className}>
      {children}
    </a>
  );
}

const footerLinks: { title: string; links: [string, string][] }[] = [
  {
    title: "Product",
    links: [
      ["Screens", "/#screens"],
      ["Features", "/#features"],
      ["How it works", "/#security"],
      ["Compare", "/#compare"],
      ["Questions", "/#faq"],
    ],
  },
  {
    title: "Account",
    links: [
      ["Create account", "/register"],
      ["Sign in", "/login"],
      ["Your devices", "/dashboard"],
    ],
  },
  {
    title: "Project",
    links: [
      ["Source code", site.repo],
      ["Releases", `${site.repo}/releases`],
      ["Report a problem", `${site.repo}/issues`],
      ["License (MIT)", `${site.repo}/blob/main/LICENSE`],
    ],
  },
  {
    title: "Legal",
    links: [
      ["Privacy policy", "/privacy"],
      ["Terms of use", "/terms"],
    ],
  },
];

export function Footer() {
  return (
    <footer className="mt-auto border-t border-line">
      <div className="mx-auto grid w-full max-w-[1200px] gap-10 px-5 py-14 sm:px-8 sm:grid-cols-2 lg:grid-cols-[1.4fr_repeat(4,1fr)]">
        <div>
          <Logo />
          <p className="mt-4 max-w-xs text-sm text-muted text-pretty">
            A Mac app for managing Linux servers over SSH. Free and open source.
          </p>
          <a
            href={site.repo}
            className="mt-5 inline-flex items-center gap-2 text-sm text-muted transition-colors hover:text-foreground"
          >
            <MarkGithubIcon size={16} />
            rollenasistores/rackside
          </a>
        </div>
        {footerLinks.map((group) => (
          <nav key={group.title} aria-label={group.title}>
            <h2 className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">{group.title}</h2>
            <ul className="mt-4 space-y-2.5 text-sm">
              {group.links.map(([label, href]) => (
                <li key={label}>
                  {href.startsWith("/") && !href.startsWith("/#") ? (
                    <Link href={href} className="text-muted transition-colors hover:text-foreground">
                      {label}
                    </Link>
                  ) : (
                    <a href={href} className="text-muted transition-colors hover:text-foreground">
                      {label}
                    </a>
                  )}
                </li>
              ))}
            </ul>
          </nav>
        ))}
      </div>
      <div className="border-t border-line">
        <p className="mx-auto w-full max-w-[1200px] px-5 py-5 font-mono text-[11px] tracking-[0.08em] text-faint sm:px-8">
          {site.name} is open source under the MIT license. Not affiliated with any hosting provider.
        </p>
      </div>
    </footer>
  );
}

/** The centred card the sign-in pages share. */
export function Card({ title, lead, children }: { title: string; lead?: React.ReactNode; children: React.ReactNode }) {
  return (
    <main className="relative flex flex-1 items-start justify-center overflow-hidden px-5 py-16 sm:py-24">
      <div aria-hidden="true" className="grid-backdrop pointer-events-none absolute inset-0" />
      <div aria-hidden="true" className="glow pointer-events-none absolute -top-40 left-1/2 h-[420px] w-[720px] -translate-x-1/2" />
      <div className="relative w-full max-w-[400px] animate-rise rounded-2xl border border-line bg-surface/80 p-7 shadow-2xl shadow-black/40 backdrop-blur sm:p-9">
        <h1 className="text-2xl font-semibold tracking-tight">{title}</h1>
        {lead ? <p className="mt-2 text-[15px] text-muted">{lead}</p> : null}
        <div className="mt-7">{children}</div>
      </div>
    </main>
  );
}
