import Link from "next/link";
import { Footer, Header } from "@/components/shell";
import { site } from "@/lib/site";

const features = [
  ["Overview", "CPU, memory, swap, network and disks, live, with history charts."],
  ["Processes and services", "Find what is running, stop it, and manage systemd units and their logs."],
  ["Docker", "Containers with their CPU and memory, images, volumes and networks. Create, start, stop, read logs."],
  ["Files", "Browse over SFTP, drag files in and out, and edit text files in place."],
  ["Terminal", "Tabbed shells on the connection you already have open."],
  ["Logs and ports", "The journal by level, any file in /var/log, and what is listening on which port."],
  ["Cron, users, packages", "Schedule jobs, manage accounts and groups, and install updates with APT or DNF."],
  ["Jump hosts", "Reach servers behind a bastion, and import hosts from your SSH config."],
];

export default function Home() {
  return (
    <>
      <Header>
        <a href={site.repo} className="text-muted hover:text-foreground">
          GitHub
        </a>
        <Link href="/login" className="text-muted hover:text-foreground">
          Sign in
        </Link>
        <Link href="/register" className="button-primary h-8 px-3">
          Create account
        </Link>
      </Header>

      <main className="mx-auto w-full max-w-5xl px-5">
        <section className="py-20 sm:py-28">
          <p className="font-mono text-[13px] text-accent">Open source · macOS 15 or later</p>
          <h1 className="mt-4 max-w-3xl text-4xl font-semibold tracking-tight text-balance sm:text-6xl">
            Your Linux servers, managed from a Mac app.
          </h1>
          <p className="mt-6 max-w-2xl text-lg text-muted text-pretty">
            {site.name} connects over SSH and shows you the whole machine: load, processes, services, containers,
            files and logs. There is nothing to install on the server, and your keys and passwords stay on your Mac.
          </p>
          <div className="mt-9 flex flex-wrap gap-3">
            <a href={`${site.repo}/releases/latest`} className="button-primary h-11 px-5">
              Download for Mac
            </a>
            <a href={site.repo} className="button-secondary h-11 px-5">
              View the source
            </a>
          </div>
        </section>

        <section className="border-t border-line py-16">
          <h2 className="text-2xl font-semibold tracking-tight">What is in it</h2>
          <dl className="mt-8 grid gap-x-10 gap-y-7 sm:grid-cols-2">
            {features.map(([title, text]) => (
              <div key={title}>
                <dt className="font-medium">{title}</dt>
                <dd className="mt-1 text-[15px] text-muted">{text}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section className="border-t border-line py-16">
          <h2 className="text-2xl font-semibold tracking-tight">Free, with or without an account</h2>
          <div className="mt-8 grid gap-5 sm:grid-cols-2">
            <div className="rounded-lg border border-line p-6">
              <h3 className="font-medium">Without an account</h3>
              <p className="mt-3 text-4xl font-semibold tracking-tight">
                {site.guestServerLimit} <span className="text-base font-normal text-muted">servers</span>
              </p>
              <p className="mt-3 text-[15px] text-muted">
                Download the app and connect. Every feature is included.
              </p>
            </div>
            <div className="rounded-lg border border-line bg-surface p-6">
              <h3 className="font-medium">With a free account</h3>
              <p className="mt-3 text-4xl font-semibold tracking-tight">
                Unlimited <span className="text-base font-normal text-muted">servers</span>
              </p>
              <p className="mt-3 text-[15px] text-muted">
                Create an account here, then choose Sign In in the app. Your server list and credentials are never
                sent to us.
              </p>
              <Link href="/register" className="button-primary mt-5">
                Create account
              </Link>
            </div>
          </div>
        </section>
      </main>
      <Footer />
    </>
  );
}
