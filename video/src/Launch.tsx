import { AbsoluteFill, Audio, Img, Sequence, interpolate, staticFile } from "remotion";
import { AppWindow } from "./App";
import { Backdrop, FPS, Mark, Ring, Scene, Shine, Words, clamp, color, display, font, leave, pop, progress, rise, track, typed, useBeat, useCanvas } from "./theme";
import timeline from "./timeline.json";
import voiceoverShort from "./voiceover-short.json";
import voiceoverFull from "./voiceover.json";

/* ───────────────────────────── 0. 2:07 AM ───────────────────────────── */

const alerts = [
  { title: "web-01 · CPU 97%", body: "Above 90% for the last five minutes." },
  { title: "web-01 · Load average 7.9", body: "Four cores. That is not a good number." },
  { title: "Queue is backing up", body: "1,204 jobs waiting. Customers are too." },
];

function Alert() {
  const beat = useBeat();
  const { portrait } = useCanvas();
  const out = leave(beat, 132, 12);
  const pulse = 0.5 + 0.5 * Math.sin(beat / 4.5);
  return (
    <AbsoluteFill style={{ background: "#050606", opacity: 1 - out, transform: `scale(${1 + out * 0.08})` }}>
      <AbsoluteFill style={{ background: "radial-gradient(ellipse 75% 75% at 50% 50%, transparent 45%, rgba(255,70,50,0.5) 100%)", opacity: progress(beat, 16, 20) * (0.35 + 0.65 * pulse) }} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div style={{ fontFamily: font.mono, fontWeight: 500, fontSize: portrait ? 330 : 470, letterSpacing: "-0.06em", color: color.foreground, opacity: 0.1 + 0.08 * progress(beat, 0, 30) }}>2:07</div>
      </AbsoluteFill>
      <div style={{ position: "absolute", left: "50%", top: portrait ? 210 : 64, width: 660, marginLeft: -330, transform: `scale(${portrait ? 1.45 : 1})`, transformOrigin: "50% 0" }}>
      {alerts.map((alert, index) => {
        const from = timeline.alerts[index];
        const drop = pop(beat, from, 11);
        const shake = beat > from ? Math.sin((beat - from) * 1.9) * 5 * Math.exp(-(beat - from) / 7) : 0;
        return (
          <div
            key={alert.title}
            style={{
              position: "relative",
              marginBottom: 18,
              padding: "20px 24px",
              boxSizing: "border-box",
              borderRadius: 26,
              background: "rgba(34,37,38,0.92)",
              border: "1px solid rgba(255,255,255,0.14)",
              boxShadow: "0 30px 70px rgba(0,0,0,0.6), 0 0 60px rgba(255,80,60,0.18)",
              display: "flex",
              gap: 20,
              alignItems: "center",
              opacity: Math.min(1, Math.max(0, drop * 1.5)),
              transform: `translateY(${(1 - drop) * -190}px) rotate(${shake * 0.25}deg) translateX(${shake}px)`,
            }}
          >
            <div style={{ width: 62, height: 62, borderRadius: 16, background: "linear-gradient(180deg, #ff7a6b, #e5372b)", color: "#fff", fontFamily: font.sans, fontWeight: 600, fontSize: 42, lineHeight: "62px", textAlign: "center", flexShrink: 0 }}>!</div>
            <div>
              <div style={{ fontFamily: font.sans, fontWeight: 600, fontSize: 29, color: color.foreground }}>{alert.title}</div>
              <div style={{ fontFamily: font.sans, fontSize: 24, color: color.muted, marginTop: 3 }}>{alert.body}</div>
            </div>
            <div style={{ marginLeft: "auto", alignSelf: "flex-start", fontFamily: font.sans, fontSize: 21, color: color.faint }}>now</div>
          </div>
        );
      })}
      </div>
      <div style={{ position: "absolute", left: 60, right: 60, top: portrait ? 1090 : 700, textAlign: "center" }}>
        <div style={{ ...display, fontSize: 158, color: color.foreground }}>
          <Words text="Your server is on fire." beat={beat} from={80} />
        </div>
      </div>
    </AbsoluteFill>
  );
}

/* ───────────────────────── 1. Six terminal tabs ───────────────────────── */

