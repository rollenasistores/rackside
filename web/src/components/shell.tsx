import Link from "next/link";
import { site } from "@/lib/site";

export function Mark({ size = 26 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 26 26" aria-hidden="true">
      <rect width="26" height="26" rx="6.5" className="fill-raised stroke-line" strokeWidth="1" />
      {[6.5, 11.25, 16].map((y) => (
        <g key={y}>
          <rect x="5.5" y={y} width="15" height="3.5" rx="1.1" className="fill-foreground/85" />
          <circle cx="17.9" cy={y + 1.75} r="0.9" className="fill-accent" />
        </g>
      ))}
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

export function Footer() {
  return (
    <footer className="mt-auto border-t border-line">
      <div className="mx-auto flex w-full max-w-[1200px] flex-col gap-6 px-5 py-10 sm:flex-row sm:items-center sm:justify-between sm:px-8">
        <div className="flex items-center gap-3 text-sm text-muted">
          <Mark size={22} />
          <span>{site.name} is open source under the MIT license.</span>
        </div>
        <nav className="flex gap-6 text-sm text-muted">
          <a href={site.repo} className="transition-colors hover:text-foreground">
            GitHub
          </a>
          <a href={`${site.repo}/releases`} className="transition-colors hover:text-foreground">
            Releases
          </a>
          <a href={`${site.repo}/issues`} className="transition-colors hover:text-foreground">
            Report a problem
          </a>
        </nav>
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
