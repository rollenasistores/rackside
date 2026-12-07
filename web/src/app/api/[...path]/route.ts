import { NextRequest } from "next/server";

/**
 * Passes /api/* on to the Laravel API, so the Mac app and the website share one domain.
 * The address is read when a request arrives, not when the site is built.
 */
async function forward(request: NextRequest, context: RouteContext<"/api/[...path]">) {
  const { path } = await context.params;
  const target = `${process.env.API_URL ?? "http://127.0.0.1:8000"}/api/${path.map(encodeURIComponent).join("/")}${request.nextUrl.search}`;

  const headers = new Headers();
  for (const name of ["accept", "authorization", "content-type"]) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }
  // Rate limits apply to the caller, not to this server.
  const caller = request.headers.get("cf-connecting-ip") ?? request.headers.get("x-forwarded-for");
  if (caller) headers.set("x-forwarded-for", caller);

  const hasBody = request.method !== "GET" && request.method !== "HEAD";
  try {
    const response = await fetch(target, {
      method: request.method,
      headers,
      body: hasBody ? await request.arrayBuffer() : undefined,
      cache: "no-store",
      redirect: "manual",
    });
    return new Response(response.status === 204 ? null : await response.arrayBuffer(), {
      status: response.status,
      headers: { "content-type": response.headers.get("content-type") ?? "application/json" },
    });
  } catch {
    return Response.json({ message: "The service is not reachable right now." }, { status: 503 });
  }
}

export { forward as GET, forward as POST, forward as DELETE };
