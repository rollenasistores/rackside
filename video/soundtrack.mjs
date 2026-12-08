// Writes src/soundtrack.wav: the music and every sound effect. All of it is
// synthesised here, so there is nothing to license.
//
//   node soundtrack.mjs          the film
//   node soundtrack.mjs short    the short cut
//
// 100 beats a minute. A musical beat is 0.6 s and a bar 2.4 s; the scenes in
// src/timeline.json are cut to those lengths so the picture lands on the beat.
import { readFileSync, writeFileSync } from "node:fs";

const timeline = JSON.parse(readFileSync(new URL("./src/timeline.json", import.meta.url)));
const RATE = 48000;
const BEAT = 0.6;
const BAR = 2.4;
const short = process.argv[2] === "short";
const cut = timeline.cuts[short ? "short" : "full"];
const seconds = cut.reduce((sum, scene) => sum + scene.beats, 0) / 30;
const length = Math.ceil(seconds * RATE);

const bus = () => ({ left: new Float32Array(length), right: new Float32Array(length) });
const direct = bus(); // drums and effects
const pumped = bus(); // pad, bass and plucks: these dip under every kick

// Where each scene starts, and when a moment inside one is heard. A scene
// that is not in this cut starts at the end, so its sounds fall away.
const at = {};
const scenes = {};
let cursor = 0;
for (const scene of cut) {
  at[scene.name] = cursor / 30;
  scenes[scene.name] = { ...scene, start: cursor / 30 };
  cursor += scene.beats;
}
function moment(name, beat) {
  const scene = scenes[name];
  if (!scene || beat < scene.skip || (beat - scene.skip) / scene.rate >= scene.beats) return null;
  return scene.start + (beat - scene.skip) / scene.rate / 30;
}
const each = (name, beats, play) => beats.forEach((beat) => {
  const time = moment(name, beat);
  if (time !== null) play(time);
});

let seed = 7;
const random = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296;
const noise = () => random() * 2 - 1;
const hz = (note) => 440 * 2 ** ((note - 69) / 12);
const TAU = Math.PI * 2;

function add(target, time, pan, duration, render) {
  const first = Math.max(0, Math.floor(time * RATE));
  const count = Math.min(length - first, Math.floor(duration * RATE));
  const l = Math.cos(((pan + 1) * Math.PI) / 4);
  const r = Math.sin(((pan + 1) * Math.PI) / 4);
  for (let i = 0; i < count; i++) {
    const value = render(i / RATE);
    target.left[first + i] += value * l;
    target.right[first + i] += value * r;
  }
}

/* ── Instruments ── */

const kicks = [];
function kick(time, gain = 0.62) {
  kicks.push(time);
  add(direct, time, 0, 0.4, (t) => Math.sin(TAU * (44 * t + (95 / 28) * (1 - Math.exp(-t * 28)))) * Math.exp(-t * 8.5) * gain + noise() * Math.exp(-t * 400) * 0.08);
}

function clap(time, gain = 0.16) {
  let last = 0;
  add(direct, time, 0.1, 0.22, (t) => {
    const raw = noise();
    const high = raw - last;
    last = raw;
    const bursts = Math.exp(-t * 26) + 0.7 * Math.exp(-Math.abs(t - 0.012) * 420) + 0.5 * Math.exp(-Math.abs(t - 0.024) * 420);
    return high * bursts * gain * 0.6;
  });
}

function hat(time, gain, pan = 0.3) {
  let last = 0;
  add(direct, time, pan, 0.07, (t) => {
    const raw = noise();
    const high = raw - last;
    last = raw;
    return high * Math.exp(-t * 85) * gain;
  });
}

function bass(time, note, duration, gain = 0.2) {
  const f = hz(note);
  add(pumped, time, 0, duration + 0.08, (t) => {
    const envelope = Math.min(1, t / 0.008) * Math.min(1, Math.max(0, (duration + 0.08 - t) / 0.08));
    return (Math.sin(TAU * f * t) + 0.45 * Math.sin(TAU * 2 * f * t) + 0.22 * Math.sin(TAU * 3 * f * t)) * envelope * gain;
  });
}