const terminals = [
  { command: "ps aux --sort=-%cpu | head", output: ["USER   PID %CPU %MEM COMMAND", "www   2291 41.2  3.1 php-fpm: pool www", "mysql  812 12.7  9.4 /usr/sbin/mysqld", "root  1104  3.0  0.6 nginx: master"] },
  { command: "systemctl status nginx", output: ["● nginx.service - A high performance web server", "   Loaded: loaded (enabled)", "   Active: active (running) since Mon", " Main PID: 1104 (nginx)"] },
  { command: "journalctl -u nginx -f", output: ["09:12:01 web-01 nginx[1104]: reload", "09:12:04 web-01 nginx[1104]: 200 GET /", "09:12:09 web-01 nginx[1104]: 502 GET /api", "09:12:10 web-01 nginx[1104]: upstream timed out"] },
  { command: "ss -tulnp", output: ["tcp LISTEN 0.0.0.0:22     sshd", "tcp LISTEN 0.0.0.0:80     nginx", "tcp LISTEN 0.0.0.0:443    nginx", "tcp LISTEN 127.0.0.1:3306 mysqld"] },
  { command: "crontab -l", output: ["*/15 * * * * /usr/local/bin/backup.sh", "0 3 * * *   certbot renew --quiet", "30 4 * * 0  apt-get -y autoremove", "@reboot     /opt/app/start.sh"] },
  { command: "df -h && free -m", output: ["/dev/vda1   80G   61G   19G  77% /", "tmpfs      3.9G     0  3.9G   0% /dev/shm", "Mem:   7951  5210   312  2429", "Swap:  2047   140  1907"] },
];

const COLLAPSE = 118;

function Terminal({ index, beat }: { index: number; beat: number }) {
  const { cx, cy, portrait } = useCanvas();
  const { command, output } = terminals[index];
  const start = 2 + index * 7;
  const arrive = pop(beat, start, 15);
  const collapse = leave(beat, COLLAPSE + index * 1.5, 18);
  const x = portrait ? ((index % 2) - 0.5) * 600 : ((index % 3) - 1) * 610;
  const y = portrait ? (Math.floor(index / 2) - 1) * 400 - 60 : (Math.floor(index / 3) - 0.5) * 400 - 30;
  const depth = (1 - Math.min(1, arrive)) * -700 + [40, -30, 20, -40, 50, -10][index];
  const bob = Math.sin(beat / 18 + index * 1.7) * 7;
  const linesShown = Math.floor(interpolate(beat, [start + 20, start + 38], [0, output.length], clamp));
  const typing = beat > start + 2 && beat < start + 40;

  return (
    <div
      style={{
        position: "absolute",
        left: cx - 280,
        top: cy - 170,
        width: 560,
        height: 340,
        transform: `translate3d(${x * (1 - collapse)}px, ${(y + bob) * (1 - collapse)}px, ${depth * (1 - collapse)}px) rotateZ(${collapse * (index % 2 ? 26 : -26)}deg) scale(${1 - 0.94 * collapse})`,
        opacity: Math.min(1, arrive * 1.4) * (1 - collapse * collapse),
        borderRadius: 16,
        border: `1px solid ${typing ? "rgba(86,214,150,0.55)" : color.line}`,
        background: color.surface,
        boxShadow: typing ? "0 30px 70px rgba(0,0,0,0.6), 0 0 50px rgba(86,214,150,0.16)" : "0 30px 70px rgba(0,0,0,0.6)",
        overflow: "hidden",
      }}
    >
      <div style={{ display: "flex", gap: 9, padding: "16px 18px", borderBottom: `1px solid ${color.line}`, background: color.raised }}>
        {["#ff5f57", "#febc2e", "#28c840"].map((dot) => (
          <div key={dot} style={{ width: 13, height: 13, borderRadius: 13, background: dot, opacity: 0.75 }} />
        ))}
      </div>
      <div style={{ padding: "20px 22px", fontFamily: font.mono, fontSize: 19, lineHeight: 1.75, color: color.faint, whiteSpace: "pre" }}>
        <div style={{ color: color.foreground }}>
          <span style={{ color: color.accent }}>$ </span>
          {typed(command, beat, start + 4)}
          <span style={{ color: color.accent, opacity: typing && Math.floor(beat / 6) % 2 === 0 ? 1 : 0 }}>▌</span>
        </div>
        {output.slice(0, linesShown).map((line) => (
          <div key={line} style={{ overflow: "hidden", textOverflow: "ellipsis" }}>
            {line}
          </div>
        ))}
      </div>
    </div>
  );
}

