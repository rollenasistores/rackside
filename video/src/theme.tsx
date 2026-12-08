import { loadFont as loadDisplay } from "@remotion/google-fonts/BricolageGrotesque";
import { loadFont as loadSans } from "@remotion/google-fonts/Geist";
import { loadFont as loadMono } from "@remotion/google-fonts/GeistMono";
import { createContext, useContext } from "react";
import { AbsoluteFill, Easing, Sequence, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";

/** Rendered at 60 frames a second; every scene is written in beats, 30 to the second. */
export const FPS = 60;
const PER_BEAT = FPS / 30;

/** A scene can be entered part of the way in and played faster; the short cut does both. */
const Clock = createContext({ rate: 1, skip: 0 });

export function useBeat() {
  const { rate, skip } = useContext(Clock);
  return (useCurrentFrame() / PER_BEAT) * rate + skip;
}

/** A Sequence placed in beats. */
export function Scene({ from, beats, name, rate = 1, skip = 0, children }: { from: number; beats: number; name?: string; rate?: number; skip?: number; children: React.ReactNode }) {
  return (
    <Sequence name={name} from={Math.round(from * PER_BEAT)} durationInFrames={Math.round(beats * PER_BEAT)} premountFor={FPS}>
      <Clock.Provider value={{ rate, skip }}>{children}</Clock.Provider>
    </Sequence>
  );
}

/** The frame being drawn: 1920 × 1080, or 1080 × 1920 for the vertical films. */
export function useCanvas() {
  const { width, height } = useVideoConfig();
  return { W: width, H: height, cx: width / 2, cy: height / 2, portrait: height > width };
}

/** The website's palette. */
export const color = {
  background: "#090b0a",
  surface: "#0f1311",
  raised: "#161b18",
  foreground: "#eef0ea",
  muted: "#9ca59e",
  faint: "#68716b",
  line: "#1e2521",
  accent: "#56d696",
};

export const font = {
  display: loadDisplay("normal", { weights: ["700"], subsets: ["latin"] }).fontFamily,
  sans: loadSans("normal", { weights: ["400", "500", "600"], subsets: ["latin"] }).fontFamily,
  mono: loadMono("normal", { weights: ["400", "500"], subsets: ["latin"] }).fontFamily,
};

export const display: React.CSSProperties = { fontFamily: font.display, fontWeight: 700, letterSpacing: "-0.035em", lineHeight: 1.04 };

export const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
export const ease = Easing.bezier(0.2, 0.7, 0.2, 1);
const easeIn = Easing.bezier(0.6, 0, 0.9, 0.4);

/** 0 to 1 between two beats, eased out. */
export function progress(beat: number, from: number, length = 18) {
  return interpolate(beat, [from, from + length], [0, 1], { ...clamp, easing: ease });
}

/** 0 to 1 between two beats, accelerating: for things that leave. */
export function leave(beat: number, from: number, length = 12) {
  return interpolate(beat, [from, from + length], [0, 1], { ...clamp, easing: easeIn });
}

export function pop(beat: number, from = 0, damping = 13) {
  return spring({ frame: beat - from, fps: 30, config: { damping, stiffness: 120 } });
}

const inOut = Easing.inOut(Easing.cubic);

/** Several values that move together through keyframes: rows of [beat, value, value, ...]. */
export function track(beat: number, frames: number[][]) {
  const beats = frames.map((frame) => frame[0]);
  return frames[0].slice(1).map((_, index) =>
    interpolate(beat, beats, frames.map((frame) => frame[index + 1]), { ...clamp, easing: inOut }),
  );
}

/** Arrive out of a blur while rising. */
export function rise(beat: number, from: number, length = 18, distance = 30): React.CSSProperties {
  const p = progress(beat, from, length);
  return { opacity: p, transform: `translateY(${(1 - p) * distance}px)`, filter: p < 1 ? `blur(${(1 - p) * 10}px)` : undefined };
}

/** As much of `text` as has been typed by this beat. */
export function typed(text: string, beat: number, from: number, perBeat = 1.6) {
  const count = Math.floor(interpolate(beat, [from, from + text.length / perBeat], [0, text.length], clamp));
  return text.slice(0, count);
}

/** A line that arrives one word at a time. */
export function Words({ text, beat, from, gap = 3, style }: { text: string; beat: number; from: number; gap?: number; style?: React.CSSProperties }) {
  return (
    <span style={style}>
      {text.split(" ").map((word, index) => (
        <span key={index} style={{ display: "inline-block", whiteSpace: "pre", ...rise(beat, from + index * gap, 16, 36) }}>
          {word}
          {" "}
        </span>
      ))}
    </span>
  );
}

/** The grid, two slow lights and a vignette that sit behind every scene. */
export function Backdrop({ glow = 0.5 }: { glow?: number }) {
  const beat = useBeat();
  const { W, H } = useCanvas();
  const drift = (beat * 0.35) % 64;
  return (
    <AbsoluteFill style={{ background: color.background }}>
      <AbsoluteFill
        style={{
          backgroundImage: `linear-gradient(${color.line} 1px, transparent 1px), linear-gradient(90deg, ${color.line} 1px, transparent 1px)`,
          backgroundSize: "64px 64px",
          backgroundPosition: `${drift}px ${drift}px`,
          opacity: 0.6,
          maskImage: "radial-gradient(ellipse 75% 70% at 50% 40%, black 20%, transparent 100%)",
        }}
      />
      <div
        style={{
          position: "absolute",
          width: 1300,
          height: 760,
          left: W / 2 - 650 + Math.sin(beat / 70) * 220,
          top: -430 + Math.cos(beat / 90) * 60,
          borderRadius: "50%",
          background: "radial-gradient(closest-side, rgba(86,214,150,0.34), transparent)",
          opacity: glow,
        }}
      />
      <div
        style={{
          position: "absolute",
          width: 900,
          height: 900,
          left: W * 0.65 + Math.cos(beat / 80) * 160,
          top: H * 0.48 + Math.sin(beat / 60) * 90,
          borderRadius: "50%",
          background: "radial-gradient(closest-side, rgba(47,184,120,0.13), transparent)",
          opacity: glow,
        }}
      />
      <AbsoluteFill style={{ background: "radial-gradient(ellipse 80% 80% at 50% 50%, transparent 55%, rgba(0,0,0,0.55) 100%)" }} />
    </AbsoluteFill>
  );
}

/** A ring that grows from the middle of the frame and fades. */
export function Ring({ beat, from, length = 30, size = 1700, top }: { beat: number; from: number; length?: number; size?: number; top?: number }) {
  const { cx, cy } = useCanvas();
  const p = progress(beat, from, length);
  if (beat < from || p >= 1) return null;
  const d = 80 + p * size;
  return (
    <div
      style={{
        position: "absolute",
        left: cx - d / 2,
        top: (top ?? cy) - d / 2,
        width: d,
        height: d,
        borderRadius: "50%",
        border: `2px solid ${color.accent}`,
        boxShadow: `0 0 60px rgba(86,214,150,0.45), inset 0 0 60px rgba(86,214,150,0.25)`,
        opacity: (1 - p) * 0.8,
      }}
    />
  );
}

/** A band of light that crosses whatever it is laid over. */
export function Shine({ beat, from, length = 26, radius = 0 }: { beat: number; from: number; length?: number; radius?: number | string }) {
  const p = interpolate(beat, [from, from + length], [-1, 1], clamp);
  return (
    <div style={{ position: "absolute", inset: 0, borderRadius: radius, overflow: "hidden", pointerEvents: "none" }}>
      <div
        style={{
          position: "absolute",
          inset: 0,
          background: "linear-gradient(105deg, transparent 38%, rgba(255,255,255,0.16) 50%, transparent 62%)",
          transform: `translateX(${p * 100}%)`,
        }}
      />
    </div>
  );
}

/** The logo: an R built from rack units. */
export function Mark({ size }: { size: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 512 512" style={{ display: "block" }}>
      <defs>
        <linearGradient id="mark-bg" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#1d2a23" />
          <stop offset="1" stopColor="#0b100d" />
        </linearGradient>
        <linearGradient id="mark-leg" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#7cf0b4" />
          <stop offset="1" stopColor="#2fb878" />
        </linearGradient>
      </defs>
      <rect width="512" height="512" rx="116" fill="url(#mark-bg)" />
      <rect x="1.5" y="1.5" width="509" height="509" rx="114.5" fill="none" stroke="#fff" strokeOpacity=".1" strokeWidth="3" />
      <g fill={color.foreground}>
        <path d="M132 120h188a60 60 0 0 1 60 60a12 12 0 0 1-12 12H132a12 12 0 0 1-12-12v-48a12 12 0 0 1 12-12z" />
        <path d="M132 220h236a12 12 0 0 1 12 12a60 60 0 0 1-60 60H132a12 12 0 0 1-12-12v-48a12 12 0 0 1 12-12z" />
        <rect x="120" y="320" width="96" height="72" rx="12" />
      </g>
      <path d="M268 320h70l54 72h-76a12 12 0 0 1-9.6-4.8z" fill="url(#mark-leg)" />
      <circle cx="330" cy="156" r="11" fill="#2fb878" />
      <circle cx="330" cy="256" r="11" fill="#2fb878" />
    </svg>
  );
}
