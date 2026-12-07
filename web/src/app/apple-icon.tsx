import { ImageResponse } from "next/og";

export const size = { width: 180, height: 180 };
export const contentType = "image/png";

export default function AppleIcon() {
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "center", gap: 12, padding: "0 38px", background: "#161b18" }}>
        {[0, 1, 2].map((row) => (
          <div key={row} style={{ display: "flex", alignItems: "center", justifyContent: "flex-end", height: 24, borderRadius: 7, background: "#eef0ea", paddingRight: 12 }}>
            <div style={{ width: 12, height: 12, borderRadius: 6, background: "#2fa56c" }} />
          </div>
        ))}
      </div>
    ),
    size,
  );
}
