import { redirect } from "next/navigation";
import { api, startSession, type User } from "@/lib/api";
import { isProvider, takeOAuth } from "@/lib/oauth";

/** Where GitHub or Google sends the person back. Checks the state, trades the code for a session. */
export async function GET(request: Request, { params }: { params: Promise<{ provider: string }> }) {
  const { provider } = await params;
  const query = new URL(request.url).searchParams;
  const pending = await takeOAuth();
  const back = (error: string) =>
    redirect(`/login?${new URLSearchParams({ error, ...(pending ? { next: pending.next } : {}) })}`);

  // The state proves this browser started the sign-in, so a link from elsewhere cannot finish one.
  if (!isProvider(provider) || !pending || pending.provider !== provider || pending.state !== query.get("state")) {
    back("expired");
  }
  const code = query.get("code");
  if (!code) back("cancelled");

  const result = await api<{ token: string; user: User }>(`/oauth/${provider}/session`, {
    method: "POST",
    body: { code },
  });
  if (!result.ok) back(result.errors.provider?.[0]?.includes("verified email") ? "email" : "failed");
  else {
    await startSession(result.data.token);
    redirect(pending!.next);
  }
}