function OldWay() {
  const beat = useBeat();
  const { portrait } = useCanvas();
  const dim = progress(beat, 58, 16) * (1 - leave(beat, COLLAPSE - 6, 10));
  const sway = interpolate(beat, [0, 150], [-9, 7]);
  const push = interpolate(beat, [0, 150], [1.08, 1]);
  const textOut = leave(beat, COLLAPSE - 8, 10);
  const flash = interpolate(beat, [COLLAPSE + 14, 144], [0, 1], clamp);
  return (
    <AbsoluteFill>
      <Backdrop glow={0.3} />
      <AbsoluteFill style={{ perspective: 1700 }}>
        <AbsoluteFill style={{ transformStyle: "preserve-3d", transform: `scale(${push * (portrait ? 0.84 : 1)}) rotateX(7deg) rotateY(${sway}deg)` }}>
          {terminals.map((_, index) => (
            <Terminal key={index} index={index} beat={beat} />
          ))}
        </AbsoluteFill>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "rgba(9,11,10,0.8)", opacity: dim }} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", opacity: 1 - textOut, transform: `scale(${1 + textOut * 0.12})` }}>
        <div style={{ ...display, fontSize: portrait ? 122 : 138, color: color.foreground, textAlign: "center" }}>
          <Words text="The old way:" beat={beat} from={60} style={{ color: color.muted }} />
        </div>
        <div style={{ ...display, fontSize: portrait ? 122 : 138, color: color.foreground, textAlign: "center" }}>
          <Words text="six terminal tabs." beat={beat} from={70} />
        </div>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "radial-gradient(circle at 50% 50%, rgba(140,255,200,0.95), rgba(86,214,150,0.35) 22%, transparent 48%)", opacity: flash * flash }} />
    </AbsoluteFill>
  );
}

/* ───────────────────────────── 2. The name ───────────────────────────── */

function Title() {
  const beat = useBeat();
  const { cy, portrait } = useCanvas();
  const arrive = pop(beat, 0, 11);
  const out = leave(beat, 97, 11);
  const flash = 1 - progress(beat, 0, 16);
  return (
    <AbsoluteFill style={{ opacity: 1 - out, transform: `scale(${1 + out * 0.35})`, filter: out > 0 ? `blur(${out * 14}px)` : undefined }}>
      <Backdrop glow={0.5 + 0.5 * progress(beat, 0, 40)} />
      <Ring beat={beat} from={0} length={34} top={cy - 140} />
      <Ring beat={beat} from={5} length={40} size={2300} top={cy - 140} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 38 }}>
          <div style={{ position: "relative", transform: `scale(${0.3 + 0.7 * arrive}) rotate(${(1 - arrive) * -24}deg)`, opacity: Math.min(1, arrive * 2) }}>
            <div style={{ position: "absolute", inset: -70, borderRadius: "50%", background: "radial-gradient(closest-side, rgba(86,214,150,0.5), transparent)", opacity: 0.5 + 0.2 * Math.sin(beat / 9) }} />
            <div style={{ position: "relative" }}>
              <Mark size={160} />
              <Shine beat={beat} from={16} length={22} radius={36} />
            </div>
          </div>
          <div style={{ fontFamily: font.sans, fontWeight: 600, fontSize: 132, letterSpacing: "-0.045em", color: color.foreground, display: "flex" }}>
            {"Rackside".split("").map((letter, index) => (
              <span key={index} style={{ display: "inline-block", ...rise(beat, 6 + index * 1.6, 14, 46) }}>
                {letter}
              </span>
            ))}
          </div>
        </div>
        <div style={{ ...display, fontSize: portrait ? 112 : 96, marginTop: 70, textAlign: "center", padding: "0 50px" }}>
          <Words text="SSH in once." beat={beat} from={24} style={{ color: color.muted }} />
          <Words text="See everything." beat={beat} from={36} style={{ color: color.foreground }} />
        </div>
        <div style={{ fontFamily: font.sans, fontSize: 34, color: color.muted, marginTop: 36, ...rise(beat, 50) }}>
          A Mac app for managing Linux servers.
        </div>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "radial-gradient(circle at 50% 37%, rgba(140,255,200,0.95), rgba(86,214,150,0.35) 22%, transparent 48%)", opacity: flash * flash }} />
    </AbsoluteFill>
  );
}

