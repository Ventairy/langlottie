import type { SvgNode } from "../drawing.js";
import type { Track } from "../runtime.js";
import { localGrid, pathBounds } from "./atlas.js";
import type { Pose, Size } from "./plan.js";

const properties = new Set([
  "d",
  "stroke-width",
  "stroke",
  "stroke-opacity",
  "fill",
  "fill-opacity",
]);

function bounds(path: SvgNode, tracks: Track[], scale: number) {
  if (path.tag !== "path" || path.get("transform") || path.get("mask") || path.get("clip-path"))
    return;
  for (const track of tracks) {
    if (!properties.has(track.attribute) || track.values.includes(null)) return;
  }
  const values = (name: string) => tracks.find((t) => t.attribute === name)?.values;
  for (const name of ["stroke", "fill"]) {
    const paint = path.get(name);
    if (paint && !(values(name) ?? [String(paint)]).every((v) => v?.startsWith("rgb("))) return;
  }
  const geometry = values("d");
  const d = path.get("d");
  if (!geometry && typeof d !== "string") return;
  const widths = values("stroke-width");
  return pathBounds(
    path,
    geometry?.map(String) ?? [String(d)],
    scale,
    widths && Math.max(...widths.map(Number)),
  );
}

// Paint and geometry can change at different times. Only draw another
// tile when at least one channel changes. Keep overlapping strokes in
// paint order, including the faint outer strokes of a glow.
export function contourAtlas(
  group: SvgNode,
  poses: Map<SvgNode, Pose>,
  size: Size,
  parent: number,
  scale: number,
) {
  if (!group.children.length || group.children.length > 6) return;
  const tracks: Track[] = [];
  let x = Infinity;
  let y = Infinity;
  let right = -Infinity;
  let bottom = -Infinity;
  for (const path of group.children) {
    const pose = poses.get(path);
    if (!pose?.tracks.length || pose.reference) return;
    const box = bounds(path, pose.tracks, scale);
    if (!box) return;
    x = Math.min(x, box.x);
    y = Math.min(y, box.y);
    right = Math.max(right, box.x + box.width);
    bottom = Math.max(bottom, box.y + box.height);
    tracks.push(...pose.tracks);
  }
  if (!tracks.some((t) => t.attribute === "d")) return;
  const starts = [...new Set(tracks.flatMap((t) => t.starts))].sort((a, b) => a - b);
  if (starts.length > 48 || starts.length * group.children.length > 200) return;
  const cell = { x, y, width: Math.ceil(right - x), height: Math.ceil(bottom - y) };
  const grid = localGrid(starts.length, cell, size, scale, parent);
  if (!grid) return;
  let bytes = 0;
  for (const [index, tile] of grid.sheet.tiles.entries()) {
    const frame = starts[index] ?? 0;
    const paths = new Map<number, Record<string, string>>();
    for (const track of tracks) {
      let key = 0;
      while ((track.starts[key + 1] ?? Infinity) <= frame) key++;
      const value = track.values[key];
      if (!value) return;
      bytes += value.length;
      if (bytes > 65536) return;
      let attributes = paths.get(track.node);
      if (!attributes) {
        attributes = {};
        paths.set(track.node, attributes);
      }
      attributes[track.attribute] = value;
    }
    for (const [node, attributes] of paths) {
      if (attributes.d !== "M0 0") tile.paths.push({ node, attributes });
    }
  }
  return { layers: grid.reveal(starts), tracks };
}
