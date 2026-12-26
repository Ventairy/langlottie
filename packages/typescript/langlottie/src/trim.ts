import type { Path } from "./geometry.js";
import type { Point, Trim } from "./model.js";
import { scalar } from "./sample.js";

type Cubic = readonly [Point, Point, Point, Point];

interface Segment {
  curve: Cubic;
  distances: Float32Array;
  length: number;
}

interface Contour {
  path: Path;
  segments: Segment[];
  length: number;
}

// Match the source renderer's distance lookup resolution on a cubic.
const samples = 150;
const measurements = new WeakMap<Path, Contour>();

// The cubic's symmetric form evaluates the curve at (t,t,t). Using different
// arguments also gives the two control points of a restricted interval.
function point([a, b, c, d]: Cubic, t: number, u = t, v = t): Point {
  const x = (1 - t) * (1 - u);
  const y = (1 - t) * u + t * (1 - u);
  const z = t * u;
  const w0 = x * (1 - v);
  const w1 = x * v + y * (1 - v);
  const w2 = y * v + z * (1 - v);
  const w3 = z * v;
  return [
    w0 * a[0] + w1 * b[0] + w2 * c[0] + w3 * d[0],
    w0 * a[1] + w1 * b[1] + w2 * c[1] + w3 * d[1],
  ];
}

function measure(path: Path): Contour {
  const existing = measurements.get(path);
  if (existing) return existing;

  const contour: Contour = { path, segments: [], length: 0 };
  path.v.forEach((from, index) => {
    const next = index + 1 === path.v.length && path.c ? 0 : index + 1;
    const to = path.v[next];
    if (!to) return;
    const curve: Cubic = [from, path.o[index] ?? from, path.i[next] ?? to, to];
    if (curve.every(([x, y]) => x === from[0] && y === from[1])) return;
    const distances = new Float32Array(samples);
    let last = from;
    let length = 0;
    for (let j = 1; j < samples; j++) {
      const p = point(curve, j / (samples - 1));
      length += Math.hypot(p[0] - last[0], p[1] - last[1]);
      distances[j] = length;
      last = p;
    }
    if (length === 0) return;
    contour.length += length;
    contour.segments.push({ curve, distances, length });
  });
  measurements.set(path, contour);
  return contour;
}

function parameter({ distances, length }: Segment, distance: number) {
  // The first interval is pinned to the start. This preserves the join at
  // the moment a drawing animation first enters the next segment.
  if (distance < length / (samples - 1)) return 0;
  if (distance >= length) return 1;
  let low = 0;
  let high = distances.length - 1;
  while (high - low > 1) {
    const mid = (low + high) >>> 1;
    if (Number(distances[mid]) < distance) low = mid;
    else high = mid;
  }
  const left = Number(distances[low]);
  const step = Number(distances[high]) - left;
  const ratio = step > 0 ? (distance - left) / step : 0;
  return (low + ratio) / (samples - 1);
}

function rounded([x, y]: Point): Point {
  return [Math.fround(Math.round(x * 1000) / 1000), Math.fround(Math.round(y * 1000) / 1000)];
}

function slice(segment: Segment, start: number, end: number): Cubic {
  const { curve } = segment;
  if (start <= 0 && end >= segment.length) return curve;
  const a = parameter(segment, start);
  const b = parameter(segment, end);
  return [
    rounded(point(curve, a)),
    rounded(point(curve, a, a, b)),
    rounded(point(curve, a, b, b)),
    rounded(point(curve, b)),
  ];
}

function appendRange(target: Path, contour: Contour, start: number, end: number) {
  let position = 0;
  for (const segment of contour.segments) {
    if (position >= end) break;
    if (position + segment.length > start) {
      const [from, outgoing, incoming, to] = slice(segment, start - position, end - position);
      if (target.v.length === 0) {
        target.v.push(from);
        target.i.push(from);
      }
      target.o[target.v.length - 1] = outgoing;
      target.v.push(to);
      target.i.push(incoming);
      target.o.push(to);
    }
    position += segment.length;
  }
}

function trimRange(contours: readonly Contour[], length: number, start: number, end: number) {
  const result: Path[] = [];
  let position = 0;
  for (const contour of contours) {
    const lower = Math.max(0, start * length - position);
    const upper = Math.min(contour.length, end * length - position);
    if (upper > lower) {
      if (lower === 0 && upper === contour.length) {
        result.push(contour.path);
      } else {
        const target: Path = { v: [], i: [], o: [], c: false };
        appendRange(target, contour, lower, upper);
        result.push(target);
      }
    }
    position += contour.length;
  }
  return result;
}

function trimContours(contours: readonly Contour[], start: number, end: number) {
  const length = contours.reduce((sum, contour) => sum + contour.length, 0);
  const result = trimRange(contours, length, start, Math.min(1, end));
  if (end <= 1) return result;

  // A closed contour wraps through its starting vertex without creating two
  // stroke caps at the seam. Unconnected contours keep their own subpaths.
  const first = contours[0];
  const tail = result[0];
  if (contours.length === 1 && first?.path.c && tail) {
    appendRange(tail, first, 0, (end - 1) * length);
  } else {
    result.push(...trimRange(contours, length, 0, end - 1));
  }
  return result;
}

function percentage(value: number) {
  return Math.round(Math.max(0, Math.min(100, value)) * 100) / 10000;
}

/** Trim paths in authored order, either as one sequence or independently. */
export function trim(paths: readonly Path[], modifier: Trim, time: number): Path[] {
  const a = percentage(scalar(modifier.s, time));
  const b = percentage(scalar(modifier.e, time, 100));
  if (a === b) return [];
  const span = Math.abs(b - a);
  if (span >= 1) return paths.slice();

  const offset = scalar(modifier.o, time) / 360;
  const shifted = Math.min(a, b) + offset;
  const start = shifted - Math.floor(shifted);
  const end = start + span;
  if (modifier.m === 2) return trimContours(paths.map(measure), start, end);
  return paths.flatMap((path) => trimContours([measure(path)], start, end));
}
