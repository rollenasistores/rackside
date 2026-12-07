import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";
import { AccountForm } from "@/components/form";
import { ProviderButtons } from "@/components/providers";
import { Card } from "@/components/shell";
import { login } from "@/lib/actions";
import { safeNext } from "@/lib/api";

export const metadata: Metadata = {
  title: "Sign in",
  description: "Sign in to your Rackside account to manage your Macs and use more than 2 servers.",
  alternates: { canonical: "/login" },
};

async function Form({ searchParams }: { searchParams: Promise<{ next?: string; error?: string }> }) {
  const params = await searchParams;
  const next = safeNext(params.next);
  return (
    <>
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
      <p className="mt-6 text-sm text-muted">
        New here?{" "}
        <Link href={{ pathname: "/register", query: { next } }} className="text-foreground underline underline-offset-4">
          Create an account
        </Link>
      </p>
    </>
  );
}

export default function LoginPage(props: { searchParams: Promise<{ next?: string; error?: string }> }) {
  return (
    <Card title="Sign in">
      <Suspense>
        <Form searchParams={props.searchParams} />
      </Suspense>
    </Card>
  );
}
