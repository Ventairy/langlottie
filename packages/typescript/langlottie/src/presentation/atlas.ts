import type { Scene, SvgNode } from "../drawing.js";
import type { Timeline, Track } from "../runtime.js";
import type { Layer } from "./keyframes.js";
import type { Pose, Size } from "./plan.js";
import { cssTransform } from "./transform.js";

type Piece =
  | { node: number; d: string }
  | { node: number; offset: string }
  | { node: number; attributes: Record<string, string> };

interface Tile {
  x: number;
  y: number;
  paths: Piece[];
}

export interface Sheet {
  tiles: Tile[];
  local: boolean;
  scale?: number;
  // Solid contours can be painted one pose at a time if the
  // whole sheet would exceed the display's pixel budget.
  contour?: {
    node: number;
    x: number;
    y: number;
    width: number;
    height: number;
    starts?: readonly number[];
    order: readonly number[];
  };
  // Dimensions as fractions of the composition for estimating raster size.
  width: number;
  height: number;
}

function plainGroup(pose: Pose) {
  for (const [name, value] of Object.entries(pose.initial)) {
    if (name === "style" && value === "display: block;") continue;
    if (name === "opacity" && value === "1") continue;
    if (name === "transform" && value === "matrix(1,0,0,1,0,0)") continue;
    return false;
  }
  return !pose.tracks.length;
}

function grid(count: number, { width, height }: Size, size: Size, local: boolean, scale = 1) {
  // Start close to square, then drop unused columns without adding rows.
  const rows = Math.ceil(count / Math.ceil(Math.sqrt((count * height) / width)));
  const columns = Math.ceil(count / rows);
  const sheet: Sheet = {
    local,
    tiles: [],
    width: (columns * width * scale) / size.width,
    height: (rows * height * scale) / size.height,
  };
  // Bake the projected scale into the vectors and undo it in the moving
  // layer. Tiny icons inside large precompositions can otherwise allocate
  // a sheet many times larger than their maximum size on screen.
  const undo = 1 / scale;
  if (scale !== 1) sheet.scale = scale;
  const positions: string[] = [];
  for (let index = 0; index < count; index++) {
    const x = (index % columns) * width;
    const y = Math.floor(index / columns) * height;
    sheet.tiles.push({ x, y, paths: [] });
    positions.push(cssTransform([undo, 0, 0, undo, -x, -y], size));
  }
  return { sheet, positions };
}

// For short, small path animations, arrange the distinct poses in a single
// vector surface. A stepped translation can then reveal the authored pose
// without parsing a path or repainting on the main thread each refresh.
export function pathAtlas(
  scene: Scene,
  poses: Map<SvgNode, Pose>,
  timeline: Timeline,
): Layer | undefined {
  const { tracks } = timeline;
  if (tracks.length > 4 || tracks.some((t) => t.attribute !== "d")) return;
  const starts = [...new Set(tracks.flatMap((t) => t.starts))].sort((a, b) => a - b);
  if (starts.length < 2 || starts.length > 40) return;

  // Only flatten empty wrappers. An inherited transform, opacity, mask,
  // gradient or another visible drawing needs ordinary SVG playback.
  const root = scene.root.children[1];
  if (!root || scene.root.children[0]?.children.length !== 1) return;
  let next = 0;
  const strokes = new Set<string | undefined>();
  function simple(node: SvgNode): boolean {
    const pose = poses.get(node);
    if (!pose) return false;
    if (node.tag === "path") {
      strokes.add(strokeKey(node));
      return pose.tracks.length === 1 && pose.tracks[0] === tracks[next++];
    }
    return node.tag === "g" && plainGroup(pose) && node.children.every(simple);
  }
  if (!root.children.every(simple) || next !== tracks.length) return;
  const { sheet, positions } = grid(starts.length, scene, scene, false);
  if (!strokes.has(undefined) && strokes.size === 1 && tracks[0]) {
    sheet.contour = {
      node: tracks[0].node,
      x: 0,
      y: 0,
      width: 1,
      height: 1,
      starts,
      order: starts.map((_, i) => i),
    };
  }
  let bytes = 0;
  let paths = 0;
  for (const [index, tile] of sheet.tiles.entries()) {
    const frame = starts[index] ?? 0;
    for (const { node, starts, values } of tracks) {
      let key = 0;
      while ((starts[key + 1] ?? Infinity) <= frame) key++;
      const d = values[key];
      if (!d || d === "M0 0") continue;
      bytes += d.length;
      if (bytes > 32768 || ++paths > 64) return;
      tile.paths.push({ node, d });
    }
  }
  return { sheet, transform: { starts, values: positions } };
}

