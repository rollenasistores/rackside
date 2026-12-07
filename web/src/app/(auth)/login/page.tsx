import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";
import { AccountForm } from "@/components/form";
import { ProviderButtons } from "@/components/providers";
import { Card } from "@/components/shell";
import { login } from "@/lib/actions";
import { emailEnabled, safeNext } from "@/lib/api";

export const metadata: Metadata = {
  title: "Sign in",
  description: "Sign in to your Rackside account to manage your Macs and use more than 2 servers.",
  alternates: { canonical: "/login" },
};

const notices: Record<string, string> = {
  reset: "Your password is changed. Sign in with the new one.",
  verified: "Your email address is confirmed. Sign in to continue.",
  invalid: "That confirmation link is not valid any more. Sign in to send a new one.",
};

async function Form({ searchParams }: { searchParams: Promise<{ next?: string; error?: string; notice?: string }> }) {
  const params = await searchParams;
  const next = safeNext(params.next);
  return (
    <>
      {params.notice && notices[params.notice] ? (
        <p role="status" className="mb-5 rounded-lg border border-line bg-raised px-4 py-3 text-sm text-pretty">
          {notices[params.notice]}
        </p>
      ) : null}
      <ProviderButtons next={next} error={params.error} />
      <AccountForm
        action={login}
        next={next}
        submit="Sign in"
        fields={[
          { name: "email", label: "Email", type: "email", autoComplete: "email" },
          { name: "password", label: "Password", type: "password", autoComplete: "current-password" },
        ]}
      />
      {(await emailEnabled()) ? (
        <p className="mt-4 text-sm">
          <Link href="/forgot-password" className="text-muted underline underline-offset-4 hover:text-foreground">
            Forgot your password?
          </Link>
        </p>
      ) : null}
      <p className="mt-6 text-sm text-muted">
        New here?{" "}
        <Link href={{ pathname: "/register", query: { next } }} className="text-foreground underline underline-offset-4">
          Create an account
        </Link>
      </p>
    </>
  );
}

export default function LoginPage(props: { searchParams: Promise<{ next?: string; error?: string; notice?: string }> }) {
  return (
    <Card title="Sign in">
      <Suspense>
        <Form searchParams={props.searchParams} />
      </Suspense>
    </Card>
  );
}
