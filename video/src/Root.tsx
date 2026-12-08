import { Composition } from "remotion";
import { Launch, framesIn } from "./Launch";
import { FPS } from "./theme";

/** The film and its short cut, each wide (16:9) and vertical (9:16). */
export function Root() {
  return (
    <>
      <Composition id="Launch" component={Launch} durationInFrames={framesIn("full")} fps={FPS} width={1920} height={1080} defaultProps={{ sound: true, cut: "full" as const }} />
      <Composition id="LaunchVertical" component={Launch} durationInFrames={framesIn("full")} fps={FPS} width={1080} height={1920} defaultProps={{ sound: true, cut: "full" as const }} />
      <Composition id="Short" component={Launch} durationInFrames={framesIn("short")} fps={FPS} width={1920} height={1080} defaultProps={{ sound: true, cut: "short" as const }} />
      <Composition id="ShortVertical" component={Launch} durationInFrames={framesIn("short")} fps={FPS} width={1080} height={1920} defaultProps={{ sound: true, cut: "short" as const }} />
    </>
  );
}
