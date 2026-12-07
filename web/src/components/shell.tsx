import Link from "next/link";
import { site } from "@/lib/site";

export function Logo() {
  return (
    <Link href="/" className="flex items-center gap-2.5 font-semibold tracking-tight">
      <svg width="26" height="26" viewBox="0 0 26 26" aria-hidden="true">
        <rect width="26" height="26" rx="6" className="fill-foreground" />
        {[6, 11.5, 17].map((y) => (
          <g key={y}>
            <rect x="5" y={y} width="16" height="3.5" rx="1" className="fill-background" />
            <circle cx="18.5" cy={y + 1.75} r="0.9" className="fill-accent" />
          </g>
        ))}
      </svg>
      {site.name}
    </Link>
  );
}

export function Header({ children }: { children?: React.ReactNode }) {
  return (
    <header className="border-b border-line">
      <div className="mx-auto flex h-14 w-full max-w-5xl items-center justify-between px-5">
        <Logo />
        <nav className="flex items-center gap-5 text-sm">{children}</nav>
      </div>
    </header>
  );
}

export function Footer() {
  return (
    <footer className="mt-auto border-t border-line">
      <div className="mx-auto flex w-full max-w-5xl flex-wrap items-center justify-between gap-3 px-5 py-6 text-sm text-muted">
        <span>{site.name} is open source under the MIT license.</span>
        <a href={site.repo} className="hover:text-foreground">
          Source on GitHub
        </a>
      </div>
    </footer>
  );
}

/** The centred card the sign-in pages share. */
export function Card({ title, lead, children }: { title: string; lead?: React.ReactNode; children: React.ReactNode }) {
  return (
    <main className="flex flex-1 items-start justify-center px-5 py-16">
      <div className="w-full max-w-sm">
        <h1 className="text-2xl font-semibold tracking-tight">{title}</h1>
        {lead ? <p className="mt-2 text-sm text-muted">{lead}</p> : null}
        <div className="mt-7">{children}</div>
      </div>
    </main>
  );
}
