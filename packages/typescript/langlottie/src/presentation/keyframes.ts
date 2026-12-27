import type { Sheet } from "./atlas.js";
import type { Primitive } from "./line.js";

// Holds are expressed as first frame + value. Joining two tracks must keep
// the previous key until the other property actually changes.
export interface Keys {
  starts: readonly number[];
  values: readonly string[];
}

export function join(left: Keys, right: Keys, combine: (a: string, b: string) => string): Keys {
  let a = 0;
  let b = 0;
  const starts: number[] = [];
  const values: string[] = [];
  for (const frame of boundaries(left, right)) {
    if (left.starts[a + 1] === frame) a++;
    if (right.starts[b + 1] === frame) b++;
    const value = combine(left.values[a] ?? "", right.values[b] ?? "");
    if (value !== values.at(-1)) {
      starts.push(frame);
      values.push(value);
    }
  }
  return { starts, values };
}

function boundaries(...tracks: Keys[]) {
  return [...new Set(tracks.flatMap((t) => t.starts))].sort((a, b) => a - b);
}

interface Layout {
  sheet?: Sheet;
  primitive?: Primitive;
  parent?: number;
  source?: number[];
  anchor?: string;
  clip?: string;
  polygon?: string;
}

export interface Layer extends Layout {
  transform?: Keys;
  opacity?: Keys;
}

interface Keyframes {
  offset?: number[];
  transform?: string[];
  opacity?: string[];
}

export interface Drawing extends Layout {
  transform?: string;
  opacity?: string;
  animation?: Keyframes;
}

function steps(keys: Keys, boundaries: readonly number[]) {
  let index = 0;
  return boundaries.map((frame) => {
    if (keys.starts[index + 1] === frame) index++;
    return keys.values[index] ?? "";
  });
}

// A single effect per drawing also means one compositor clock and one
// pause/seek operation, even when opacity and position use different keys.
export function drawing(layer: Layer, frames: number): Drawing {
  const { transform, opacity, ...layout } = layer;
  const result: Drawing = layout;
  const moving: Keys[] = [];
  for (const property of ["transform", "opacity"] as const) {
    const keys = layer[property];
    if (!keys) continue;
    if (keys.starts.length === 1) result[property] = keys.values[0];
    else moving.push(keys);
  }
  if (!moving.length) return result;
  const times = boundaries(...moving);
  times.push(frames);
  // Web Animations spaces keys equally unless explicit offsets are supplied.
  const animation: Keyframes = {};
  if (!times.every((frame, i) => frame * (times.length - 1) === i * frames)) {
    animation.offset = times.map((frame) => frame / frames);
  }
  if (transform && transform.starts.length > 1) animation.transform = steps(transform, times);
  if (opacity && opacity.starts.length > 1) animation.opacity = steps(opacity, times);
  result.animation = animation;
  return result;
}
