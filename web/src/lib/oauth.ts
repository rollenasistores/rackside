import "server-only";
import { cookies } from "next/headers";
import { safeNext } from "./api";

export const providers = ["github", "google"] as const;
export type Provider = (typeof providers)[number];

export function isProvider(value: string): value is Provider {
  return (providers as readonly string[]).includes(value);
}

/** What the sign-in page says when a provider sign-in did not finish. */
export const oauthErrors: Record<string, string> = {
  cancelled: "The sign-in was cancelled.",
  expired: "That sign-in took too long or was started somewhere else. Try again.",
  email: "That account has no verified email address to sign in with.",
  failed: "That sign-in could not be completed. Try again.",
  unavailable: "That way of signing in is not available right now.",
};

const COOKIE = "rackside_oauth";
type Pending = { provider: Provider; state: string; next: string };

/** Keeps the state for the ten minutes a sign-in may take. Only this site's /auth pages receive it. */
export async function rememberOAuth(pending: Pending) {
  (await cookies()).set(COOKIE, JSON.stringify(pending), {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    path: "/auth",
    maxAge: 600,
  });
}

/** Reads the pending sign-in and forgets it, so a state works once. */
export async function takeOAuth(): Promise<Pending | null> {
  const jar = await cookies();
  const raw = jar.get(COOKIE)?.value;
  jar.delete({ name: COOKIE, path: "/auth" });
  if (!raw) return null;
  try {
    const value = JSON.parse(raw);
    if (!isProvider(value.provider) || typeof value.state !== "string") return null;
    return { provider: value.provider, state: value.state, next: safeNext(value.next) };
  } catch {
    return null;
  }
}
