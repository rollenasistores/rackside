import { interpolate } from "remotion";
import { clamp, font, progress, track } from "./theme";
import timeline from "./timeline.json";

/**
 * The Rackside window, drawn rather than recorded so that it can be driven
 * frame by frame: a runaway process is found and quit, the load falls, a
 * service is restarted and the journal shows it working again. The layout
 * follows the app's own screens (web/public/shots).
 */

export const WINDOW = { width: 1180, height: 760 };
const { phases, clicks, killed: KILLED, restarted: RESTARTED } = timeline.demo;

const ui = {
  window: "#2a2e30",
  content: "#24272a",
  card: "#2b2f32",
  stripe: "#2b2f32",
  line: "#1a1c1e",
  hairline: "rgba(255,255,255,0.09)",
  text: "#e6e7e7",
  second: "#9c9fa1",
  third: "#6e7274",
  green: "#56d696",
  orange: "#f0a55a",
  red: "#ff6b5e",
};

type Tab = "overview" | "processes" | "services" | "logs";

function tabAt(t: number): Tab {
  if (t < phases[1]) return "overview";
  if (t < phases[2]) return "processes";
  if (t < phases[3]) return "overview";
  if (t < phases[4]) return "services";
  return "logs";
}

/** Processor use: climbs before the film starts, falls when the process is quit. */
function cpuAt(t: number) {
  if (t < KILLED) {
    const ramp = interpolate(t, [-150, -96], [13, 96], clamp);
    return ramp + (t > -96 ? 1.8 * Math.sin(t / 5) + 1.1 * Math.sin(t / 2.3) : 0.8 * Math.sin(t / 7));
  }
  return 11 + 85 * Math.exp(-(t - KILLED) / 15) + 1.3 * Math.sin(t / 6);
}

function memoryAt(t: number) {
  return t < KILLED ? 71 + 0.4 * Math.sin(t / 9) : 38 + 33 * Math.exp(-(t - KILLED) / 20);
}

/** The app refreshes every few seconds, not every frame. */
const tick = (t: number) => Math.floor(t / 5) * 5;

/* ─────────────────────────────── Icons ─────────────────────────────── */

const icons: Record<string, React.ReactNode> = {
  Overview: (
    <>
      <circle cx="8" cy="8" r="6" />
      <path d="M8 8l2.6-2.6M8 3.4v1" />
    </>
  ),
  Processes: (
    <>
      <rect x="4" y="4" width="8" height="8" rx="1.5" />
      <path d="M6.5 2v2M9.5 2v2M6.5 12v2M9.5 12v2M2 6.5h2M2 9.5h2M12 6.5h2M12 9.5h2" />
    </>
  ),
  Services: (
    <>
      <circle cx="6.5" cy="6.5" r="3.6" strokeDasharray="2 1.2" />
      <circle cx="6.5" cy="6.5" r="1.2" />
      <circle cx="11.6" cy="11.6" r="2.4" strokeDasharray="1.6 1" />
    </>
  ),
  Logs: <path d="M2.5 4h11M2.5 8h7.5M2.5 12h9.5" />,
  Ports: (
    <>
      <circle cx="8" cy="8" r="6" />
      <ellipse cx="8" cy="8" rx="2.6" ry="6" />
      <path d="M2 8h12" />
    </>
  ),
  Docker: <path d="M8 2l5.4 3v6L8 14l-5.4-3V5zM2.6 5L8 8l5.4-3M8 8v6" />,
  Files: <path d="M2 4.5a1 1 0 0 1 1-1h3l1.4 1.5H13a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1z" />,
  "Cron Jobs": (
    <>
      <circle cx="8" cy="8" r="6" />
      <path d="M8 4.6V8l2.4 1.6" />
    </>
  ),
  Users: (
    <>
      <circle cx="6" cy="6" r="2.2" />
      <path d="M2 13c0-2.2 1.8-3.6 4-3.6s4 1.4 4 3.6" />
      <circle cx="11.4" cy="6.4" r="1.7" />
      <path d="M11.6 9.6c1.6.2 2.6 1.4 2.6 3" />
    </>
  ),
  Packages: (
    <>
      <rect x="2.5" y="3" width="11" height="3" rx="0.8" />
      <path d="M3.5 6v6.5h9V6M6.5 8.5h3" />
    </>
  ),
  Terminal: (
    <>
      <rect x="2" y="3.2" width="12" height="9.6" rx="1.6" />
      <path d="M4.6 6.4l1.8 1.5-1.8 1.5M7.6 9.6h2.6" />
    </>
  ),
};

function Icon({ name, colour, size = 16 }: { name: string; colour: string; size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 16 16" fill="none" stroke={colour} strokeWidth="1.15" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0 }}>
      {icons[name]}
    </svg>
  );
}

