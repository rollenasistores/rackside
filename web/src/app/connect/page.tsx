import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { Suspense } from "react";
import { ApproveForm } from "@/components/form";
import { Card, Footer, Header } from "@/components/shell";
import { approveApp, logout } from "@/lib/actions";
import { currentUser } from "@/lib/api";

export const metadata: Metadata = { title: "Sign in to the app", robots: { index: false, follow: false } };

type Params = { challenge?: string; state?: string; device?: string };

/** The Mac app opens this page to sign in. The person confirms, and the app is opened with a one-time code. */
async function Approve({ searchParams }: { searchParams: Promise<Params> }) {
  const { challenge = "", state = "", device = "" } = await searchParams;
  if (!/^[A-Za-z0-9_-]{43}$/.test(challenge) || !state) {
    return <p className="text-sm text-danger">This sign-in link is not valid. Start again from the app.</p>;
  }

  const user = await currentUser();
  if (!user) {
    const here = `/connect?${new URLSearchParams({ challenge, state, device })}`;
    redirect(`/login?${new URLSearchParams({ next: here })}`);
  }

  return (
    <>
      <p className="mb-6 text-[15px] text-muted">
        Rackside on <span className="text-foreground">{device || "your Mac"}</span> will be signed in as{" "}
        <span className="text-foreground">{user.email}</span>. Only continue if you started this from the app.
      </p>
      <ApproveForm action={approveApp} hidden={{ challenge, state, device }} label="Continue to Rackside" />
      <form action={logout} className="mt-4">
        <button type="submit" className="text-sm text-muted underline underline-offset-4 hover:text-foreground">
          Use a different account
        </button>
      </form>
    </>
  );
}

export default function ConnectPage(props: { searchParams: Promise<Params> }) {
  return (
    <>
      <Header />
      <Card title="Sign in to the app">
        <Suspense fallback={<p className="text-sm text-muted">Checking your session…</p>}>
          <Approve searchParams={props.searchParams} />
        </Suspense>
      </Card>
      <Footer />
    </>
  );
}
