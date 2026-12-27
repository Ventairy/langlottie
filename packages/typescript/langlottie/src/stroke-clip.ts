import { geometry, rectangle } from "./geometry.js";
import type { Shape } from "./model.js";
import type { Placement } from "./placement.js";
import {
  animated,
  type Matrix,
  multiply,
  scalar,
  transform,
  transformMoves,
  vector,
} from "./sample.js";

// SVG clips ignore strokes. An opaque straight stroke has an exact filled
// outline consisting of two parallel edges and a cap at each end.
export function strokeClip(group: Shape, parent: Placement) {
  if (group.ty !== "gr" || group.it.length > 3) return;
  const [line, stroke, tr] = group.it;
  if (line?.ty !== "sh" || stroke?.ty !== "st" || (tr && tr.ty !== "tr")) return;
  if (
    stroke.d?.length ||
    [line.ks, stroke.w, stroke.o, stroke.c, tr?.o].some(animated) ||
    scalar(stroke.o, 0, 100) !== 100 ||
    scalar(tr?.o, 0, 100) !== 100 ||
    (vector(stroke.c, 0)[3] ?? 1) !== 1
  )
    return;
  const path = geometry(line, 0);
  const [a, b] = path.v;
  if (
    !a ||
    !b ||
    path.c ||
    path.v.length !== 2 ||
    path.o[0]?.[0] !== a[0] ||
    path.o[0]?.[1] !== a[1] ||
    path.i[1]?.[0] !== b[0] ||
    path.i[1]?.[1] !== b[1]
  )
    return;

  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const length = Math.hypot(dx, dy);
  const r = scalar(stroke.w, 0) / 2;
  if (!length || r <= 0) return;
  const extra = stroke.lc === 3 ? r : 0;
  const cap = stroke.lc === 2 ? `A${r},${r} 0 0 1` : "L";
  const end = length + extra;
  const d = `M${-extra},${-r}H${end}${cap} ${end},${r}H${-extra}${cap} ${-extra},${-r}Z`;
  const alignment: Matrix = [dx / length, dy / length, -dy / length, dx / length, a[0], a[1]];
  const at = (time: number) => {
    const base = typeof parent === "function" ? parent(time) : parent;
    return multiply(multiply(base, transform(tr, time)), alignment);
  };
  const radius = stroke.lc === 2 ? r : 0;
  const contour = rectangle(length / 2, 0, length / 2 + extra + radius, r, radius);
  return { d, contour, matrix: typeof parent === "function" || transformMoves(tr) ? at : at(0) };
}
