import type { HTMLAttributes } from "astro/types";
import { scopeSvg } from "langlottie/svg";

export interface AstroLottieProps extends HTMLAttributes<"div"> {
  /** Start when visible or leave control to play() and pause(). */
  readonly autoplay?: "visible" | false;
  /** Restart at the first frame after the animation ends. Defaults to true. */
  readonly loop?: boolean;
  /** Playback rate relative to the source frame rate. */
  readonly speed?: number;
  /** Fraction of the observed element that must intersect the viewport. */
  readonly threshold?: number;
  /** Closest ancestor to observe instead of the artwork itself. */
  readonly observe?: string;
  /** Frame shown when the visitor requests reduced motion. Defaults to the last frame. */
  readonly stillFrame?: number;
}

/** Prepare one isolated instance on the server. The timeline stays in a separate browser module. */
export function prepare(props: AstroLottieProps, name: string, frames: number, svg: string) {
  const {
    autoplay = "visible",
    loop = true,
    speed = 1,
    threshold = 0,
    observe,
    stillFrame = frames - 1,
    ...attributes
  } = props;
  if (!Number.isFinite(speed) || speed <= 0) throw new RangeError("speed must be positive");
  if (!Number.isFinite(threshold) || threshold < 0 || threshold > 1) {
    throw new RangeError("threshold must be between 0 and 1");
  }
  if (!Number.isFinite(stillFrame) || stillFrame < 0 || stillFrame >= frames) {
    throw new RangeError(`stillFrame must be within the ${frames} source frames`);
  }
  return {
    markup: scopeSvg(svg, `ll-${crypto.randomUUID()}`),
    attributes: {
      ...attributes,
      "data-lottie": name,
      "data-lottie-frames": frames,
      "data-lottie-manual": autoplay === false ? "" : undefined,
      "data-lottie-once": loop ? undefined : "",
      "data-lottie-speed": speed,
      "data-lottie-threshold": threshold,
      "data-lottie-observe": observe,
      "data-lottie-still": stillFrame,
    },
  };
}
