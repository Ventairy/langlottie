import type {
  Handle,
  Keyframe,
  Position,
  Property,
  Scalar,
  SplitPosition,
  Transform,
} from "./model.js";
import { svgNumber } from "./number.js";

export type Matrix = readonly [number, number, number, number, number, number];

interface Interval<T> {
  start: T;
  end: T;
  fraction: number;
  from?: Handle;
  to?: Handle;
  motion?: number[][];
}

function isTimeline<T>(value: T | Keyframe<T>[]): value is Keyframe<T>[] {
  return Array.isArray(value) && typeof value[0]?.t === "number";
}

function isSplit(property: Property<unknown> | SplitPosition): property is SplitPosition {
  return "s" in property && (property.s === true || property.s === 1);
}

export function animated(property: Property<unknown> | SplitPosition | undefined): boolean {
  if (!property) return false;
  if (isSplit(property)) return animated(property.x) || animated(property.y);
  return property.a === 1 || isTimeline(property.k);
}

/** Opacity is sampled independently and never affects a child's matrix. */
export function transformMoves({ a, p, s, r }: Transform = {}) {
  return animated(a) || animated(p) || animated(s) || animated(r);
}

function interval<T>({ k: keys }: Property<T>, time: number): Interval<T> {
  if (!isTimeline<T>(keys)) return { start: keys, end: keys, fraction: 0 };
  let low = 0;
  let high = keys.length;
  while (low + 1 < high) {
    const mid = (low + high) >>> 1;
    const key = keys[mid];
    if (key && key.t <= time) low = mid;
    else high = mid;
  }
  const key = keys[low];
  if (!key) throw new Error("Expected at least one keyframe");
  const next = keys[high];
  // Terminal path keys can carry only a timestamp after a hold or explicit end.
  const previous = keys[low - 1];
  const start = key.s ?? previous?.e ?? (previous?.h === 1 ? previous.s : undefined);
  if (start == null) throw new Error(`Missing value at frame ${key.t}`);
  if (!next || key.h === 1 || time <= key.t) {
    return { start, end: start, fraction: 0 };
  }
  const end = key.e ?? next.s;
  if (end == null) throw new Error(`Missing destination at frame ${next.t}`);
  return {
    start,
    end,
    fraction: (time - key.t) / (next.t - key.t),
    from: key.o,
    to: key.i ?? next.i,
    motion: key.llMotion,
  };
}

function axis(value: number | number[], index: number) {
  return Array.isArray(value) ? value[value.length === 1 ? 0 : index] : value;
}

// Solve the time component of a cubic Bézier, keeping Newton's steps inside
// a shrinking bracket for curves with a flat tangent near either endpoint.
function ease({ fraction, from, to }: Interval<unknown>, index: number) {
  if (!from || !to) return fraction;
  const x1 = axis(from.x, index);
  const y1 = axis(from.y, index);
  const x2 = axis(to.x, index);
  const y2 = axis(to.y, index);
  if (x1 == null || y1 == null || x2 == null || y2 == null) return fraction;
  if (x1 === y1 && x2 === y2) return fraction;
  const c = 3 * x1;
  const b = 3 * x2 - 2 * c;
  const a = 1 - b - c;
  let low = 0;
  let high = 1;
  let u = fraction;
  for (let step = 0; step < 24; step++) {
    const error = ((a * u + b) * u + c) * u - fraction;
    if (Math.abs(error) < 1e-13) break;
    if (error > 0) high = u;
    else low = u;
    const estimate = u - error / ((3 * a * u + 2 * b) * u + c);
    u = estimate > low && estimate < high ? estimate : (low + high) / 2;
  }
  const v = 1 - u;
  return u * (3 * v * (v * y1 + u * y2) + u * u);
}

/** Preserve the shape payloads while sharing the same timing as scalar properties. */
export function segment<T>(property: Property<T>, time: number) {
  const span = interval(property, time);
  return { start: span.start, end: span.end, progress: ease(span, 0) };
}

