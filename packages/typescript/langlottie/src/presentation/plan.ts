import type { Scene, SvgNode } from "../drawing.js";
import type { Path } from "../geometry.js";
import type { Extent } from "../matte.js";
import type { Timeline, Track } from "../runtime.js";
import { matrixString } from "../sample.js";
import { localAtlas, pathAtlas, singlePath } from "./atlas.js";
import { type Blend, blend } from "./blend.js";
import { contourAtlas } from "./contours.js";
import { type Drawing, drawing, join, type Keys, type Layer } from "./keyframes.js";
import { line } from "./line.js";
import {
  cssMatte,
  cssTransform,
  inset,
  insideClip,
  type Motion,
  matrix,
  rebase,
  relativeMotion,
  stretch,
} from "./transform.js";

export interface Size {
  width: number;
  height: number;
}
export type Clip = Size | { path: SvgNode; contour: Path; extent?: Extent };
export interface Pose {
  initial: Record<string, string>;
  reference: boolean;
  tracks: Track[];
  descendants: boolean;
}

/** Instructions for moving independent drawings on the browser compositor.
 * A source is a path of child indices from the root composition group. */
export interface LayerPlan extends Timeline {
  readonly layers: readonly Drawing[];
  readonly blend?: Blend;
  readonly aspectRatio?: number;
}

function transforms(motion: Motion, size: Size, output = 1, input = 1): Keys {
  return {
    starts: motion.starts,
    values: motion.values.map((v) => cssTransform(rebase(v, output, input), size)),
  };
}

function alpha(pose: Pose): Keys | undefined {
  const display = pose.tracks.find((t) => t.attribute === "style");
  const opacity = pose.tracks.find((t) => t.attribute === "opacity");
  if (!display && !opacity) return;
  const show: Keys = display
    ? {
        starts: display.starts,
        values: display.values.map((s) => (s === "display: none;" ? "0" : "1")),
      }
    : { starts: [0], values: [pose.initial.style === "display: none;" ? "0" : "1"] };
  const alpha: Keys = opacity
    ? { starts: opacity.starts, values: opacity.values.map((value) => value ?? "1") }
    : { starts: [0], values: [pose.initial.opacity ?? "1"] };
  return join(show, alpha, (visible, value) => (visible === "1" ? value : "0"));
}

// A leaf stays a single SVG drawing. Its reference pose is baked into the
// drawing, so that only motion relative to it reaches the compositor.
function placeDrawing(
  layer: Layer,
  path: number[],
  pose: Pose,
  track: Track | undefined,
  size: Size,
  frames: number,
  units: number,
  clip?: Motion,
) {
  layer.source = path;
  if (!track) {
    if (units !== 1) layer.anchor = matrixString(rebase(matrix(pose.initial.transform), units));
    if (!clip) return true;
    const undo = insideClip({ starts: [0], values: [matrix(null)] }, clip);
    if (!undo) return false;
    layer.transform = transforms(undo, size);
    return true;
  }
  const movement = relativeMotion(track, frames);
  if (!movement) return false;
  const motion = clip ? insideClip(movement.motion, clip) : movement.motion;
  if (!motion) return false;
  layer.anchor = matrixString(rebase(movement.base, units));
  layer.transform = transforms(motion, size, units, units);
  return true;
}

// When a group has moving children it becomes an HTML container. Keep its
// own fixed transform, clip and opacity alongside the animated properties.
function placeGroup(
  layer: Layer,
  pose: Pose,
  track: Track | undefined,
  clip: Size | undefined,
  size: Size,
  units = 1,
  childUnits = 1,
) {
  if (pose.initial["clip-path"] && !clip) return false;
  if (clip)
    layer.clip = inset({ width: clip.width * childUnits, height: clip.height * childUnits }, size);
  if (track || pose.initial.transform || units !== childUnits) {
    const motion = track
      ? { starts: track.starts, values: track.values.map(matrix) }
      : { starts: [0], values: [matrix(pose.initial.transform)] };
    layer.transform = transforms(motion, size, units, childUnits);
  }
  if (!layer.opacity) {
    if (pose.initial.style === "display: none;") return false;
    if (pose.initial.opacity && pose.initial.opacity !== "1")
      layer.opacity = { starts: [0], values: [pose.initial.opacity] };
  }
  return true;
}

class Presentation {
  readonly layers: Layer[] = [];
  readonly placed = new Set<Track>();
  readonly #size: Size;
  readonly #frames: number;
  readonly #poses: Map<SvgNode, Pose>;

  constructor(size: Size, poses: Map<SvgNode, Pose>, frames: number) {
    this.#size = size;
    this.#frames = frames;
    this.#poses = poses;
  }

