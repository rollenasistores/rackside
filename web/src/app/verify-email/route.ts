import { redirect } from "next/navigation";
import { api, sessionToken } from "@/lib/api";

/** The link in the confirmation email. Passes it to the API, then shows the result where the person can see it. */
export async function GET(request: Request) {
  const query = new URL(request.url).searchParams;
  const result = await api("/email/verify", {
    method: "POST",
    body: { id: query.get("id"), expires: query.get("expires"), signature: query.get("signature") },
  });
  const notice = result.ok ? "verified" : "invalid";
  redirect((await sessionToken()) ? `/dashboard?notice=${notice}` : `/login?notice=${notice}`);
}
