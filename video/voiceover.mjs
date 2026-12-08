// Speaks every line of src/voiceover.json with the Mac's own voices and writes
// one WAV per line into src/voice/, then records how long each one runs.
//
//   node voiceover.mjs                 the film, in the default voice
//   node voiceover.mjs short           the short cut
//   VOICE="Zoe (Premium)" node voiceover.mjs
//
// Better voices are a free download in System Settings, Accessibility,
// Spoken Content, System Voice, Manage Voices.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const voice = process.env.VOICE ?? "Daniel";
const rate = process.env.RATE ?? "178";
const file = new URL(process.argv[2] === "short" ? "./src/voiceover-short.json" : "./src/voiceover.json", import.meta.url);
const script = JSON.parse(readFileSync(file));
const folder = fileURLToPath(new URL("./src/voice/", import.meta.url));
mkdirSync(folder, { recursive: true });

for (const [index, line] of script.lines.entries()) {
  const aiff = `${folder}${line.id}.aiff`;
  const wav = `${folder}${line.id}.wav`;
  execFileSync("say", ["-v", voice, "-r", rate, "-o", aiff, line.text]);
  execFileSync("afconvert", ["-f", "WAVE", "-d", "LEI16@48000", "-c", "1", aiff, wav]);
  execFileSync("/bin/rm", [aiff]);
  line.seconds = Number(((statSync(wav).size - 44) / 96000).toFixed(2));
  const next = script.lines[index + 1];
  const late = next && line.at + line.seconds > next.at ? `  runs ${(line.at + line.seconds - next.at).toFixed(2)} s into the next line` : "";
  console.log(`${line.id.padEnd(10)} ${line.at.toFixed(1).padStart(5)} s  ${line.seconds.toFixed(2)} s${late}`);
}
script.voice = voice;
writeFileSync(file, `${JSON.stringify(script, null, 2)}\n`);