/* ───────────────────────────── Sidebars ───────────────────────────── */

const sections: [string, number][] = [
  ["Overview", 96],
  ["Processes", 126],
  ["Services", 156],
  ["Logs", 186],
  ["Ports", 216],
  ["Docker", 278],
  ["Files", 308],
  ["Cron Jobs", 338],
  ["Users", 368],
  ["Packages", 398],
  ["Terminal", 460],
];
const headings: [string, number][] = [
  ["MONITOR", 64],
  ["MANAGE", 246],
  ["ACCESS", 428],
];
const tabNames: Record<Tab, string> = { overview: "Overview", processes: "Processes", services: "Services", logs: "Logs" };

function Sidebars({ t }: { t: number }) {
  const cpu = Math.round(cpuAt(tick(t)));
  const active = tabNames[tabAt(t)];
  return (
    <>
      <div style={{ position: "absolute", left: 0, top: 0, width: 260, height: WINDOW.height, borderRight: `1px solid ${ui.line}` }}>
        <div style={{ position: "absolute", left: 20, top: 19, display: "flex", gap: 8 }}>
          {["#ff5f57", "#febc2e", "#28c840"].map((dot) => (
            <div key={dot} style={{ width: 12, height: 12, borderRadius: 12, background: dot }} />
          ))}
        </div>
        <div style={{ position: "absolute", left: 9, top: 53, width: 242, height: 26, borderRadius: 7, background: "rgba(255,255,255,0.06)", border: `1px solid ${ui.hairline}`, color: ui.third, fontSize: 13, lineHeight: "24px", paddingLeft: 28, boxSizing: "border-box" }}>
          Name, host, group or tag
        </div>
        <div style={{ position: "absolute", left: 14, top: 95, fontSize: 11, fontWeight: 600, color: ui.third }}>Production</div>
        <div style={{ position: "absolute", left: 10, top: 112, width: 240, height: 60, borderRadius: 8, background: "rgba(255,255,255,0.09)" }}>
          <div style={{ position: "absolute", left: 6, top: 24, width: 8, height: 8, borderRadius: 8, background: "#5fd35f" }} />
          <div style={{ position: "absolute", left: 24, top: 6, fontSize: 13, fontWeight: 600, color: ui.text }}>web-01</div>
          <div style={{ position: "absolute", left: 24, top: 24, fontSize: 11, color: ui.second }}>deploy@203.0.113.10</div>
          <div style={{ position: "absolute", left: 24, top: 39, fontSize: 11, color: ui.third }}>nginx · laravel</div>
          <div style={{ position: "absolute", right: 7, top: 19, fontSize: 11, color: cpu > 80 ? ui.red : ui.second, fontVariantNumeric: "tabular-nums" }}>{cpu}%</div>
          <div style={{ position: "absolute", right: 6, top: 37, width: 34, height: 3, borderRadius: 3, background: "rgba(255,255,255,0.14)" }}>
            <div style={{ width: `${cpu}%`, height: "100%", borderRadius: 3, background: cpu > 80 ? ui.red : ui.green }} />
          </div>
        </div>
        <div style={{ position: "absolute", left: 10, top: 180, width: 240, height: 60, borderRadius: 8 }}>
          <div style={{ position: "absolute", left: 6, top: 24, width: 8, height: 8, borderRadius: 8, background: "#5fd35f" }} />
          <div style={{ position: "absolute", left: 24, top: 6, fontSize: 13, fontWeight: 600, color: ui.text }}>db-01</div>
          <div style={{ position: "absolute", left: 24, top: 24, fontSize: 11, color: ui.second }}>deploy@203.0.113.11</div>
          <div style={{ position: "absolute", left: 24, top: 39, fontSize: 11, color: ui.third }}>mysql</div>
          <div style={{ position: "absolute", right: 7, top: 19, fontSize: 11, color: ui.second }}>6%</div>
          <div style={{ position: "absolute", right: 6, top: 37, width: 34, height: 3, borderRadius: 3, background: "rgba(255,255,255,0.14)" }}>
            <div style={{ width: "6%", height: "100%", borderRadius: 3, background: ui.green }} />
          </div>
        </div>
      </div>
      <div style={{ position: "absolute", left: 261, top: 52, width: 176, height: WINDOW.height - 52, borderRight: `1px solid ${ui.line}` }} />
      {headings.map(([label, y]) => (
        <div key={label} style={{ position: "absolute", left: 279, top: y, fontSize: 10.5, fontWeight: 600, letterSpacing: "0.06em", color: ui.third }}>
          {label}
        </div>
      ))}
      {sections.map(([label, y]) => {
        const on = label === active;
        return (
          <div
            key={label}
            style={{
              position: "absolute",
              left: 269,
              top: y - 14,
              width: 160,
              height: 28,
              borderRadius: 7,
              background: on ? "rgba(86,214,150,0.2)" : "transparent",
              display: "flex",
              alignItems: "center",
              gap: 10,
              paddingLeft: 11,
              boxSizing: "border-box",
              fontSize: 13.5,
              fontWeight: on ? 600 : 400,
              color: ui.text,
            }}
          >
            <Icon name={label} colour={on ? ui.green : ui.second} />
            {label}
          </div>
        );
      })}
    </>
  );
}