// A compact frame can stroke its paths in order with one canvas state.
// Keep separate draws so translucent caps still overlap as authored.
function strokeKey(node: SvgNode) {
  const { d, ...paint } = node.attributes;
  if (
    typeof paint.stroke !== "string" ||
    !paint.stroke.startsWith("rgb(") ||
    !(Number(paint["stroke-width"]) > 0) ||
    paint.fill ||
    paint["stroke-dasharray"] ||
    paint.mask ||
    paint.transform ||
    paint.opacity != null ||
    paint.style ||
    paint["clip-path"] ||
    Object.values(paint).some(
      (value) => typeof value === "function" || (value && typeof value === "object"),
    )
  )
    return;
  return JSON.stringify(paint);
}

// Cubic curves stay inside the hull of their endpoints and handles.
// Reserve space for caps, joins and antialiasing on all four sides.
export function pathBounds(
  path: SvgNode,
  paths: Iterable<string>,
  scale: number,
  stroke = path.get("stroke-width") ?? 0,
) {
  const miter = path.get("stroke-linejoin") === "miter" ? path.get("stroke-miterlimit") : 1;
  if (typeof stroke !== "number" || typeof miter !== "number") return;
  const cap = path.get("stroke-linecap") === "square" ? Math.SQRT2 : 1;
  const padding = (Math.max(cap, miter) * stroke) / 2 + 1.5 / Math.min(1, scale);
  let x = Infinity,
    y = Infinity,
    right = -Infinity,
    bottom = -Infinity;
  let bytes = 0;
  for (const d of paths) {
    if (d === "M0 0") continue;
    bytes += d.length;
    if (bytes > 128 * 1024) return;
    for (const match of d.matchAll(/(?:^| )[MC]?([^, ]+),([^z ]+)/g)) {
      const u = Number(match[1]);
      const v = Number(match[2]);
      x = Math.min(x, u);
      y = Math.min(y, v);
      right = Math.max(right, u);
      bottom = Math.max(bottom, v);
    }
  }
  if (![x, y, right, bottom].every(Number.isFinite)) return;
  return {
    x: x - padding,
    y: y - padding,
    width: Math.ceil(right - x + 2 * padding),
    height: Math.ceil(bottom - y + 2 * padding),
  };
}

export function singlePath(group: SvgNode, poses: Map<SvgNode, Pose>) {
  let node = group.children.length === 1 ? group.children[0] : undefined;
  while (node) {
    const pose = poses.get(node);
    if (!pose) return;
    const [track] = pose.tracks;
    if (
      node.tag === "path" &&
      pose.tracks.length === 1 &&
      track &&
      (track.attribute === "d" || track.attribute === "stroke-dashoffset")
    )
      return { path: node, track };
    if (node.tag !== "g" || node.children.length !== 1 || !plainGroup(pose)) return;
    node = node.children[0];
  }
}

// An odd-length dash list repeats twice before the pattern starts over.
// Keep the first authored offset for each phase, including negative phases.
function dashPeriod(path: SvgNode) {
  const value = path.get("stroke-dasharray");
  if (typeof value !== "string") return;
  const lengths = value.split(" ").map(Number);
  if (lengths.some((v) => !Number.isFinite(v) || v < 0)) return;
  return lengths.reduce((sum, v) => sum + v, 0) * (lengths.length % 2 ? 2 : 1);
}

