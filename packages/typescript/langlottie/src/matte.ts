import type { Clock, Scene, SvgNode } from "./drawing.js";
import { geometry, type Path, pathString } from "./geometry.js";
import type { Bounds, Layer } from "./model.js";
import { hierarchy, type Placement, placement } from "./placement.js";
import { animated, inverse, scalar, vector } from "./sample.js";
import { strokeClip } from "./stroke-clip.js";

export function matte(scene: Scene, parent: SvgNode, bounds: Bounds, inverted: boolean) {
  const id = scene.id();
  const mask = scene.definition("mask", { id, "mask-type": "alpha" });
  const target = parent.add("g", { mask: `url(#${id})` });
  if (!inverted) return { target, stencil: mask };
  // Invert the alpha across the full composition, including the transparent
  // area outside the matte's own bounds.
  const filter = scene.id();
  scene
    .definition("filter", { id: filter, x: "0%", y: "0%", width: "100%", height: "100%" })
    .add("feComponentTransfer", { in: "SourceGraphic" })
    .add("feFuncA", { type: "table", tableValues: "1 0" });
  const stencil = mask.add("g", { filter: `url(#${filter})` });
  stencil.add("rect", { width: bounds.w, height: bounds.h, opacity: 0 });
  return { target, stencil };
}

// Project the whole composition back into the stencil's local coordinates.
// The same outer contour must cover every pose, including rotation and scale.
// Keep the filter for singular or extreme transforms that would lose precision.
export interface Extent {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

function inverseExtent({ w, h }: Bounds, matrix: Placement, clock: Clock, frames: number) {
  let left = Infinity;
  let top = Infinity;
  let right = -Infinity;
  let bottom = -Infinity;
  for (let frame = 0; frame < frames; frame++) {
    const time = clock(frame);
    if (time === null) continue;
    const projection = inverse(typeof matrix === "function" ? matrix(time) : matrix);
    if (!projection) return;
    const [a, b, c, d, x, y] = projection;
    left = Math.min(left, x + Math.min(0, a * w) + Math.min(0, c * h));
    top = Math.min(top, y + Math.min(0, b * w) + Math.min(0, d * h));
    right = Math.max(right, x + Math.max(0, a * w) + Math.max(0, c * h));
    bottom = Math.max(bottom, y + Math.max(0, b * w) + Math.max(0, d * h));
    if (typeof matrix !== "function") break;
  }
  if (![left, top, right, bottom].every((value) => Math.abs(value) < 2 ** 20)) return;
  return {
    left: Math.floor(left) - 1,
    top: Math.floor(top) - 1,
    right: Math.ceil(right) + 1,
    bottom: Math.ceil(bottom) + 1,
  };
}

interface Outline {
  d: string;
  matrix: Placement;
  contour?: Path;
  extent?: Extent;
}

function opaqueClips(
  source: Layer,
  target: Layer,
  indexed: Map<number, Layer>,
): Outline[] | undefined {
  if (
    source.ty !== 4 ||
    !source.shapes?.length ||
    source.masksProperties?.length ||
    source.ip > target.ip ||
    source.op < target.op ||
    animated(source.ks?.o) ||
    scalar(source.ks?.o, 0, 100) !== 100
  )
    return;
  const matrix = hierarchy(source, indexed);
  const [shape, fill] = source.shapes;
  if (shape?.ty === "gr") {
    // Each inverted stroke requires another nested clip. Large collections
    // are better drawn in one mask than turned into a deep SVG tree.
    if (source.shapes.length > 8) return;
    if (target.tt !== 2 && source.shapes.length !== 1) return;
    const clips = [];
    for (const group of source.shapes) {
      const clip = strokeClip(group, matrix);
      if (!clip) return;
      clips.push(clip);
    }
    return clips;
  }
  if (source.shapes.length !== 2 || (shape?.ty !== "el" && shape?.ty !== "rc") || fill?.ty !== "fl")
    return;
  if (
    [shape.p, shape.s, shape.r, fill.c, fill.o].some(animated) ||
    scalar(fill.o, 0, 100) !== 100 ||
    (vector(fill.c, 0)[3] ?? 1) !== 1
  )
    return;
  const contour = geometry(shape, 0);
  return [{ d: pathString(contour), matrix, contour }];
}

// Intersecting the complements cuts out the union of the opaque strokes.
// Holes in a single even-odd path would incorrectly expose overlaps.
export function clipMatte(
  scene: Scene,
  parent: SvgNode,
  source: Layer,
  target: Layer,
  indexed: Map<number, Layer>,
  bounds: Bounds,
  clock: Clock,
  frames: number,
) {
  const clips = opaqueClips(source, target, indexed);
  if (!clips) return;
  if (target.tt === 2) {
    for (const clip of clips) {
      const extent = inverseExtent(bounds, clip.matrix, clock, frames);
      if (!extent) return;
      const { left, top, right, bottom } = extent;
      clip.extent = extent;
      clip.d += `M${left},${top}H${right}V${bottom}H${left}Z`;
    }
  }
  let container = parent;
  for (const clip of clips) {
    const { d, matrix } = clip;
    const id = scene.id();
    const path = scene
      .definition("clipPath", { id }, clock)
      .add("path", { d, "clip-rule": "evenodd", transform: placement(matrix) });
    container = container.add("g", { "clip-path": `url(#${id})` });
    if (clip.contour) {
      container.clip = { path, contour: clip.contour, extent: clip.extent };
    }
  }
  return container;
}