/* ──────────────────────────── 3. The fix, live ──────────────────────────── */

const { phases, killed: KILLED, restarted: RESTARTED } = timeline.demo;
const DEMO = timeline.scenes.find((scene) => scene.name === "Demo")!.beats;
const BASE = 1.12;

/** Where the camera looks: [beat, zoom, x, y], x and y in the window's own points. */
const camera = [
  [0, 1.5, 640, 230],
  [34, 1.5, 640, 230],
  [84, 1, 590, 380],
  [116, 1, 590, 380],
  [148, 1.42, 800, 170],
  [236, 1.42, 800, 170],
  [272, 1, 590, 380],
  [292, 1, 590, 380],
  [322, 1.55, 640, 240],
  [372, 1.55, 640, 240],
  [398, 1, 590, 380],
  [408, 1, 590, 380],
  [434, 1.42, 800, 190],
  [512, 1.42, 800, 190],
  [540, 1.1, 720, 430],
  [630, 1.02, 620, 395],
];

const captions = [
  "See the whole machine at a glance.",
  "Find what is eating the CPU. Quit it.",
  "Fixed. In two clicks.",
  "Start a service again without the typing.",
  "Watch the logs come back healthy.",
];

function Burst({ beat, from, top }: { beat: number; from: number; top: number }) {
  const { cx } = useCanvas();
  if (beat < from || beat > from + 36) return null;
  const p = progress(beat, from, 36);
  return (
    <>
      {Array.from({ length: 22 }, (_, index) => {
        const angle = (index / 22) * Math.PI * 2 + index * 0.7;
        const reach = (260 + (index % 5) * 90) * p;
        const size = 7 + (index % 4) * 4;
        return (
          <div
            key={index}
            style={{
              position: "absolute",
              left: cx + Math.cos(angle) * reach - size / 2,
              top: top + Math.sin(angle) * reach * 0.7 + p * p * 120 - size / 2,
              width: size,
              height: size,
              borderRadius: index % 3 ? size : 2,
              background: index % 4 === 0 ? "#eef0ea" : color.accent,
              opacity: 1 - p,
              transform: `rotate(${index * 40 + p * 200}deg)`,
            }}
          />
        );
      })}
    </>
  );
}

function Demo() {
  const beat = useBeat();
  const { cx, portrait } = useCanvas();
  const [wide, x, y] = track(beat, camera);
  // The vertical film has room to spare above and below, so it moves in closer.
  const zoom = portrait ? 1 + (wide - 1) * 1.6 : wide;
  const base = portrait ? 0.9 : BASE;
  const eye = portrait ? 600 : 452;
  const enter = progress(beat, 0, 24);
  const out = leave(beat, DEMO - 12, 12);
  const punch = beat >= KILLED ? 0.05 * Math.exp(-(beat - KILLED) / 6) : 0;
  const scale = base * (zoom + punch);
  const phase = phases.reduce((found, start, index) => (beat >= start ? index : found), 0);
  const phaseEnd = phases[phase + 1] ?? DEMO;
  const captionOut = leave(beat, phaseEnd - 9, 8);
  return (
    <AbsoluteFill style={{ opacity: 1 - out }}>
      <Backdrop glow={0.45} />
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          transformOrigin: "0 0",
          transform: `translate(${cx - x * scale}px, ${eye - y * scale + (1 - enter) * 120}px) scale(${scale})`,
          opacity: enter,
        }}
      >
        <AppWindow t={beat} />
      </div>
      <Ring beat={beat} from={KILLED} length={30} size={1900} top={eye} />
      <Ring beat={beat} from={RESTARTED} length={30} size={1900} top={eye} />
      <Burst beat={beat} from={phases[2] + 22} top={eye - 30} />
      <Burst beat={beat} from={RESTARTED} top={eye - 30} />
      <AbsoluteFill style={{ background: portrait ? "linear-gradient(180deg, rgba(9,11,10,0.9) 4%, rgba(9,11,10,0) 14%, rgba(9,11,10,0) 64%, rgba(9,11,10,0.97) 75%)" : "linear-gradient(180deg, rgba(9,11,10,0) 66%, rgba(9,11,10,0.97) 81%)" }} />
      <div style={{ position: "absolute", left: 50, right: 50, ...(portrait ? { top: 1470 } : { bottom: 62 }), textAlign: "center", opacity: 1 - captionOut, transform: `translateY(${captionOut * 20}px)` }}>
        <div style={{ fontFamily: font.mono, fontSize: portrait ? 28 : 21, letterSpacing: "0.16em", color: color.accent, textTransform: "uppercase", marginBottom: portrait ? 22 : 12, ...rise(beat, phases[phase] + 2, 12, 10) }}>
          {String(phase + 1).padStart(2, "0")} / {String(captions.length).padStart(2, "0")}
        </div>
        <div style={{ ...display, fontSize: portrait ? 92 : 70, color: color.foreground }}>
          <Words key={phase} text={captions[phase]} beat={beat} from={phases[phase] + 5} gap={2.5} />
        </div>
      </div>
    </AbsoluteFill>
  );
}

