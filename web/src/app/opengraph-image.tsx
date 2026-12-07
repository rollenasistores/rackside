import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { ImageResponse } from "next/og";
import { site } from "@/lib/site";

export const alt = `${site.name}: ${site.tagline} over SSH`;
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

/** The card shown when the site is shared: the headline over the app's Overview screen. */
export default async function OpenGraphImage() {
  const shot = await readFile(join(process.cwd(), "public/shots/overview.png"));
  const src = `data:image/png;base64,${shot.toString("base64")}`;
  const mark = await readFile(join(process.cwd(), "public/logo.svg"));
  const logo = `data:image/svg+xml;base64,${mark.toString("base64")}`;

  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", background: "linear-gradient(135deg, #143523 0%, #0b120e 42%, #090b0a 70%)", color: "#eef0ea", position: "relative", overflow: "hidden" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 16, padding: "56px 64px 0" }}>
          {/* eslint-disable-next-line jsx-a11y/alt-text */}
          <img src={logo} width={50} height={50} />
          <div style={{ fontSize: 30, fontWeight: 600 }}>{site.name}</div>
          <div style={{ marginLeft: "auto", fontSize: 20, color: "#9ca59e", letterSpacing: 2 }}>OPEN SOURCE · MACOS</div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", padding: "40px 64px 0", fontSize: 84, fontWeight: 700, lineHeight: 1, letterSpacing: -3 }}>
          <div style={{ color: "#9ca59e" }}>SSH in once.</div>
          <div>See everything.</div>
        </div>
        <div style={{ padding: "22px 64px 0", fontSize: 27, color: "#9ca59e" }}>
          A Mac app for managing Linux servers. Nothing to install on the server.
        </div>
        {/* eslint-disable-next-line jsx-a11y/alt-text */}
        <img src={src} width={760} height={490} style={{ position: "absolute", right: -70, bottom: -250 }} />
      </div>
    ),
    size,
  );
}
