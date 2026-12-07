import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";
import { AccountForm } from "@/components/form";
import { ProviderButtons } from "@/components/providers";
import { Card } from "@/components/shell";
import { register } from "@/lib/actions";
import { safeNext } from "@/lib/api";

export const metadata: Metadata = {
  title: "Create account",
  description: "Create a free Rackside account to manage an unlimited number of Linux servers from your Mac.",
  alternates: { canonical: "/register" },
};

async function Form({ searchParams }: { searchParams: Promise<{ next?: string; error?: string }> }) {
  const params = await searchParams;
  const next = safeNext(params.next);
  return (
    <>
      <ProviderButtons next={next} error={params.error} />
      <AccountForm
        action={register}
        next={next}
        submit="Create account"
        fields={[
          { name: "name", label: "Name", autoComplete: "name" },
          { name: "email", label: "Email", type: "email", autoComplete: "email" },
          { name: "password", label: "Password", type: "password", autoComplete: "new-password", hint: "At least 8 characters." },
          { name: "password_confirmation", label: "Password again", type: "password", autoComplete: "new-password" },
        ]}
      />
      <p className="mt-4 text-[13px] text-faint text-pretty">
        By creating an account you agree to the{" "}
        <Link href="/terms" className="underline underline-offset-4 hover:text-foreground">
          terms
        </Link>{" "}
        and the{" "}
        <Link href="/privacy" className="underline underline-offset-4 hover:text-foreground">
          privacy policy
        </Link>
        .
      </p>
      <p className="mt-6 text-sm text-muted">
        Already have an account?{" "}
        <Link href={{ pathname: "/login", query: { next } }} className="text-foreground underline underline-offset-4">
          Sign in
        </Link>
      </p>
    </>
  );
}

export default function RegisterPage(props: { searchParams: Promise<{ next?: string; error?: string }> }) {
  return (
    <Card title="Create your account" lead="An account removes the limit on how many servers the app can hold.">
      <Suspense>
        <Form searchParams={props.searchParams} />
      </Suspense>
    </Card>
  );
}