/* ───────────────────────────── 4. And more ───────────────────────────── */

const rows = [
  ["overview", "processes", "services", "logs", "packages"],
  ["users", "ports", "cron", "overview", "processes"],
  ["logs", "packages", "users", "services", "ports"],
];
const more = ["Docker", "Files", "Ports", "Cron jobs", "Packages", "Users", "Terminal"];

function More() {
  const beat = useBeat();
  const { portrait } = useCanvas();
  const out = leave(beat, 97, 11);
  return (
    <AbsoluteFill style={{ opacity: 1 - out }}>
      <Backdrop glow={0.4} />
      <AbsoluteFill style={{ perspective: 2000 }}>
        <div style={{ position: "absolute", left: -500, top: -60, width: 2900, transform: "rotateX(30deg) rotateZ(-8deg)", transformOrigin: "50% 40%" }}>
          {rows.map((row, rowIndex) => (
            <div
              key={rowIndex}
              style={{
                display: "flex",
                gap: 34,
                marginBottom: 34,
                transform: `translateX(${(rowIndex % 2 ? -1 : 1) * interpolate(beat, [0, 108], [-190, 70]) - (rowIndex % 2) * 220}px)`,
              }}
            >
              {row.map((id, index) => {
                const p = progress(beat, index * 3 + rowIndex * 5, 22);
                return (
                  <Img
                    key={index}
                    src={staticFile(`shots/${id}.png`)}
                    style={{ width: 760, flexShrink: 0, opacity: p, transform: `translateY(${(1 - p) * 120}px)`, filter: "drop-shadow(0 30px 50px rgba(0,0,0,0.65))" }}
                  />
                );
              })}
            </div>
          ))}
        </div>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "linear-gradient(180deg, rgba(9,11,10,0) 42%, rgba(9,11,10,0.96) 72%)" }} />
      <div style={{ position: "absolute", left: portrait ? 60 : 110, right: portrait ? 60 : 110, bottom: portrait ? 260 : 96 }}>
        <div style={{ ...display, fontSize: portrait ? 118 : 104, color: color.foreground }}>
          <Words text="And the rest of the server." beat={beat} from={10} />
        </div>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 16, marginTop: 36 }}>
          {more.map((label, index) => (
            <div
              key={label}
              style={{
                fontFamily: font.sans,
                fontWeight: 500,
                fontSize: 30,
                color: color.foreground,
                padding: "14px 30px",
                borderRadius: 999,
                border: `1px solid rgba(86,214,150,0.3)`,
                background: color.surface,
                ...rise(beat, 26 + index * 4, 16, 18),
              }}
            >
              {label}
            </div>
          ))}
        </div>
      </div>
    </AbsoluteFill>
  );
}

/* ──────────────────────────── 5. It is just SSH ──────────────────────────── */

const facts = ["No agent", "No daemon", "No open port"];