/** A held chord: each note is a few slightly detuned sines that swell and fade. */
function pad(time, duration, notes, gain) {
  for (const [index, note] of notes.entries()) {
    const f = hz(note);
    add(pumped, time - 0.3, (index / (notes.length - 1)) * 1.3 - 0.65, duration + 1.5, (t) => {
      const envelope = Math.min(1, t / 0.7) * Math.min(1, Math.max(0, (duration + 1.2 - t) / 1.2));
      const tone = Math.sin(TAU * f * t) + 0.6 * Math.sin(TAU * f * 1.004 * t + 1) + 0.6 * Math.sin(TAU * f * 0.996 * t + 2) + 0.2 * Math.sin(TAU * f * 2 * t) + 0.08 * Math.sin(TAU * f * 3 * t);
      return tone * envelope * gain * (index === 0 ? 1.2 : 0.75);
    });
  }
}

/** A short bell-like note, with two quieter echoes on the other side. */
function pluck(time, note, gain, pan, target = pumped) {
  const f = hz(note);
  for (const [echo, level] of [1, 0.36, 0.14].entries()) {
    add(target, time + echo * 0.225, echo % 2 ? -pan : pan, 1, (t) => {
      const envelope = Math.exp(-t * 6.5) * Math.min(1, t / 0.003);
      return (Math.sin(TAU * f * t) + 0.35 * Math.sin(TAU * 2 * f * t) * Math.exp(-t * 10) + 0.12 * Math.sin(TAU * 3 * f * t) * Math.exp(-t * 16)) * envelope * gain * level;
    });
  }
}

/** Filtered noise that swells to `time` and falls away after it. */
function whoosh(time, gain, before = 0.55, after = 0.5) {
  let low = 0;
  add(direct, time - before, 0, before + after, (t) => {
    const shape = t < before ? (t / before) ** 2.4 : Math.exp(-(t - before) / (after / 3.5));
    low += (0.02 + 0.24 * shape) * (noise() - low);
    return low * shape * gain * 2.2;
  });
}

/** A rising tone and hiss: something is about to happen. */
function riser(time, duration, gain) {
  let low = 0;
  let phase = 0;
  add(direct, time, 0, duration, (t) => {
    const p = t / duration;
    low += (0.03 + 0.3 * p) * (noise() - low);
    phase += (TAU * (180 + 900 * p * p)) / RATE;
    return (low * 1.6 + 0.25 * Math.sin(phase)) * p * p * gain;
  });
}

function impact(time, gain) {
  add(direct, time, 0, 2, (t) => Math.sin(TAU * (40 * t + (80 / 14) * (1 - Math.exp(-t * 14)))) * Math.exp(-t * 2.8) * gain);
  let low = 0;
  add(direct, time, 0, 1.2, (t) => {
    low += 0.2 * (noise() - low);
    return low * Math.exp(-t * 5) * gain * 0.5;
  });
}

function tick(time, gain, pan) {
  let low = 0;
  add(direct, time, pan, 0.03, (t) => {
    low += 0.5 * (noise() - low);
    return low * Math.exp(-t * 260) * gain;
  });
}

/** A mouse click: two tiny knocks. */
function click(time) {
  for (const [offset, f] of [[0, 2100], [0.055, 1500]]) add(direct, time + offset, 0.15, 0.03, (t) => (Math.sin(TAU * f * t) * 0.5 + noise() * 0.5) * Math.exp(-t * 330) * 0.3);
}

/** The phone going off. */
function alarm(time) {
  for (const [index, note] of [83, 79, 83, 79].entries()) {
    add(direct, time + index * 0.085, 0, 0.08, (t) => {
      const f = hz(note);
      return (Math.sin(TAU * f * t) + 0.4 * Math.sin(TAU * 2 * f * t)) * Math.min(1, t / 0.004) * Math.min(1, (0.08 - t) / 0.01) * 0.17;
    });
  }
  add(direct, time, 0, 0.36, (t) => Math.sin(TAU * 62 * t) * (Math.sin(TAU * 21 * t) > 0 ? 1 : 0.2) * Math.min(1, (0.36 - t) / 0.05) * 0.2);
}

/** Things are fine again. */
function chime(time, notes, gain = 0.13) {
  for (const [index, note] of notes.entries()) pluck(time + index * 0.085, note, gain, index % 2 ? 0.45 : -0.45, direct);
}