  #stencil(clip: Exclude<Clip, Size>, layer: Layer) {
    const stencil = this.#poses.get(clip.path);
    if (stencil?.tracks.length !== 1) return;
    const [track] = stencil.tracks;
    if (track?.attribute !== "transform") return;
    const movement = relativeMotion(track, this.#frames);
    if (!movement) return;
    this.placed.add(track);
    Object.assign(layer, cssMatte(clip, this.#size, movement.base));
    layer.transform = transforms(movement.motion, this.#size);
    return movement.motion;
  }

  #path(node: SvgNode, index: number, scale: number): Layer[] | undefined {
    const segment = singlePath(node, this.#poses);
    if (segment) {
      const { path, track } = segment;
      const parts =
        line(path, track, this.#size, index) ?? localAtlas(path, track, this.#size, index, scale);
      if (parts) this.placed.add(track);
      return parts;
    }
    // A precomposition often centers a morphing path in a fixed group.
    // Preserve that local origin when moving the sheet to its own layer.
    const child = node.children.length === 1 ? node.children[0] : undefined;
    if (child?.tag === "g") {
      const pose = this.#poses.get(child);
      if (!pose || pose.tracks.length || pose.initial.mask || child.clip) return;
      const layer: Layer = { parent: index };
      if (!placeGroup(layer, pose, undefined, undefined, this.#size)) return;
      const inner = this.#path(child, index + 1, scale * stretch(pose.initial.transform));
      return inner && [layer, ...inner];
    }
    const contours = contourAtlas(node, this.#poses, this.#size, index, scale);
    if (contours) for (const track of contours.tracks) this.placed.add(track);
    return contours?.layers;
  }

  visit(
    node: SvgNode,
    path: number[],
    parent?: number,
    inheritedScale = 1,
    clipMotion?: Motion,
    units = 1,
  ): boolean {
    if (this.layers.length >= 48) return false;
    if (node.tag !== "g") {
      if (clipMotion) return false;
      this.layers.push({ parent, source: path });
      return true;
    }
    const pose = this.#poses.get(node);
    if (!pose) return false;
    const index = this.layers.length;
    const layer: Layer = { parent, opacity: alpha(pose) };
    this.layers.push(layer);
    for (const t of pose.tracks) this.placed.add(t);

    const track = pose.tracks.find((t) => t.attribute === "transform");
    const scale =
      inheritedScale *
      (track ? Math.max(...track.values.map(stretch)) : stretch(pose.initial.transform));
    const parts = !clipMotion && !pose.descendants && this.#path(node, index, scale);
    if (!parts && !pose.descendants)
      return placeDrawing(layer, path, pose, track, this.#size, this.#frames, units, clipMotion);
    if (pose.initial.mask) return false;

    const clip = node.clip;
    if (clip && "path" in clip) {
      const [child] = node.children;
      if (pose.tracks.length || node.children.length !== 1 || !child) return false;
      const placement = clip.path.get("transform");
      if (typeof placement === "string") {
        Object.assign(layer, cssMatte(clip, this.#size, matrix(placement)));
        if (clipMotion) return false;
        return this.visit(child, [...path, 0], index, scale);
      }
      const motion = this.#stencil(clip, layer);
      if (!motion) return false;
      if (clipMotion) {
        const relative = insideClip(motion, clipMotion);
        if (!relative) return false;
        layer.transform = transforms(relative, this.#size);
      }
      return this.visit(child, [...path, 0], index, scale, motion);
    }

    // A large precomposition can occupy only a few pixels. Bound its
    // drawing and clip together at their largest projected scale, while
    // leaving masks and prepacked sheets in their original coordinate space.
    const childUnits =
      clip &&
      !parts &&
      scale > 0 &&
      scale < 0.5 &&
      (clip.width > this.#size.width || clip.height > this.#size.height) &&
      node.children.every((child) => child.tag === "g" && !child.clip)
        ? scale
        : 1;
    if (clipMotion || !placeGroup(layer, pose, track, clip, this.#size, units, childUnits))
      return false;
    if (parts) {
      if (this.layers.length + parts.length > 48) return false;
      this.layers.push(...parts);
      return true;
    }
    if (
      !node.children.every((child, i) =>
        this.visit(child, [...path, i], index, scale, undefined, childUnits),
      )
    )
      return false;
    // A single child can absorb its parent's visibility gate without affecting
    // the overlap of translucent siblings.
    const child = this.layers[index + 1];
    if (node.children.length === 1 && layer.opacity && child?.opacity) {
      child.opacity = join(layer.opacity, child.opacity, (a, b) => String(Number(a) * Number(b)));
      layer.opacity = undefined;
    }
    return true;
  }
}

// A rejected plan never changes the SVG or its ordinary playback timeline.
export function planLayers(
  scene: Scene,
  poses: Map<SvgNode, Pose>,
  timeline: Timeline,
): LayerPlan | undefined {
  const { frames, fps, tracks } = timeline;
  if (!tracks.length || tracks.length > 64) return;
  if (tracks.reduce((n, t) => n + t.starts.length, 0) > 4096) return;
  const aspectRatio = scene.width / scene.height;
  const atlas = pathAtlas(scene, poses, timeline);
  if (atlas) return { frames, fps, tracks: [], layers: [drawing(atlas, frames)], aspectRatio };

  const plan = new Presentation(scene, poses, frames);
  const root = scene.root.children[1];
  if (!root?.children.every((node, i) => plan.visit(node, [i]))) return;
  const residual = tracks.filter((t) => !plan.placed.has(t));
  const layers = plan.layers.map((layer) => drawing(layer, frames));
  const sheets = layers.filter((layer) => layer.sheet);
  if (sheets.length) {
    if (residual.length || sheets.length > 4) return;
    return { frames, fps, tracks: [], layers, aspectRatio };
  }
  const palette = layers.length <= 4 ? blend(scene, poses, residual, frames) : undefined;
  if (palette) return { frames, fps, tracks: [], layers, blend: palette };
  if (!plan.placed.size) return;
  // Frequent SVG updates can negate the benefit of splitting into layers.
  if (residual.length) {
    const changed = new Set(residual.flatMap((t) => t.starts));
    if (changed.size > frames * 0.5 || residual.some((t) => t.attribute === "transform")) return;
  }
  return { frames, fps, tracks: residual, layers };
}