/* ───────────────────────────── Toolbar ───────────────────────────── */

function Pill({ left, width, children, strong }: { left: number; width: number; children?: React.ReactNode; strong?: boolean }) {
  return (
    <div
      style={{
        position: "absolute",
        left,
        top: 12,
        width,
        height: 28,
        borderRadius: 7,
        border: `1px solid ${ui.hairline}`,
        background: strong ? "rgba(255,255,255,0.1)" : "rgba(255,255,255,0.03)",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        fontSize: 13,
        color: strong ? ui.text : ui.second,
        boxSizing: "border-box",
      }}
    >
      {children}
    </div>
  );
}

function Toolbar({ t }: { t: number }) {
  const tab = tabAt(t);
  const selected = t >= clicks.row && t < KILLED + 6;
  return (
    <div style={{ position: "absolute", left: 261, top: 0, right: 0, height: 52, borderBottom: `1px solid ${ui.line}` }}>
      <div style={{ position: "absolute", left: 12, top: 9, fontSize: 14, fontWeight: 700, color: ui.text }}>web-01</div>
      <div style={{ position: "absolute", left: 12, top: 28, fontSize: 11, color: ui.second }}>deploy@203.0.113.10</div>
      {tab === "overview" ? <Pill left={801} width={106}>Disconnect</Pill> : null}
      {tab === "processes" ? (
        <>
          <Pill left={430} width={106}>Disconnect</Pill>
          <div
            style={{
              position: "absolute",
              left: 544,
              top: 12,
              width: 28,
              height: 28,
              borderRadius: 7,
              background: selected ? "rgba(255,107,94,0.16)" : "transparent",
              color: selected ? ui.red : ui.third,
              fontSize: 17,
              lineHeight: "27px",
              textAlign: "center",
            }}
          >
            ⊗
          </div>
          <Pill left={582} width={325}>
            <span style={{ width: "100%", paddingLeft: 12, color: ui.third }}>Command, user or PID</span>
          </Pill>
        </>
      ) : null}
      {tab === "services" ? (
        <>
          <Pill left={308} width={106}>Disconnect</Pill>
          <Pill left={422} width={200}>
            <span style={{ flex: 1, textAlign: "center", color: ui.text }}>All</span>
            <span style={{ flex: 1.2, textAlign: "center" }}>Running</span>
            <span style={{ flex: 1, textAlign: "center" }}>Failed</span>
          </Pill>
          <Pill left={630} width={38} strong={t >= clicks.service}>
            ···
          </Pill>
          <Pill left={688} width={219}>
            <span style={{ width: "100%", paddingLeft: 12, color: ui.third }}>Service name</span>
          </Pill>
        </>
      ) : null}
      {tab === "logs" ? (
        <>
          <Pill left={308} width={106}>Disconnect</Pill>
          <Pill left={422} width={120}>System journal</Pill>
          <Pill left={550} width={150}>All levels</Pill>
          <Pill left={708} width={30} strong>
            ❙❙
          </Pill>
          <Pill left={748} width={159}>
            <span style={{ width: "100%", paddingLeft: 12, color: ui.third }}>Filter</span>
          </Pill>
        </>
      ) : null}
    </div>
  );
}

/* ───────────────────────────── Overview ───────────────────────────── */

function Chart({ values, colour, width, height }: { values: number[]; colour: string; width: number; height: number }) {
  const left = 34;
  const step = (width - left) / (values.length - 1);
  const points = values.map((value, index) => `${left + index * step},${height - (Math.max(0, Math.min(100, value)) / 100) * height}`);
  return (
    <svg width={width} height={height + 8} viewBox={`0 -4 ${width} ${height + 8}`} style={{ display: "block", overflow: "visible" }}>
      {[0, 50, 100].map((mark) => (
        <g key={mark}>
          <line x1={left} x2={width} y1={height - (mark / 100) * height} y2={height - (mark / 100) * height} stroke="rgba(255,255,255,0.1)" strokeWidth="1" />
          <text x={left - 6} y={height - (mark / 100) * height + 3.5} textAnchor="end" fontSize="10.5" fill={ui.second} fontFamily={font.sans}>
            {mark}%
          </text>
        </g>
      ))}
      <polygon points={`${left},${height} ${points.join(" ")} ${width},${height}`} fill={colour} opacity="0.22" />
      <polyline points={points.join(" ")} fill="none" stroke={colour} strokeWidth="1.6" strokeLinejoin="round" />
    </svg>
  );
}

