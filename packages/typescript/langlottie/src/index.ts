import { normalize } from "./core.js";
import { render } from "./layers.js";
import type { Timeline } from "./runtime.js";

export interface WebAnimation {
  readonly svg: string;
  readonly timeline: Timeline;
}

/** Compile a supported, self-contained Lottie into inline artwork and playback tracks. */
export function compile(source: string): WebAnimation {
  return render(normalize(source));
}
