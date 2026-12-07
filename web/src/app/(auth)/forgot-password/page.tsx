import type { Metadata } from "next";
import Link from "next/link";
import { AccountForm } from "@/components/form";
import { Card } from "@/components/shell";
import { forgotPassword } from "@/lib/actions";

export const metadata: Metadata = {
  title: "Reset your password",
  description: "Get a link to choose a new password for your Rackside account.",
  robots: { index: false, follow: true },
};

export default function ForgotPasswordPage() {
  return (
    <Card title="Reset your password" lead="Enter the address of your account and we will email you a link.">
      <AccountForm
        action={forgotPassword}
        submit="Send the link"
        fields={[{ name: "email", label: "Email", type: "email", autoComplete: "email" }]}
      />
      <p className="mt-6 text-sm text-muted">
        Remembered it?{" "}
        <Link href="/login" className="text-foreground underline underline-offset-4">
          Sign in
        </Link>
      </p>
    </Card>
  );
}