function Card({ title, icon, children, style }: { title: string; icon: string; children: React.ReactNode; style?: React.CSSProperties }) {
  return (
    <div style={{ borderRadius: 13, border: `1px solid ${ui.hairline}`, background: ui.card, padding: "14px 16px", boxSizing: "border-box", ...style }}>
      <div style={{ display: "flex", alignItems: "center", gap: 9, fontSize: 13.5, fontWeight: 600, color: ui.text }}>
        <Icon name={icon} colour={ui.text} />
        {title}
      </div>
      {children}
    </div>
  );
}

const history = (t: number, at: (time: number) => number) => Array.from({ length: 72 }, (_, index) => at(t - (71 - index) * 3));

function Overview({ t }: { t: number }) {
  const now = tick(t);
  const cpu = Math.round(cpuAt(now));
  const memory = Math.round(memoryAt(now));
  const hot = cpu > 80;
  const load = (cpuAt(now) / 100) * 8.2;
  const big: React.CSSProperties = { fontSize: 31, fontWeight: 600, letterSpacing: "-0.02em", fontVariantNumeric: "tabular-nums" };
  const facts: [string, string][] = [
    ["System", "Ubuntu 24.04.5 LTS"],
    ["Kernel", "6.8.0-51-generic"],
    ["Uptime", "41d 6h"],
    ["Load average", `${load.toFixed(2)}   ${(load * 0.86).toFixed(2)}   ${(load * 0.6 + 0.4).toFixed(2)}`],
    ["Swap", "140 MB of 2.0 GB"],
    ["Address", "deploy@203.0.113.10"],
  ];
  return (
    <div style={{ position: "absolute", left: 437, top: 52, right: 0, bottom: 0, padding: "20px 21px", boxSizing: "border-box" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 9, fontSize: 18, fontWeight: 700, color: ui.text }}>
        <span style={{ width: 9, height: 9, borderRadius: 9, background: "#5fd35f" }} />
        web-01
      </div>
      <div style={{ display: "flex", gap: 7, marginTop: 10 }}>
        {["Ubuntu 24.04.5 LTS", "Up 41d 6h", "4 cores", "7.8 GB"].map((chip) => (
          <span key={chip} style={{ fontSize: 11, color: ui.second, background: "rgba(255,255,255,0.07)", borderRadius: 99, padding: "3px 10px" }}>
            {chip}
          </span>
        ))}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 15, marginTop: 17 }}>
        <Card title="CPU" icon="Processes" style={{ height: 236 }}>
          <div style={{ display: "flex", alignItems: "baseline", gap: 11, marginTop: 8 }}>
            <span style={{ ...big, color: hot ? ui.red : ui.text }}>{cpu}%</span>
            <span style={{ fontSize: 12, color: ui.second, fontVariantNumeric: "tabular-nums" }}>load {facts[3][1]}</span>
          </div>
          <div style={{ height: 5, borderRadius: 5, background: "rgba(255,255,255,0.1)", marginTop: 8 }}>
            <div style={{ width: `${cpuAt(now)}%`, height: "100%", borderRadius: 5, background: hot ? ui.red : ui.green }} />
          </div>
          <div style={{ marginTop: 14 }}>
            <Chart values={history(t, cpuAt)} colour={hot ? ui.red : ui.green} width={310} height={112} />
          </div>
        </Card>
        <Card title="Memory" icon="Packages" style={{ height: 236 }}>
          <div style={{ display: "flex", alignItems: "baseline", gap: 11, marginTop: 8 }}>
            <span style={{ ...big, color: ui.text }}>{memory}%</span>
            <span style={{ fontSize: 12, color: ui.second }}>{((memory / 100) * 7.8).toFixed(1)} GB of 7.8 GB</span>
          </div>
          <div style={{ height: 5, borderRadius: 5, background: "rgba(255,255,255,0.1)", marginTop: 8 }}>
            <div style={{ width: `${memory}%`, height: "100%", borderRadius: 5, background: ui.green }} />
          </div>
          <div style={{ marginTop: 14 }}>
            <Chart values={history(t, memoryAt)} colour={ui.green} width={310} height={112} />
          </div>
        </Card>
        <Card title="Network" icon="Ports" style={{ height: 222 }}>
          <div style={{ display: "flex", alignItems: "baseline", gap: 11, marginTop: 8 }}>
            <span style={{ ...big, color: ui.text }}>↓ {(1.2 + 0.3 * Math.sin(now / 11)).toFixed(1)} MB/s</span>
            <span style={{ fontSize: 12, color: ui.second }}>↑ {Math.round(340 + 60 * Math.sin(now / 7))} KB/s</span>
          </div>
          <div style={{ marginTop: 18, position: "relative" }}>
            <Chart values={history(t, (time) => 38 + 16 * Math.sin(time / 9) + 9 * Math.sin(time / 3.1))} colour={ui.green} width={310} height={104} />
            <div style={{ position: "absolute", inset: 0 }}>
              <Chart values={history(t, (time) => 14 + 7 * Math.sin(time / 6 + 2) + 4 * Math.sin(time / 2.2))} colour={ui.orange} width={310} height={104} />
            </div>
          </div>
        </Card>
        <Card title="System" icon="Overview" style={{ height: 222 }}>
          <div style={{ marginTop: 6 }}>
            {facts.map(([label, value], index) => (
              <div key={label} style={{ display: "flex", justifyContent: "space-between", fontSize: 12.5, padding: "7px 0", borderTop: index ? `1px solid ${ui.hairline}` : "none" }}>
                <span style={{ color: ui.second }}>{label}</span>
                <span style={{ color: ui.text, fontVariantNumeric: "tabular-nums", whiteSpace: "pre" }}>{value}</span>
              </div>
            ))}
          </div>
        </Card>
      </div>
      <Card title="Disks" icon="Files" style={{ marginTop: 15, height: 96 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: 12.5, marginTop: 10, color: ui.second }}>
          <span>
            <b style={{ color: ui.text }}>/</b>&nbsp;&nbsp; ext4
          </span>
          <span>
            19 GB free of 80 GB &nbsp; <span style={{ color: ui.green }}>77%</span>
          </span>
        </div>
        <div style={{ height: 5, borderRadius: 5, background: "rgba(255,255,255,0.1)", marginTop: 8 }}>
          <div style={{ width: "77%", height: "100%", borderRadius: 5, background: ui.green }} />
        </div>
      </Card>
    </div>
  );
}