function Node({ title, detail, style }: { title: string; detail: string; style: React.CSSProperties }) {
  return (
    <div style={{ width: 330, padding: "26px 30px", borderRadius: 20, border: `1px solid ${color.line}`, background: color.surface, boxShadow: "0 30px 60px rgba(0,0,0,0.5)", ...style }}>
      <div style={{ fontFamily: font.sans, fontWeight: 600, fontSize: 34, color: color.foreground }}>{title}</div>
      <div style={{ fontFamily: font.mono, fontSize: 21, color: color.faint, marginTop: 8 }}>{detail}</div>
    </div>
  );
}

function JustSSH() {
  const beat = useBeat();
  const out = leave(beat, 133, 11);
  const { portrait } = useCanvas();
  const line = progress(beat, 40, 24);
  const WIRE = 520;
  return (
    <AbsoluteFill style={{ opacity: 1 - out, transform: `scale(${1 - out * 0.06})` }}>
      <Backdrop glow={0.5} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div style={{ ...display, fontSize: 124, textAlign: "center", padding: "0 40px" }}>
          <Words text="It is just SSH." beat={beat} from={4} style={{ color: color.foreground }} />
        </div>
        <div style={{ ...display, fontSize: 124, textAlign: "center" }}>
          <Words text="That is the point." beat={beat} from={18} style={{ color: color.muted }} />
        </div>

        <div style={{ display: "flex", alignItems: "center", marginTop: 76, transform: `scale(${portrait ? 0.86 : 1})` }}>
          <Node title="Your Mac" detail="Rackside" style={rise(beat, 32, 18, 24)} />
          <div style={{ position: "relative", width: WIRE, height: 60 }}>
            <div style={{ position: "absolute", left: 0, top: 29, height: 2, width: WIRE * line, background: `linear-gradient(90deg, ${color.accent}, rgba(86,214,150,0.35))` }} />
            {[0, 1, 2].map((index) => {
              const travel = (beat / 34 + index / 3) % 1;
              return (
                <div
                  key={index}
                  style={{
                    position: "absolute",
                    left: travel * WIRE - 7,
                    top: 23,
                    width: 14,
                    height: 14,
                    borderRadius: 14,
                    background: color.accent,
                    boxShadow: "0 0 22px 6px rgba(86,214,150,0.6)",
                    opacity: line >= 1 ? Math.sin(travel * Math.PI) : 0,
                  }}
                />
              );
            })}
            <div
              style={{
                position: "absolute",
                left: WIRE / 2 - 76,
                top: 6,
                width: 152,
                textAlign: "center",
                fontFamily: font.mono,
                fontSize: 23,
                color: color.accent,
                padding: "9px 0",
                borderRadius: 999,
                border: "1px solid rgba(86,214,150,0.45)",
                background: color.background,
                ...rise(beat, 54, 14, 10),
              }}
            >
              ssh :22
            </div>
          </div>
          <Node title="Your server" detail="nothing installed" style={rise(beat, 58, 18, 24)} />
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", justifyContent: "center", gap: 20, marginTop: 64, padding: "0 40px" }}>
          {facts.map((fact, index) => (
            <div
              key={fact}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 14,
                fontFamily: font.mono,
                fontSize: 28,
                color: color.foreground,
                padding: "15px 30px",
                borderRadius: 14,
                border: `1px solid ${color.line}`,
                background: color.surface,
                ...rise(beat, 74 + index * 7, 16, 20),
              }}
            >
              <span style={{ width: 12, height: 12, borderRadius: 12, background: color.accent, boxShadow: "0 0 12px rgba(86,214,150,0.9)" }} />
              {fact}
            </div>
          ))}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ───────────────────────────── 6. End card ───────────────────────────── */

