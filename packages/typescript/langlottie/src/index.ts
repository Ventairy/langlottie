import { normalize } from "./core.js";
import { render } from "./layers.js";
import type { LayerPlan } from "./presentation/plan.js";
import type { Timeline } from "./runtime.js";

export type { LayerPlan } from "./presentation/plan.js";

export interface WebAnimation {
  readonly svg: string;
  readonly timeline: Timeline;
  readonly layers?: LayerPlan;
}

/** Compile a supported, self-contained Lottie into inline artwork and playback tracks. */
export function compile(source: string, options?: { layers?: boolean }): WebAnimation {
  return render(normalize(source), options?.layers);
}
