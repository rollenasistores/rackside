import "server-only";
import { cookies } from "next/headers";

/** Where the Laravel API lives, as seen from this server. */
const API_URL = process.env.API_URL ?? "http://127.0.0.1:8000";
const SESSION_COOKIE = "rackside_session";

export type User = { id: number; name: string; email: string; email_verified: boolean; server_limit: number | null };
export type Device = { id: number; name: string; signed_in_at: string; last_used_at: string | null };

export type ApiResult<T> =
  | { ok: true; data: T }
  | { ok: false; status: number; message: string; errors: Record<string, string[]> };

export async function api<T>(
  path: string,
  options: { method?: string; body?: unknown; token?: string | null } = {},
): Promise<ApiResult<T>> {
  let response: Response;
  try {
    response = await fetch(`${API_URL}/api${path}`, {
      method: options.method ?? "GET",
      headers: {
        Accept: "application/json",
        ...(options.body ? { "Content-Type": "application/json" } : {}),
        ...(options.token ? { Authorization: `Bearer ${options.token}` } : {}),
      },
      body: options.body ? JSON.stringify(options.body) : undefined,
      cache: "no-store",
    });
  } catch {
    return { ok: false, status: 503, message: "The service is not reachable right now. Try again in a moment.", errors: {} };
  }

  const text = await response.text();
  const json = text ? safeParse(text) : null;
  if (response.ok) return { ok: true, data: json as T };
  return {
    ok: false,
    status: response.status,
    message:
      response.status === 429
        ? "Too many attempts. Wait a minute and try again."
        : (json?.message ?? "Something went wrong. Try again."),
    errors: json?.errors ?? {},
  };
}

function safeParse(text: string) {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

export async function sessionToken(): Promise<string | null> {
  return (await cookies()).get(SESSION_COOKIE)?.value ?? null;
}

export async function startSession(token: string) {
  (await cookies()).set(SESSION_COOKIE, token, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    path: "/",
    maxAge: 60 * 60 * 24 * 30,
  });
}

export async function endSession() {
  (await cookies()).delete(SESSION_COOKIE);
}

/** The signed-in account, or null when there is no valid session. */
export async function currentUser(): Promise<User | null> {
  const token = await sessionToken();
  if (!token) return null;
  const result = await api<{ user: User }>("/me", { token });
  return result.ok ? result.data.user : null;
}

/** Whether the service can send email, which password reset and address confirmation need. */
export async function emailEnabled(): Promise<boolean> {
  const result = await api<{ email: boolean }>("/features");
  return result.ok && result.data.email;
}

/** Only paths on this site are followed after sign-in. */
export function safeNext(next: string | undefined | null): string {
  return next && next.startsWith("/") && !next.startsWith("//") ? next : "/dashboard";
}