function numeric(value: unknown): number {
  if (typeof value !== "number" || !Number.isFinite(value))
    throw new TypeError("Expected a finite Lottie value");
  return value;
}

function lerp(start: unknown, end: unknown, t: number) {
  const a = numeric(start);
  return a + (numeric(end) - a) * t;
}

export function scalar(property: Scalar | undefined, time: number, fallback = 0): number {
  if (property == null) return fallback;
  const { start, end, progress } = segment(property, time);
  return lerp(Array.isArray(start) ? start[0] : start, Array.isArray(end) ? end[0] : end, progress);
}

// Both coordinates of a spatial position use a single eased distance.
// The Rust compiler already sampled the path at equal distance intervals.
function coordinate(samples: number[], progress: number) {
  const distance = Math.min(1, Math.max(0, progress)) * (samples.length - 1);
  const index = Math.min(Math.floor(distance), samples.length - 2);
  return lerp(samples[index], samples[index + 1], distance - index);
}

export function vector(
  property: Position | undefined,
  time: number,
  fallback: readonly number[] = [],
): readonly number[] {
  if (property == null) return fallback;
  if (isSplit(property)) return [scalar(property.x, time), scalar(property.y, time)];
  const span = interval(property, time);
  const { start, end, motion } = span;
  if (!Array.isArray(start) || !Array.isArray(end)) throw new TypeError("Expected a Lottie vector");
  const progress = ease(span, 0);
  return start.map((value, index) => {
    const samples = motion?.[index];
    if (samples?.length) return Math.fround(coordinate(samples, progress));
    return Math.fround(
      lerp(value, end[index], index === 0 || motion ? progress : ease(span, index)),
    );
  });
}

const identity: Matrix = [1, 0, 0, 1, 0, 0];

// Computing an outer contour or a relative transform is safe only when
// projecting back into the drawing's coordinate system is well conditioned.
export function inverse([a, b, c, d, x, y]: Matrix): Matrix | undefined {
  const det = a * d - b * c;
  const scale = Math.max(Math.abs(a), Math.abs(b), Math.abs(c), Math.abs(d), 1);
  if (Math.abs(det) < 1e-8 * scale * scale) return;
  return [d / det, -b / det, -c / det, a / det, (c * y - d * x) / det, (b * x - a * y) / det];
}

export function multiply(parent: Matrix, local: Matrix): Matrix {
  const [a, b, c, d, e, f] = parent;
  const [x, y, z, w, tx, ty] = local;
  return [
    Math.fround(a * x + c * y),
    Math.fround(b * x + d * y),
    Math.fround(a * z + c * w),
    Math.fround(b * z + d * w),
    Math.fround(a * tx + c * ty + e),
    Math.fround(b * tx + d * ty + f),
  ];
}

/** Move to the layer anchor, scale, rotate and then place it in parent coordinates. */
export function transform(ks: Transform | undefined, time: number): Matrix {
  if (!ks) return identity;
  const { a, p, s, r } = ks;
  const [ax = 0, ay = 0] = vector(a, time);
  const [px = 0, py = 0] = vector(p, time);
  const [sx = 100, sy = 100] = vector(s, time);
  const x = Math.fround(sx * 0.01);
  const y = Math.fround(sy * 0.01);
  const degrees = scalar(r, time);
  const angle = degrees * (Math.PI / 180);
  const cos = Math.abs(degrees % 180) === 90 ? 0 : Math.cos(angle);
  const sin = degrees % 180 === 0 ? 0 : Math.sin(angle);
  const tx = Math.fround(-ax * x);
  const ty = Math.fround(-ay * y);
  return [
    Math.fround(x * cos),
    Math.fround(x * sin),
    Math.fround(-y * sin),
    Math.fround(y * cos),
    Math.fround(Math.fround(cos * tx - sin * ty) + px),
    Math.fround(Math.fround(sin * tx + cos * ty) + py),
  ];
}

export function matrixString(matrix: Matrix): string {
  return `matrix(${matrix.map(svgNumber).join(",")})`;
}