/* ── The song ── */

// Am, F, C, G: a bar each.
const chords = [
  { bass: 33, notes: [45, 57, 60, 64, 67] },
  { bass: 29, notes: [41, 57, 60, 64, 69] },
  { bass: 36, notes: [48, 55, 60, 64, 67] },
  { bass: 31, notes: [43, 55, 59, 62, 67] },
];
const chordAt = (time) => chords[((Math.floor(time / BAR + 1e-6) % 4) + 4) % 4];
const arpeggio = [1, 3, 4, 2, 3, 4, 1, 3, 4, 2, 4, 3, 1, 4, 3, 2];

const drop = at.Title; // the logo: everything comes in
const breakdown = at.JustSSH ?? seconds + 10; // drums step out
const finale = at.End;
const drumsEnd = finale + (short ? BAR : 2 * BAR);

// 0. 2:07 AM: a low, uneasy drone under the alarms.
const calm = at.OldWay ?? drop;
add(pumped, 0, 0, calm + 0.4, (t) => {
  const envelope = Math.min(1, t / (short ? 0.3 : 1.2)) * Math.min(1, Math.max(0, (calm + 0.4 - t) / 0.5));
  const wobble = 0.75 + 0.25 * Math.sin(TAU * 0.9 * t);
  return (Math.sin(TAU * 55 * t) + 0.5 * Math.sin(TAU * 110.6 * t) + 0.35 * Math.sin(TAU * 58.3 * t) + 0.18 * Math.sin(TAU * 165 * t)) * envelope * wobble * 0.13;
});
each("Alert", timeline.alerts, alarm);
impact(moment("Alert", timeline.alerts[0]) ?? 0, 0.35);
riser(calm - 1.2, 1.2, short ? 0.32 : 0.2);

// 1. The old way: a nervous build.
if (at.OldWay !== undefined) {
  for (let time = at.OldWay; time < drop - 1e-6; time += BEAT / 2) {
    const p = (time - at.OldWay) / (drop - at.OldWay);
    hat(time, 0.05 + 0.07 * p, Math.round(time / (BEAT / 2)) % 2 ? 0.4 : -0.4);
    bass(time, 33, 0.16, 0.08 + 0.12 * p);
  }
  for (let time = at.OldWay + BAR; time < drop - 1.2 - 1e-6; time += BEAT) kick(time, 0.5);
  for (let time = drop - 1.2; time < drop - 1e-6; time += BEAT / 4) {
    kick(time, 0.32 + 0.25 * ((time - drop + 1.2) / 1.2));
    clap(time, 0.05 + 0.09 * ((time - drop + 1.2) / 1.2));
  }
  for (let index = 0; index < 6; index++) {
    const from = at.OldWay + (6 + index * 7) / 30;
    for (let key = 0; key < 16; key++) tick(from + key * 0.045 + random() * 0.02, 0.18 + random() * 0.1, ((index % 3) - 1) * 0.7);
  }
  riser(drop - 2.4, 2.4, 0.3);
}

// 2. The drop, and the groove that carries the demo.
impact(drop, 0.8);
whoosh(drop, 0.5, 0.2, 0.9);
for (let bar = Math.round(drop / BAR); bar * BAR < seconds - 0.1; bar++) {
  const time = bar * BAR;
  const chord = chordAt(time - drop);
  const quiet = time >= breakdown - 1e-6 && time < finale - 1e-6;
  pad(time, BAR, chord.notes, quiet ? 0.05 : 0.04);

  for (let step = 0; step < 16; step++) {
    const when = time + step * (BEAT / 4);
    if (when >= seconds - 2.6) break;
    const note = chord.notes[arpeggio[step]] + 12 + (step === 6 || step === 13 ? 12 : 0);
    pluck(when, note, (step % 4 === 0 ? 0.075 : 0.045) * (quiet ? 0.8 : 1), step % 2 ? 0.55 : -0.55);
  }
  if (quiet || time >= drumsEnd - 1e-6) continue;

  for (const beat of [0, 1.5, 2, 3.5]) kick(time + beat * BEAT, beat === 3.5 ? 0.4 : 0.62);
  for (const beat of [1, 3]) clap(time + beat * BEAT);
  for (let eighth = 0; eighth < 8; eighth++) hat(time + eighth * (BEAT / 2), eighth % 2 ? 0.1 : 0.05, eighth % 2 ? 0.35 : -0.25);
  for (const [beat, octave] of [[0, 0], [0.75, 0], [1.5, 12], [2, 0], [2.75, 0], [3.5, 12]]) bass(time + beat * BEAT, chord.bass + octave, 0.2, octave ? 0.13 : 0.2);
}

