import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { Suspense } from "react";
import { Footer, Header } from "@/components/shell";
import { logout, resendVerification, revokeDevice } from "@/lib/actions";
import { api, currentUser, emailEnabled, sessionToken, type Device } from "@/lib/api";
import { site } from "@/lib/site";

export const metadata: Metadata = { title: "Account", robots: { index: false, follow: false } };

const dateFormat = new Intl.DateTimeFormat("en", { dateStyle: "medium" });

const notices: Record<string, string> = {
  verified: "Your email address is confirmed.",
  invalid: "That confirmation link is not valid any more. Send a new one below.",
  sent: "A new confirmation email is on its way.",
  wait: "Wait a minute before asking for another email.",
};

async function Account({ searchParams }: { searchParams: Promise<{ notice?: string }> }) {
  const { notice } = await searchParams;
  const user = await currentUser();
  if (!user) redirect("/login");
  const result = await api<{ devices: Device[] }>("/devices", { token: await sessionToken() });
  const devices = result.ok ? result.data.devices : [];

  return (
    <>
      <h1 className="text-3xl font-semibold tracking-tight">Hello, {user.name}</h1>
      <p className="mt-2 text-muted">{user.email}</p>

      {notice && notices[notice] ? (
        <p role="status" className="mt-6 rounded-lg border border-line bg-raised px-4 py-3 text-sm">
          {notices[notice]}
        </p>
      ) : null}

      {!user.email_verified && (await emailEnabled()) ? (
        <section className="mt-6 flex flex-wrap items-center justify-between gap-4 rounded-lg border border-amber/40 p-5">
          <div>
            <h2 className="font-medium">Confirm your email address</h2>
            <p className="mt-1 text-[15px] text-muted">
              We sent a link to {user.email}. Confirming it lets you reset your password later.
            </p>
          </div>
          <form action={resendVerification}>
            <button type="submit" className="button-secondary h-9 px-3.5">
              Send it again
            </button>
          </form>
        </section>
      ) : null}

      <section className="mt-10 rounded-lg border border-line p-6">
        <h2 className="font-medium">Your plan</h2>
        <p className="mt-2 text-[15px] text-muted">
          {user.server_limit === null
            ? "Unlimited servers on every Mac you sign in to."
            : `Up to ${user.server_limit} servers on every Mac you sign in to.`}
        </p>
      </section>

      <section className="mt-5 rounded-lg border border-line p-6">
        <h2 className="font-medium">Signed-in Macs</h2>
        {devices.length === 0 ? (
          <div className="mt-2 text-[15px] text-muted">
            <p>No Mac is signed in yet. Open {site.name}, then choose Sign In from the sidebar.</p>
            <a href={`${site.repo}/releases/latest/download/Rackside.dmg`} className="button-secondary mt-4">
              Download for Mac
            </a>
          </div>
        ) : (
          <ul className="mt-3 divide-y divide-line">
            {devices.map((device) => (
              <li key={device.id} className="flex items-center justify-between gap-4 py-3">
                <div className="min-w-0">
                  <p className="truncate text-[15px]">{device.name}</p>
                  <p className="text-[13px] text-muted">
                    Signed in {dateFormat.format(new Date(device.signed_in_at))}
                    {device.last_used_at ? ` · last seen ${dateFormat.format(new Date(device.last_used_at))}` : ""}
                  </p>
                </div>
                <form action={revokeDevice}>
                  <input type="hidden" name="id" value={device.id} />
                  <button type="submit" className="button-secondary h-8 px-3">
                    Sign out
                  </button>
                </form>
              </li>
            ))}
          </ul>
        )}
      </section>
    </>
  );
}

export default function DashboardPage(props: { searchParams: Promise<{ notice?: string }> }) {
  return (
    <>
      <Header>
        <form action={logout}>
          <button type="submit" className="text-muted hover:text-foreground">
            Sign out
          </button>
        </form>
      </Header>
      <main className="mx-auto w-full max-w-2xl flex-1 px-5 py-14">
        <Suspense fallback={<p className="text-muted">Loading your account…</p>}>
          <Account searchParams={props.searchParams} />
        </Suspense>
      </main>
      <Footer />
    </>
  );
}
