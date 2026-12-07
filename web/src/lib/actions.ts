"use server";

import { redirect } from "next/navigation";
import { api, endSession, safeNext, sessionToken, startSession, type User } from "./api";

export type FormState = {
  message?: string;
  /** Shown in place of the form once there is nothing more to fill in. */
  done?: string;
  errors?: Record<string, string[]>;
  values?: Record<string, string>;
};

type Session = { token: string; user: User };

export async function register(_: FormState, form: FormData): Promise<FormState> {
  const values = { name: String(form.get("name") ?? ""), email: String(form.get("email") ?? "") };
  const result = await api<Session>("/register", {
    method: "POST",
    body: {
      ...values,
      password: form.get("password"),
      password_confirmation: form.get("password_confirmation"),
    },
  });
  if (!result.ok) return { message: result.message, errors: result.errors, values };
  await startSession(result.data.token);
  redirect(safeNext(String(form.get("next") ?? "")));
}

export async function login(_: FormState, form: FormData): Promise<FormState> {
  const values = { email: String(form.get("email") ?? "") };
  const result = await api<Session>("/login", {
    method: "POST",
    body: { ...values, password: form.get("password") },
  });
  if (!result.ok) return { message: result.message, errors: result.errors, values };
  await startSession(result.data.token);
  redirect(safeNext(String(form.get("next") ?? "")));
}

/** Asks for a reset link. Says the same thing whether or not the address has an account. */
export async function forgotPassword(_: FormState, form: FormData): Promise<FormState> {
  const values = { email: String(form.get("email") ?? "") };
  const result = await api("/password/forgot", { method: "POST", body: values });
  if (!result.ok && result.status !== 404) return { message: result.message, errors: result.errors, values };
  return { done: "If that address has an account, a link to choose a new password is on its way. It works for an hour." };
}

export async function resetPassword(_: FormState, form: FormData): Promise<FormState> {
  const result = await api("/password/reset", {
    method: "POST",
    body: {
      token: form.get("token"),
      email: form.get("email"),
      password: form.get("password"),
      password_confirmation: form.get("password_confirmation"),
    },
  });
  if (!result.ok) return { message: result.errors.token?.[0] ?? result.message, errors: result.errors };
  redirect("/login?notice=reset");
}

export async function resendVerification() {
  const token = await sessionToken();
  if (!token) redirect("/login");
  const result = await api("/email/resend", { method: "POST", token });
  redirect(`/dashboard?notice=${result.ok ? "sent" : "wait"}`);
}

export async function logout() {
  const token = await sessionToken();
  if (token) await api("/logout", { method: "POST", token });
  await endSession();
  redirect("/");
}

export async function revokeDevice(form: FormData) {
  const token = await sessionToken();
  if (!token) redirect("/login");
  await api(`/devices/${Number(form.get("id"))}`, { method: "DELETE", token });
  redirect("/dashboard");
}

/** Hands the sign-in to the Mac app: asks for a one-time code and opens the app with it. */
export async function approveApp(_: FormState, form: FormData): Promise<FormState> {
  const token = await sessionToken();
  if (!token) redirect("/login");
  const result = await api<{ code: string; scheme: string }>("/app/authorize", {
    method: "POST",
    token,
    body: { challenge: form.get("challenge"), device_name: form.get("device") || undefined },
  });
  if (!result.ok) {
    return { message: result.status === 422 ? "This sign-in link is not valid. Start again from the app." : result.message };
  }
  const query = new URLSearchParams({ code: result.data.code, state: String(form.get("state") ?? "") });
  redirect(`${result.data.scheme}://auth?${query}`);
}
