import type { SvgNode } from "../drawing.js";
import type { Track } from "../runtime.js";
import type { Layer } from "./keyframes.js";
import type { Size } from "./plan.js";
import { cssTransform } from "./transform.js";

// Filled rectangles and circles overlap at the ends of a stroke. Only use
// them together when the paint is opaque and group opacity applies above it.
export interface Primitive {
  readonly color: string;
  readonly thickness: number;
  readonly round: boolean;
}

function isCubic(
  values: number[],
): values is [number, number, number, number, number, number, number, number] {
  return values.length === 8 && values.every(Number.isFinite);
}

// pathString emits a move followed by one cubic for a two-point trim.
// Verify that both handles lie on the finite segment (including its ends).
// Allow for independent rounding of a trimmed point and its handles.
function segment(path: string) {
  if (!path.startsWith("M") || !path.includes(" C")) return;
  const coordinates = path
    .slice(1)
    .split(/ C|[ ,]/)
    .map(Number);
  if (!isCubic(coordinates)) return;
  const [x, y, p, q, r, s, u, v] = coordinates;
  const dx = u - x;
  const dy = v - y;
  const length = Math.hypot(dx, dy);
  if (!length) return;
  const cos = dx / length;
  const sin = dy / length;
  function contains(x: number, y: number) {
    const projection = cos * x + sin * y;
    return (
      projection >= -0.002 && projection <= length + 0.002 && Math.abs(sin * x - cos * y) <= 0.002
    );
  }
  if (!contains(p - x, q - y) || !contains(r - x, s - y)) return;
  return { x, y, u, v, cos, sin, length };
}

export function line(path: SvgNode, track: Track, size: Size, parent: number) {
  const color = path.get("stroke");
  const thickness = path.get("stroke-width");
  const cap = path.get("stroke-linecap");
  if (
    path.tag !== "path" ||
    track.attribute !== "d" ||
    typeof color !== "string" ||
    !color.startsWith("rgb(") ||
    typeof thickness !== "number" ||
    thickness <= 0 ||
    path.get("stroke-opacity") !== 1 ||
    path.get("fill-opacity") !== 0 ||
    (path.get("opacity") != null && path.get("opacity") !== 1) ||
    path.get("mask") ||
    path.get("clip-path") ||
    path.get("stroke-dasharray") ||
    path.get("transform")
  )
    return;

  const body: string[] = [];
  const start: string[] = [];
  const end: string[] = [];
  for (const d of track.values) {
    if (d === "M0 0") {
      body.push("scale(0)");
      start.push("scale(0)");
      end.push("scale(0)");
      continue;
    }
    const pose = d && segment(d);
    if (!pose) return;
    const { x, y, u, v, cos, sin, length } = pose;
    const extension = cap === "square" ? thickness / 2 : 0;
    const scale = (length + extension * 2) / size.width;
    body.push(
      cssTransform(
        [scale * cos, scale * sin, -sin, cos, x - extension * cos, y - extension * sin],
        size,
      ),
    );
    start.push(cssTransform([1, 0, 0, 1, x, y], size));
    end.push(cssTransform([1, 0, 0, 1, u, v], size));
  }
  function piece(values: string[], round: boolean): Layer {
    return {
      parent,
      primitive: { color: String(color), thickness: Number(thickness), round },
      transform: { starts: track.starts, values },
    };
  }
  const parts = [piece(body, false)];
  if (cap === "round") parts.push(piece(start, true), piece(end, true));
  return parts;
}