function End() {
  const beat = useBeat();
  const { cy, portrait } = useCanvas();
  const arrive = pop(beat, 4, 12);
  return (
    <AbsoluteFill>
      <Backdrop glow={0.5 + 0.5 * progress(beat, 0, 40)} />
      {[4, 40, 76, 112, 148].map((from) => (
        <Ring key={from} beat={beat} from={from} length={80} size={1500} top={cy - 210} />
      ))}
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 14,
            fontFamily: font.mono,
            fontSize: 26,
            color: color.muted,
            padding: "10px 24px",
            borderRadius: 999,
            border: `1px solid ${color.line}`,
            background: color.surface,
            marginBottom: 44,
            ...rise(beat, 0, 16, 16),
          }}
        >
          <span style={{ width: 12, height: 12, borderRadius: 12, background: color.accent, boxShadow: "0 0 14px rgba(86,214,150,0.9)" }} />
          2:09 AM · all green
        </div>
        <div style={{ position: "relative", transform: `scale(${0.3 + 0.7 * arrive})`, opacity: Math.min(1, Math.max(0, arrive * 2)) }}>
          <div style={{ position: "absolute", inset: -80, borderRadius: "50%", background: "radial-gradient(closest-side, rgba(86,214,150,0.5), transparent)", opacity: 0.5 + 0.2 * Math.sin(beat / 9) }} />
          <div style={{ position: "relative" }}>
            <Mark size={164} />
            <Shine beat={beat} from={20} length={22} radius={37} />
          </div>
        </div>
        <div style={{ ...display, fontSize: portrait ? 132 : 128, marginTop: 52, textAlign: "center", padding: "0 50px" }}>
          <Words text="Fix it." beat={beat} from={14} style={{ color: color.muted }} />
          <Words text="Go back to sleep." beat={beat} from={24} style={{ color: color.foreground }} />
        </div>
        <div style={{ ...rise(beat, 48, 18, 24), marginTop: 54 }}>
          <div
            style={{
              position: "relative",
              fontFamily: font.mono,
              fontWeight: 500,
              fontSize: 46,
              color: "#04140b",
              background: "linear-gradient(180deg, #7cf0b4, #56d696)",
              padding: "22px 54px",
              borderRadius: 18,
              boxShadow: `0 0 ${50 + 20 * Math.sin(beat / 10)}px rgba(86,214,150,0.45)`,
            }}
          >
            rackside.cloud
            <Shine beat={beat} from={66} length={24} radius={18} />
          </div>
        </div>
        <div style={{ fontFamily: font.sans, fontSize: 30, color: color.muted, marginTop: 34, textAlign: "center", ...rise(beat, 60) }}>
          Rackside · Free and open source · macOS 15 or later
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ─────────────────────────────── Timeline ─────────────────────────────── */

const components: Record<string, React.FC> = { Alert, OldWay, Title, Demo, More, JustSSH, End };
const voices = require.context("./voice", false, /\.wav$/);
const sounds = require.context("./", false, /soundtrack.*\.wav$/);

export type Cut = keyof typeof timeline.cuts;
const films = {
  full: { voiceover: voiceoverFull, soundtrack: "./soundtrack.wav" },
  short: { voiceover: voiceoverShort, soundtrack: "./soundtrack-short.wav" },
};

export function framesIn(cut: Cut) {
  return Math.round((timeline.cuts[cut].reduce((sum, scene) => sum + scene.beats, 0) * FPS) / 30);
}

export function Launch({ sound, cut }: { sound: boolean; cut: Cut }) {
  const { voiceover, soundtrack } = films[cut];
  const lines = voiceover.lines as { id: string; at: number; seconds: number }[];

  /** The music steps back while someone is speaking. */
  const musicLevel = (time: number) => {
    let level = 1;
    for (const line of lines) {
      const into = interpolate(time, [line.at - 0.3, line.at], [1, 0.5], clamp);
      const outOf = interpolate(time, [line.at + line.seconds, line.at + line.seconds + 0.5], [0.5, 1], clamp);
      level = Math.min(level, time < line.at + line.seconds ? into : outOf);
    }
    return level;
  };

  let from = 0;
  return (
    <AbsoluteFill style={{ background: color.background }}>
      {timeline.cuts[cut].map((scene) => {
        const start = from;
        from += scene.beats;
        const Component = components[scene.name];
        return (
          <Scene key={scene.name} name={scene.name} from={start} beats={scene.beats} rate={scene.rate} skip={scene.skip}>
            <Component />
          </Scene>
        );
      })}
      {sound ? <Audio src={sounds(soundtrack)} volume={(frame) => musicLevel(frame / FPS)} /> : null}
      {sound
        ? lines.map((line) => (
            <Sequence key={line.id} name={`Voice: ${line.id}`} from={Math.round(line.at * FPS)}>
              <Audio src={voices(`./${line.id}.wav`)} volume={1.7} />
            </Sequence>
          ))
        : null}
    </AbsoluteFill>
  );
}