/* ───────────────────────────── Tables ───────────────────────────── */

function Table({ columns, children }: { columns: [string, number][]; children: React.ReactNode }) {
  return (
    <div style={{ position: "absolute", left: 437, top: 52, right: 0, bottom: 0, overflow: "hidden" }}>
      <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: 27, borderBottom: `1px solid ${ui.line}` }}>
        {columns.map(([label, x], index) => (
          <div key={label} style={{ position: "absolute", left: x, top: 6, fontSize: 11.5, fontWeight: 600, color: ui.text, paddingLeft: index ? 10 : 0, borderLeft: index ? `1px solid ${ui.hairline}` : "none" }}>
            {label}
          </div>
        ))}
      </div>
      <div style={{ position: "absolute", left: 10, right: 10, top: 33 }}>{children}</div>
    </div>
  );
}

const cell = (x: number, extra?: React.CSSProperties): React.CSSProperties => ({ position: "absolute", left: x - 10, top: 0, lineHeight: "24px", fontSize: 13, whiteSpace: "nowrap", ...extra });

const processes = [
  { pid: 2291, name: "php", user: "www-data", cpu: 94.2, memory: "2.9 GB  (37.1%)", command: "php artisan queue:work --tries=0" },
  { pid: 812, name: "mysqld", user: "mysql", cpu: 3.1, memory: "742 MB  (9.4%)", command: "/usr/sbin/mysqld" },
  { pid: 1105, name: "nginx", user: "www-data", cpu: 0.9, memory: "38 MB  (0.5%)", command: "nginx: worker process" },
  { pid: 640, name: "redis-server", user: "redis", cpu: 0.6, memory: "21 MB  (0.3%)", command: "/usr/bin/redis-server 127.0.0.1:6379" },
  { pid: 1104, name: "nginx", user: "root", cpu: 0.4, memory: "12 MB  (0.2%)", command: "nginx: master process" },
  { pid: 3535, name: "sshd", user: "root", cpu: 0.0, memory: "7.7 MB  (0.1%)", command: "sshd: deploy@notty" },
  { pid: 1, name: "systemd", user: "root", cpu: 0.0, memory: "5.6 MB  (0.1%)", command: "/sbin/init" },
  { pid: 605, name: "cron", user: "root", cpu: 0.0, memory: "452 KB  (0.0%)", command: "/usr/sbin/cron -f" },
];

