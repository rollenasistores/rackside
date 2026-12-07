import { redirect } from "next/navigation";
import { api, safeNext } from "@/lib/api";
import { isProvider, rememberOAuth } from "@/lib/oauth";

/** Starts sign-in with GitHub or Google: remembers a one-time state and sends the person to the provider. */
export async function GET(request: Request, { params }: { params: Promise<{ provider: string }> }) {
  const { provider } = await params;
  const next = safeNext(new URL(request.url).searchParams.get("next"));
  if (!isProvider(provider)) redirect("/login");

  const state = crypto.randomUUID().replaceAll("-", "") + crypto.randomUUID().replaceAll("-", "");
  const result = await api<{ url: string }>(`/oauth/${provider}/url?state=${state}`);
  if (!result.ok) redirect(`/login?${new URLSearchParams({ error: "unavailable", next })}`);

  await rememberOAuth({ provider, state, next });
  redirect(result.data.url);
}