// 3. What happens on screen.
each("Demo", Object.values(timeline.demo.clicks), click);
each("Demo", timeline.demo.phases.slice(1), (time) => whoosh(time, 0.22, 0.3, 0.4));
each("Demo", [timeline.demo.killed], (time) => {
  add(direct, time, 0, 0.5, (t) => Math.sin(TAU * (700 * t - 900 * t * t)) * Math.exp(-t * 9) * 0.22);
  impact(time, 0.45);
});
each("Demo", [timeline.demo.phases[2] + 22], (time) => chime(time, [72, 76, 79, 84]));
each("Demo", [timeline.demo.restarted], (time) => chime(time, [76, 79, 84, 88]));
each("Demo", Array.from({ length: 16 }, (_, line) => timeline.demo.phases[4] + line * 5.5), (time) => tick(time, 0.1, 0.4));

// 4. The cuts after the demo.
if (at.More !== undefined) whoosh(at.More, 0.3);
if (at.JustSSH !== undefined) whoosh(breakdown, 0.35, 0.6, 0.7);
riser(finale - 1.8, 1.8, 0.25);
impact(finale, 0.8);
whoosh(finale, 0.45, 0.2, 0.9);
chime(finale + 0.1, [72, 76, 79, 84, 88], 0.12);
pad(drumsEnd, seconds - drumsEnd, chords[0].notes, 0.03);

/* ── Mix ── */

// The pad, bass and plucks duck under each kick, the way dance records breathe.
kicks.sort((a, b) => a - b);
let next = 0;
let last = -10;
const data = Buffer.alloc(length * 4);
for (let i = 0; i < length; i++) {
  const t = i / RATE;
  while (next < kicks.length && kicks[next] <= t) last = kicks[next++];
  const pump = 1 - 0.55 * Math.exp(-(t - last) / 0.11);
  const fade = Math.min(1, t / 0.3) * Math.min(1, (seconds - t) / 2.4);
  const left = direct.left[i] + pumped.left[i] * pump;
  const right = direct.right[i] + pumped.right[i] * pump;
  data.writeInt16LE(Math.round(Math.tanh(left * 1.9) * fade * 0.85 * 32767), i * 4);
  data.writeInt16LE(Math.round(Math.tanh(right * 1.9) * fade * 0.85 * 32767), i * 4 + 2);
}
const header = Buffer.alloc(44);
header.write("RIFF", 0);
header.writeUInt32LE(36 + data.length, 4);
header.write("WAVEfmt ", 8);
header.writeUInt32LE(16, 16);
header.writeUInt16LE(1, 20);
header.writeUInt16LE(2, 22);
header.writeUInt32LE(RATE, 24);
header.writeUInt32LE(RATE * 4, 28);
header.writeUInt16LE(4, 32);
header.writeUInt16LE(16, 34);
header.write("data", 36);
header.writeUInt32LE(data.length, 40);
const name = short ? "soundtrack-short.wav" : "soundtrack.wav";
writeFileSync(new URL(`./src/${name}`, import.meta.url), Buffer.concat([header, data]));

// Loudness of each scene, to catch a section that is silent or clipping.
for (const scene of cut) {
  const from = Math.floor(at[scene.name] * RATE);
  const to = Math.min(length, from + Math.floor((scene.beats / 30) * RATE));
  let sum = 0;
  let peak = 0;
  for (let i = from; i < to; i++) {
    const value = data.readInt16LE(i * 4) / 32768;
    sum += value * value;
    peak = Math.max(peak, Math.abs(value));
  }
  console.log(`${scene.name.padEnd(8)} rms ${Math.sqrt(sum / (to - from)).toFixed(3)}  peak ${peak.toFixed(2)}`);
}
console.log(`${name}: ${seconds.toFixed(2)} s`);