function Processes({ t }: { t: number }) {
  const selected = t >= clicks.row;
  const gone = progress(t, KILLED, 14);
  const asking = t > clicks.quit && t < clicks.confirm + 3;
  return (
    <>
    <Table columns={[["PID", 18], ["Name", 102], ["User", 272], ["CPU  ⌄", 382], ["Memory", 466], ["Command", 626]]}>
      {processes.map((row, index) => {
        const first = index === 0;
        const jitter = first ? 1.6 * Math.sin(tick(t) / 4) : row.cpu ? 0.3 * Math.sin(tick(t) / 5 + index) : 0;
        const shown = first ? index : index - (gone >= 1 ? 1 : 0);
        return (
          <div
            key={row.pid}
            style={{
              position: "relative",
              height: first ? 24 * (1 - gone) : 24,
              opacity: first ? 1 - gone : 1,
              overflow: "hidden",
              borderRadius: 5,
              background: first && selected ? "rgba(86,214,150,0.3)" : shown % 2 ? ui.stripe : "transparent",
              color: ui.text,
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <span style={cell(18)}>{row.pid}</span>
            <span style={cell(102)}>{row.name}</span>
            <span style={cell(272)}>{row.user}</span>
            <span style={cell(382, { color: first ? ui.red : ui.text, fontWeight: first ? 600 : 400 })}>{Math.max(0, row.cpu + jitter).toFixed(1)}%</span>
            <span style={cell(466)}>{row.memory}</span>
            <span style={cell(626, { color: ui.second, fontFamily: font.mono, fontSize: 11.5 })}>{row.command}</span>
          </div>
        );
      })}
      {Array.from({ length: 22 }, (_, index) => (
        <div key={index} style={{ height: 24, borderRadius: 5, background: index % 2 ? ui.stripe : "transparent" }} />
      ))}
    </Table>
    {asking ? (
      <div
        style={{
          position: "absolute",
          left: 678,
          top: 112,
          width: 260,
          padding: "20px 16px 16px",
          boxSizing: "border-box",
          borderRadius: 14,
          background: "rgba(46,50,53,0.98)",
          border: "1px solid rgba(255,255,255,0.16)",
          boxShadow: "0 24px 60px rgba(0,0,0,0.6)",
          textAlign: "center",
          opacity: progress(t, clicks.quit + 1, 5),
          transform: `scale(${0.94 + 0.06 * progress(t, clicks.quit + 1, 6)})`,
        }}
      >
        <div style={{ fontSize: 13, fontWeight: 700, color: ui.text }}>Quit php (PID 2291)?</div>
        <div style={{ fontSize: 11, lineHeight: 1.35, color: ui.second, marginTop: 6 }}>SIGTERM asks the process to shut down cleanly.</div>
        <div style={{ height: 28, lineHeight: "28px", borderRadius: 7, marginTop: 14, fontSize: 13, color: ui.red, background: t >= clicks.confirm - 8 ? "rgba(255,107,94,0.3)" : "rgba(255,255,255,0.1)" }}>Quit</div>
        <div style={{ height: 28, lineHeight: "28px", borderRadius: 7, marginTop: 7, fontSize: 13, color: ui.text, background: "rgba(255,255,255,0.1)" }}>Cancel</div>
      </div>
    ) : null}
    </>
  );
}

const services: [string, string, string, string][] = [
  ["cron", "running", "enabled", "Regular background program processing"],
  ["docker", "running", "enabled", "Docker Application Container Engine"],
  ["fail2ban", "running", "enabled", "Fail2Ban Service"],
  ["mysql", "running", "enabled", "MySQL Community Server"],
  ["nginx", "running", "enabled", "A high performance web server"],
  ["php8.3-fpm", "running", "enabled", "The PHP 8.3 FastCGI Process Manager"],
  ["queue-worker", "failed", "enabled", "Laravel queue worker"],
  ["redis-server", "running", "enabled", "Advanced key-value store"],
  ["ssh", "running", "enabled", "OpenBSD Secure Shell server"],
  ["systemd-journald", "running", "static", "Journal Service"],
  ["systemd-logind", "running", "static", "User Login Management"],
  ["ufw", "exited", "enabled", "Uncomplicated firewall"],
  ["unattended-upgrades", "running", "enabled", "Unattended Upgrades Shutdown"],
];
/** What the Actions menu offers for a service that is not running. */
const menu = ["Start", "", "Don't Start at Boot", "Show Logs"];

function Services({ t }: { t: number }) {
  const selected = t >= clicks.service;
  const open = t >= clicks.actions && t < clicks.start + 3;
  const hover = t >= clicks.start - 8;
  const working = t >= clicks.start && t < RESTARTED;
  const back = t >= RESTARTED;
  const flash = back ? 1 - progress(t, RESTARTED, 26) : 0;
  return (
    <>
      <Table columns={[["Service", 18], ["State", 300], ["At boot", 465], ["Description", 600]]}>
        {services.map(([name, was, boot, description], index) => {
          const target = name === "queue-worker";
          const state = target ? (back ? "running" : working ? "activating…" : "failed") : was;
          const dot = state === "running" ? "#5fd35f" : state === "failed" ? ui.red : state === "activating…" ? ui.orange : ui.third;
          return (
            <div
              key={name}
              style={{
                position: "relative",
                height: 24,
                borderRadius: 5,
                background: target && selected ? `rgba(86,214,150,${0.3 + 0.35 * flash})` : index % 2 ? ui.stripe : "transparent",
                color: ui.text,
              }}
            >
              <span style={{ position: "absolute", left: 9, top: 8, width: 8, height: 8, borderRadius: 8, background: dot, boxShadow: target && back ? `0 0 ${12 * flash}px #5fd35f` : undefined }} />
              <span style={cell(34)}>{name}</span>
              <span style={cell(300, { color: state === "failed" ? ui.red : state === "activating…" ? ui.orange : ui.text, fontWeight: target ? 600 : 400 })}>{state}</span>
              <span style={cell(465)}>{boot}</span>
              <span style={cell(600, { color: ui.second })}>{description}</span>
            </div>
          );
        })}
        {Array.from({ length: 16 }, (_, index) => (
          <div key={index} style={{ height: 24, borderRadius: 5, background: (index + services.length) % 2 ? ui.stripe : "transparent" }} />
        ))}
      </Table>
      {open ? (
        <div
          style={{
            position: "absolute",
            left: 880,
            top: 44,
            width: 178,
            padding: 5,
            borderRadius: 9,
            background: "rgba(48,52,55,0.98)",
            border: `1px solid rgba(255,255,255,0.16)`,
            boxShadow: "0 18px 40px rgba(0,0,0,0.55)",
            opacity: progress(t, clicks.actions, 5),
          }}
        >
          {menu.map((item, index) =>
            item ? (
              <div
                key={index}
                style={{ height: 24, lineHeight: "24px", borderRadius: 5, padding: "0 10px", fontSize: 13, color: ui.text, background: item === "Start" && hover ? "#2f9d68" : "transparent" }}
              >
                {item}
              </div>
            ) : (
              <div key={index} style={{ height: 1, margin: "5px 8px", background: ui.hairline }} />
            ),
          )}
        </div>
      ) : null}
    </>
  );
}

const journal: [string, string, string][] = [
  ["02:07:12", "queue-worker", "Processing: App\\Jobs\\RebuildSearchIndex"],
  ["02:07:12", "queue-worker", "Processing: App\\Jobs\\RebuildSearchIndex"],
  ["02:07:13", "queue-worker", "Processing: App\\Jobs\\RebuildSearchIndex"],
  ["02:07:40", "kernel", "php invoked oom-killer: gfp_mask=0x140cca, order=0"],
  ["02:08:21", "sshd", "Accepted publickey for deploy from 198.51.100.24 port 53526 ssh2"],
  ["02:08:21", "sshd", "pam_unix(sshd:session): session opened for user deploy(uid=1001)"],
  ["02:08:33", "systemd", "queue-worker.service: Main process exited, code=killed, status=15/TERM"],
  ["02:08:33", "systemd", "queue-worker.service: Failed with result 'signal'."],
  ["02:08:47", "systemd", "Starting queue-worker.service - Laravel queue worker..."],
  ["02:08:47", "systemd", "Started queue-worker.service - Laravel queue worker."],
  ["02:08:48", "queue-worker", "Processing: App\\Jobs\\SendInvoice"],
  ["02:08:48", "queue-worker", "Processed:  App\\Jobs\\SendInvoice  41 ms"],
  ["02:08:48", "queue-worker", "Processing: App\\Jobs\\SendWelcomeEmail"],
  ["02:08:49", "queue-worker", "Processed:  App\\Jobs\\SendWelcomeEmail  118 ms"],
  ["02:08:49", "nginx", "200 GET /dashboard  12 ms"],
  ["02:08:49", "queue-worker", "Processing: App\\Jobs\\GenerateReport"],
  ["02:08:50", "queue-worker", "Processed:  App\\Jobs\\GenerateReport  364 ms"],
  ["02:08:50", "nginx", "200 GET /api/orders  9 ms"],
  ["02:08:51", "queue-worker", "Processing: App\\Jobs\\SyncInventory"],
  ["02:08:51", "queue-worker", "Processed:  App\\Jobs\\SyncInventory  87 ms"],
  ["02:08:52", "nginx", "200 POST /api/checkout  31 ms"],
  ["02:08:52", "queue-worker", "Processing: App\\Jobs\\SendReceipt"],
  ["02:08:52", "queue-worker", "Processed:  App\\Jobs\\SendReceipt  52 ms"],
  ["02:08:53", "nginx", "200 GET /  6 ms"],
  ["02:08:53", "queue-worker", "Processed:  App\\Jobs\\ResizeImage  203 ms"],
  ["02:08:54", "nginx", "200 GET /api/health  2 ms"],
];

function Logs({ t }: { t: number }) {
  const since = t - phases[4];
  const shown = Math.min(journal.length, 10 + Math.floor(since / 5.5));
  return (
    <div style={{ position: "absolute", left: 437, top: 52, right: 0, bottom: 0, background: "#1f2123", overflow: "hidden", display: "flex", flexDirection: "column", justifyContent: "flex-end", padding: "0 0 14px" }}>
      {journal.slice(0, shown).map(([time, unit, message], index) => {
        const fresh = index === shown - 1 ? 1 - progress(since, (index - 10) * 5.5, 8) : 0;
        const good = message.startsWith("Processed") || message.startsWith("200") || message.startsWith("Started");
        const bad = message.includes("oom-killer") || message.includes("Failed") || message.includes("code=killed");
        return (
          <div key={index} style={{ position: "relative", height: 21, flexShrink: 0, fontFamily: font.mono, fontSize: 12, lineHeight: "21px", whiteSpace: "pre", background: `rgba(86,214,150,${0.16 * fresh})` }}>
            <span style={{ position: "absolute", left: 12, color: ui.second }}>Dec 9 {time}</span>
            <span style={{ position: "absolute", left: 150, color: ui.second }}>{unit}</span>
            <span style={{ position: "absolute", left: 268, color: bad ? ui.red : good ? "#8fe3b8" : ui.text }}>{message}</span>
          </div>
        );
      })}
    </div>
  );
}

/* ───────────────────────────── Pointer ───────────────────────────── */

const path = [
  [0, 780, 430],
  [72, 780, 430],
  [102, 345, 128],
  [114, 345, 128],
  [150, 700, 99],
  [164, 700, 99],
  [188, 819, 27],
  [196, 819, 27],
  [207, 808, 208],
  [218, 808, 208],
  [280, 345, 98],
  [292, 345, 98],
  [332, 820, 360],
  [364, 820, 360],
  [390, 345, 158],
  [400, 345, 158],
  [431, 640, 243],
  [442, 640, 243],
  [462, 910, 27],
  [470, 910, 27],
  [484, 930, 62],
  [494, 930, 62],
  [516, 345, 188],
  [526, 345, 188],
  [566, 930, 560],
  [630, 930, 560],
];

function Pointer({ t }: { t: number }) {
  const [x, y] = track(t, path);
  const moments = Object.values(clicks);
  const press = moments.reduce((most, click) => Math.max(most, t >= click - 3 && t < click + 5 ? 1 - Math.abs(t - click) / 5 : 0), 0);
  return (
    <>
      {moments.map((click) => {
        if (t < click || t > click + 14) return null;
        const [cx, cy] = track(click, path);
        const p = (t - click) / 14;
        const d = 10 + p * 46;
        return <div key={click} style={{ position: "absolute", left: cx - d / 2, top: cy - d / 2, width: d, height: d, borderRadius: d, border: `2px solid ${ui.green}`, opacity: 1 - p }} />;
      })}
      <svg width="22" height="22" viewBox="0 0 22 22" style={{ position: "absolute", left: x - 3, top: y - 2, transform: `scale(${1 - 0.18 * press})`, transformOrigin: "3px 2px", filter: "drop-shadow(0 2px 3px rgba(0,0,0,0.6))" }}>
        <path d="M3 2l0 15 4.2-3.6 2.7 6 2.4-1.1-2.7-5.9 5.4-.4z" fill="#fff" stroke="#111" strokeWidth="1.1" strokeLinejoin="round" />
      </svg>
    </>
  );
}

/* ───────────────────────────── The window ───────────────────────────── */

export function AppWindow({ t }: { t: number }) {
  const tab = tabAt(t);
  return (
    <div
      style={{
        position: "relative",
        width: WINDOW.width,
        height: WINDOW.height,
        borderRadius: 12,
        overflow: "hidden",
        background: ui.window,
        fontFamily: font.sans,
        boxShadow: "0 0 0 1px rgba(255,255,255,0.16), 0 50px 110px rgba(0,0,0,0.75), 0 0 140px rgba(86,214,150,0.12)",
      }}
    >
      <div style={{ position: "absolute", left: 437, top: 52, right: 0, bottom: 0, background: ui.content }} />
      <Sidebars t={t} />
      <Toolbar t={t} />
      {tab === "overview" ? <Overview t={t} /> : null}
      {tab === "processes" ? <Processes t={t} /> : null}
      {tab === "services" ? <Services t={t} /> : null}
      {tab === "logs" ? <Logs t={t} /> : null}
      <Pointer t={t} />
    </div>
  );
}
