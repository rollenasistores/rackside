import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";
import { AccountForm } from "@/components/form";
import { Card } from "@/components/shell";
import { resetPassword } from "@/lib/actions";

export const metadata: Metadata = { title: "Choose a new password", robots: { index: false, follow: false } };

type Params = { token?: string; email?: string };

async function Form({ searchParams }: { searchParams: Promise<Params> }) {
  const { token = "", email = "" } = await searchParams;
  if (!token || !email) {
    return (
      <p className="text-[15px] text-muted">
        This link is not complete. Open it again from the email, or{" "}
        <Link href="/forgot-password" className="text-foreground underline underline-offset-4">
          ask for a new one
        </Link>
        .
      </p>
    );
  }
  return (
    <>
      <p className="mb-5 text-[15px] text-muted">
        For <span className="text-foreground">{email}</span>. Every Mac and browser signed in to this account will be
        signed out.
      </p>
      <AccountForm
        action={resetPassword}
        hidden={{ token, email }}
        submit="Save the new password"
        fields={[
          { name: "password", label: "New password", type: "password", autoComplete: "new-password", hint: "At least 8 characters." },
          { name: "password_confirmation", label: "New password again", type: "password", autoComplete: "new-password" },
        ]}
      />
    </>
  );
}

export default function ResetPasswordPage(props: { searchParams: Promise<Params> }) {
  return (
    <Card title="Choose a new password">
      <Suspense>
        <Form searchParams={props.searchParams} />
      </Suspense>
    </Card>
  );
}
