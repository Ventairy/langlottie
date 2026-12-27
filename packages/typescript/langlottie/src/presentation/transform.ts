import type { Point } from "../model.js";
import type { Track } from "../runtime.js";
import { inverse, type Matrix, multiply } from "../sample.js";
import type { Clip, Size } from "./plan.js";

const identity: Matrix = [1, 0, 0, 1, 0, 0];

// Read the compiler's own matrix spelling. This uses the same rounded
// coordinates as the inline SVG, even after a parent has been folded in.
export function matrix(value: string | null | undefined): Matrix {
  if (!value) return identity;
  const [a, b, c, d, x, y] = value.slice(7, -1).split(",").map(Number);
  if (
    a === undefined ||
    b === undefined ||
    c === undefined ||
    d === undefined ||
    x === undefined ||
    y === undefined
  )
    throw new Error("Invalid SVG matrix");
  return [a, b, c, d, x, y];
}

// An HTML layer and its SVG have the same aspect ratio. Percentages
// preserve authored translations through a resize without measuring either.
function number(value: number) {
  return String(Number(value.toFixed(7)));
}

export function cssTransform([a, b, c, d, x, y]: Matrix, { width, height }: Size) {
  const translate =
    x || y ? `translate(${number((x * 100) / width)}%,${number((y * 100) / height)}%)` : "";
  const linear =
    a === 1 && b === 0 && c === 0 && d === 1
      ? ""
      : `matrix(${[a, b, c, d].map(number).join(",")},0,0)`;
  return [translate, linear].filter(Boolean).join(" ") || "none";
}

export interface Motion {
  readonly starts: readonly number[];
  readonly values: readonly Matrix[];
}

// Largest singular value of the linear part. This also bounds the stretch
// of rotated, reflected or skewed paths, for which the x scale alone fails.
export function stretch(value: string | null | undefined) {
  const [a, b, c, d] = matrix(value);
  return (Math.hypot(a + d, b - c) + Math.hypot(a - d, b + c)) / 2;
}

// Change the units of a composition without changing its coordinates on
// screen. The child's output scale cancels the parent's input scale.
export function rebase(value: Matrix, output: number, input = 1): Matrix {
  if (output === 1 && input === 1) return value;
  const [a, b, c, d, x, y] = value;
  const factor = output / input;
  return [a * factor, b * factor, c * factor, d * factor, x * output, y * output];
}

// Draw at the largest authored scale. When the area differs by less than
// 1%, prefer the longest hold. This avoids rasterizing an icon at a slight
// angle and rotating it back for the entire time it rests on screen.
export function relativeMotion(track: Track, frames: number) {
  const values = track.values.map(matrix);
  const areas = values.map(([a, b, c, d]) => Math.abs(a * d - b * c));
  const area = Math.max(...areas);
  if (!area) return;
  let base = identity;
  let longest = 0;
  for (const [i, value] of values.entries()) {
    if ((areas[i] ?? 0) < area * 0.99) continue;
    const duration = (track.starts[i + 1] ?? frames) - (track.starts[i] ?? 0);
    if (duration > longest) {
      longest = duration;
      base = value;
    }
  }
  const invert = inverse(base);
  if (!invert) return;
  const motion: Motion = {
    starts: track.starts,
    values: values.map((v) => (v === base ? identity : multiply(v, invert))),
  };
  return { motion, base };
}

// The clip moves in composition space. Remove that movement from its
// child so both tracks keep their original, independent trajectories.
export function insideClip(motion: Motion, clip: Motion): Motion | undefined {
  const starts = [...new Set([...motion.starts, ...clip.starts])].sort((a, b) => a - b);
  const values: Matrix[] = [];
  let content = 0,
    mask = 0;
  for (const start of starts) {
    if (motion.starts[content + 1] === start) content++;
    if (clip.starts[mask + 1] === start) mask++;
    const undo = inverse(clip.values[mask] ?? identity);
    if (!undo) return;
    values.push(multiply(undo, motion.values[content] ?? identity));
  }
  return { starts, values };
}

export function inset(clip: Size, { width, height }: Size) {
  return `inset(0 ${number(100 - (clip.width * 100) / width)}% ${number(100 - (clip.height * 100) / height)}% 0)`;
}

// Older mobile browsers can composite a polygon but cannot parse shape().
// Only rectangles and ellipses reach this point. A curved edge is at most
// one quarter turn. The original cubics remain the preferred representation.
function edge(start: Point, out: Point, incoming: Point, end: Point, format: (p: Point) => string) {
  if (start === out && incoming === end) return [format(start)];
  const points: string[] = [];
  for (let i = 0; i < 32; i++) {
    const t = i / 32;
    const u = 1 - t;
    const axis = (n: 0 | 1) =>
      start[n] * u ** 3 + 3 * out[n] * u * u * t + 3 * incoming[n] * u * t * t + end[n] * t ** 3;
    points.push(format([axis(0), axis(1)]));
  }
  return points;
}

export function cssMatte(
  { contour, extent }: Exclude<Clip, Size>,
  { width, height }: Size,
  [a, b, c, d, x, y]: Matrix,
) {
  const point = ([u, v]: Point = [0, 0]) =>
    `${+((100 * (a * u + c * v + x)) / width).toFixed(5)}% ${+((100 * (b * u + d * v + y)) / height).toFixed(5)}%`;
  const commands = [`evenodd from ${point(contour.v[0])}`];
  const points: string[] = [];
  for (let i = 0; i < contour.v.length; i++) {
    const j = (i + 1) % contour.v.length;
    const start = contour.v[i],
      end = contour.v[j],
      out = contour.o[i],
      incoming = contour.i[j];
    if (!start || !end || !out || !incoming) throw new Error("Missing clip edge");
    commands.push(`curve to ${point(end)} with ${point(out)} / ${point(incoming)}`);
    points.push(...edge(start, out, incoming, end, point));
  }
  commands.push("close");
  if (extent) {
    const { left, top, right, bottom } = extent;
    points.push(
      point(contour.v[0]),
      point([left, top]),
      point([right, top]),
      point([right, bottom]),
      point([left, bottom]),
      point([left, top]),
    );
    commands.push(
      `move to ${point([left, top])}`,
      `line to ${point([right, top])}`,
      `line to ${point([right, bottom])}`,
      `line to ${point([left, bottom])}`,
      "close",
    );
  }
  return { clip: `shape(${commands.join(",")})`, polygon: `polygon(evenodd,${points.join(",")})` };
}
