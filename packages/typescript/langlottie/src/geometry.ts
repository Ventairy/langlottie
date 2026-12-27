import type { Geometry, PathData, PathProperty, Point, Primitive } from "./model.js";
import { svgNumber } from "./number.js";
import { animated, type Matrix, scalar, segment, vector } from "./sample.js";

/** Cubic path with absolute incoming and outgoing control points per vertex. */
export interface Path {
  v: Point[];
  i: Point[];
  o: Point[];
  c: boolean;
}

// Lottie uses this fraction of the radius for quarter-turn Bézier handles.
const handle = 0.5519;
const staticPaths = new WeakMap<Geometry, Path>();
const strings = new WeakMap<Path, string>();

function point(x: number, y: number): Point {
  const px = Math.fround(x);
  const py = Math.fround(y);
  if (!Number.isFinite(px) || !Number.isFinite(py))
    throw new RangeError("Path coordinates must be finite");
  return [px, py];
}

function at(points: Point[], index: number): Point {
  const value = points[index];
  if (!value) throw new Error(`Missing path coordinate at vertex ${index}`);
  return value;
}

function append(path: Path, vertex: Point, incoming = vertex, outgoing = vertex) {
  path.v.push(vertex);
  path.i.push(incoming);
  path.o.push(outgoing);
}

function ellipse(x: number, y: number, rx: number, ry: number): Path {
  const path: Path = { v: [], i: [], o: [], c: true };
  const dx = rx * handle;
  const dy = ry * handle;
  append(path, point(x, y - ry), point(x - dx, y - ry), point(x + dx, y - ry));
  append(path, point(x + rx, y), point(x + rx, y - dy), point(x + rx, y + dy));
  append(path, point(x, y + ry), point(x + dx, y + ry), point(x - dx, y + ry));
  append(path, point(x - rx, y), point(x - rx, y + dy), point(x - rx, y - dy));
  return path;
}

export function rectangle(x: number, y: number, rx: number, ry: number, radius: number): Path {
  const path: Path = { v: [], i: [], o: [], c: true };
  const left = x - rx;
  const right = x + rx;
  const top = y - ry;
  const bottom = y + ry;
  const r = Math.max(0, Math.min(rx, ry, radius));
  if (r === 0) {
    append(path, point(right, top));
    append(path, point(right, bottom));
    append(path, point(left, bottom));
    append(path, point(left, top));
    return path;
  }

  // Start on the right edge. The origin matters for trims and dashed strokes.
  const inset = r * (1 - handle);
  append(path, point(right, top + r), point(right, top + inset));
  append(path, point(right, bottom - r), undefined, point(right, bottom - inset));
  append(path, point(right - r, bottom), point(right - inset, bottom));
  append(path, point(left + r, bottom), undefined, point(left + inset, bottom));
  append(path, point(left, bottom - r), point(left, bottom - inset));
  append(path, point(left, top + r), undefined, point(left, top + inset));
  append(path, point(left + r, top), point(left + inset, top));
  append(path, point(right - r, top), undefined, point(right - inset, top));
  return path;
}

function reverse(points: Point[]): Point[] {
  return [at(points, 0), ...points.slice(1).reverse()];
}

function primitive(shape: Primitive, time: number): Path {
  const [x = 0, y = 0] = vector(shape.p, time);
  const [width = 0, height = 0] = vector(shape.s, time);
  const path =
    shape.ty === "el"
      ? ellipse(x, y, width / 2, height / 2)
      : rectangle(x, y, width / 2, height / 2, scalar(shape.r, time));
  // SVG exports without an explicit direction trace rectangles counterclockwise.
  const reversed = shape.d === 3 || (shape.ty === "rc" && shape.d == null);
  if (!reversed) return path;
  return { v: reverse(path.v), i: reverse(path.o), o: reverse(path.i), c: true };
}

function pose(value: PathData | [PathData]): PathData {
  // Static shapes store a single object, keyframes wrap the same data in an array.
  return Array.isArray(value) ? value[0] : value;
}

function morph(property: PathProperty, time: number): Path {
  const { start, end, progress } = segment(property, time);
  const from = pose(start);
  const to = pose(end);
  if (from.v.length !== to.v.length || Boolean(from.c) !== Boolean(to.c)) {
    throw new Error("Path keyframes must have matching vertex counts and closure");
  }
  const path: Path = { v: [], i: [], o: [], c: from.c ?? false };
  for (const [index, [x, y]] of from.v.entries()) {
    const [u, v] = at(to.v, index);
    const px = x + (u - x) * progress;
    const py = y + (v - y) * progress;
    // Lottie's tangents are relative to the corresponding animated vertex.
    function control(axis: "i" | "o") {
      const [ax, ay] = at(from[axis], index);
      const [bx, by] = at(to[axis], index);
      return point(px + ax + (bx - ax) * progress, py + ay + (by - ay) * progress);
    }
    append(path, point(px, py), control("i"), control("o"));
  }
  return path;
}

export function geometry(shape: Geometry, time: number): Path {
  const cached = staticPaths.get(shape);
  if (cached) return cached;
  let path: Path;
  switch (shape.ty) {
    case "sh":
      path = morph(shape.ks, time);
      if (!animated(shape.ks)) staticPaths.set(shape, path);
      break;
    case "rc":
    case "el":
      path = primitive(shape, time);
      if (![shape.p, shape.s, shape.r].some(animated)) staticPaths.set(shape, path);
      break;
    default:
      throw new Error("Unsupported geometry");
  }
  return path;
}

function coordinates([x, y]: Point, transform?: Matrix) {
  if (!transform) return `${svgNumber(x)},${svgNumber(y)}`;
  const [a, b, c, d, tx, ty] = transform;
  // Compound shapes bake their relative group transforms into the path.
  const px = Math.round((a * x + c * y + tx) * 100) / 100;
  const py = Math.round((b * x + d * y + ty) * 100) / 100;
  return `${px},${py}`;
}

function isIdentity([a, b, c, d, tx, ty]: Matrix) {
  return a === 1 && b === 0 && c === 0 && d === 1 && tx === 0 && ty === 0;
}

export function pathString(path: Path, transform?: Matrix): string {
  if (!path.v.length) return "";
  const matrix = transform && !isIdentity(transform) ? transform : undefined;
  if (!matrix) {
    const cached = strings.get(path);
    if (cached) return cached;
  }
  let result = `M${coordinates(at(path.v, 0), matrix)}`;
  const count = path.c ? path.v.length : path.v.length - 1;
  for (let index = 0; index < count; index++) {
    const next = (index + 1) % path.v.length;
    const outgoing = coordinates(at(path.o, index), matrix);
    const incoming = coordinates(at(path.i, next), matrix);
    result += ` C${outgoing} ${incoming} ${coordinates(at(path.v, next), matrix)}`;
  }
  if (path.c) result += "z";
  if (!matrix) strings.set(path, result);
  return result;
}