function poses(track: Track, period?: number) {
  const unique = new Map<string, number>();
  const indices: number[] = [];
  for (const value of track.values) {
    if (!value) return;
    let index = unique.get(value);
    if (period && index === undefined) {
      // Offsets can round independently when exported as floats. Compare
      // against the original phase, never against the preceding frame.
      for (const [first, tile] of unique) {
        const delta = Number(value) - Number(first);
        const error = delta - Math.round(delta / period) * period;
        if (Math.abs(error) <= Math.min(1e-5, period * 1e-4)) {
          index = tile;
          break;
        }
      }
    }
    if (index === undefined) {
      if (unique.size >= 160) return;
      index = unique.size;
      unique.set(value, index);
    }
    indices.push(index);
  }
  if (period && unique.size * 2 > indices.length) return;
  return { unique, indices };
}

// Only use independent, solid-color contours. Offsets reuse the original
// path, so each tile holds just a number instead of another path string.
export function localAtlas(path: SvgNode, track: Track, size: Size, parent: number, scale: number) {
  if (path.get("mask") || path.get("clip-path") || path.get("transform")) return;
  const paints = [path.get("fill"), path.get("stroke")].filter(Boolean);
  if (!paints.length || paints.some((paint) => !String(paint).startsWith("rgb("))) return;

  const dash = track.attribute === "stroke-dashoffset";
  const period = dash ? dashPeriod(path) : undefined;
  const d = path.get("d");
  if (dash && (!period || typeof d !== "string")) return;
  const sequence = poses(track, period);
  if (!sequence) return;
  const { unique, indices } = sequence;
  const cell = pathBounds(path, dash ? [String(d)] : unique.keys(), scale);
  if (!cell) return;
  const result = localGrid(unique.size, cell, size, scale, parent);
  if (!result) return;
  for (const [value, index] of unique) {
    if (value === "M0 0") continue;
    const node = track.node;
    result.sheet.tiles[index]?.paths.push(dash ? { node, offset: value } : { node, d: value });
  }
  const solidFill = !dash && path.get("fill") && !path.get("stroke");
  const dashedStroke =
    dash && path.get("stroke") && !path.get("fill") && Number(path.get("stroke-width")) > 0;
  if ((solidFill || dashedStroke) && path.get("opacity") == null && !path.get("style")) {
    result.sheet.contour = {
      node: track.node,
      x: cell.x / size.width,
      y: cell.y / size.height,
      width: cell.width / size.width,
      height: cell.height / size.height,
      starts: track.starts.every((frame, i) => frame === i) ? undefined : track.starts,
      order: indices,
    };
  }
  return result.reveal(track.starts, indices);
}

export function localGrid(
  count: number,
  cell: Size & { x: number; y: number },
  size: Size,
  scale: number,
  parent: number,
) {
  if (!(scale >= 0.01 && scale <= 32)) return;
  const { sheet, positions } = grid(count, cell, size, true, scale);
  if (sheet.width * sheet.height > 256) return;
  const top = cell.y / size.height;
  const left = cell.x / size.width;
  const right = 1 - (cell.x + cell.width) / size.width;
  const bottom = 1 - (cell.y + cell.height) / size.height;
  const edges = [top, right, bottom, left].map((value) => `${Number((value * 100).toFixed(7))}%`);
  const clip = `inset(${edges.join(" ")})`;
  return {
    sheet,
    reveal(starts: readonly number[], indices?: readonly number[]): Layer[] {
      const values = indices?.map((i) => positions[i] ?? "none") ?? positions;
      return [
        { parent, clip },
        { parent: parent + 1, sheet, transform: { starts, values } },
      ];
    },
  };
}
