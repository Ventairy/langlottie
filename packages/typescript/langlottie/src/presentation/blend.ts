import type { Scene, SvgNode } from "../drawing.js";
import type { Track } from "../runtime.js";
import type { Pose } from "./plan.js";

export interface Blend {
  readonly colors: { node: number; attribute: string; value: string }[];
  readonly offset: number[];
  readonly opacity: number[];
}

// A cross-fade draws two copies of the same vector artwork. Do not duplicate
// textures, large subtrees or artwork whose paint contributes to a mask.
function smallVector(scene: Scene, poses: Map<SvgNode, Pose>) {
  let remaining = 64;
  function visit(node: SvgNode, definition = false): boolean {
    if (--remaining < 0 || node.tag === "image" || node.tag === "text" || node.tag === "mask")
      return false;
    // The overlay reuses fixed definitions. Only gradient stops are copied
    // and recolored, never paint on a path shared through <use>.
    if (definition && node.tag !== "stop" && poses.get(node)?.tracks.length) return false;
    return node.children.every((child) => visit(child, definition || node.tag === "defs"));
  }
  return visit(scene.root);
}

function rgb(value: string | null) {
  if (!value?.startsWith("rgb(")) return;
  const channels = value.slice(4, -1).split(",").map(Number);
  if (channels.length === 3 && channels.every(Number.isFinite)) return channels;
}

function ramp(track: Track) {
  if (!["fill", "stroke", "stop-color"].includes(track.attribute)) return;
  const samples: number[][] = [];
  for (const value of track.values) {
    const channels = rgb(value);
    if (!channels) return;
    samples.push(channels);
  }
  const start = samples[0];
  const end = samples.at(-1);
  if (!start || !end) return;
  const delta = end.map((channel, i) => channel - (start[i] ?? 0));
  return { track, samples, start, delta, key: 0 };
}

// Resolve the shared mix from the most informative channel. Check *every*
// authored step against the end colors, allowing one 8-bit rounding level.
// Independent curves, overshoots and hue changes stay on the SVG timeline.
export function blend(
  scene: Scene,
  poses: Map<SvgNode, Pose>,
  tracks: readonly Track[],
  frames: number,
): Blend | undefined {
  if (!tracks.length || !smallVector(scene, poses)) return;
  const colors: Blend["colors"] = [];
  const ramps = [];
  let range = 0;
  let channel = 0;
  let driver: ReturnType<typeof ramp>;
  for (const track of tracks) {
    const next = ramp(track);
    const value = track.values.at(-1);
    if (!next || !value) return;
    colors.push({ node: track.node, attribute: track.attribute, value });
    ramps.push(next);
    for (const [i, d] of next.delta.entries()) {
      if (Math.abs(d) > Math.abs(range)) {
        driver = next;
        range = d;
        channel = i;
      }
    }
  }
  if (!driver || Math.abs(range) < 2) return;
  const offset: number[] = [];
  const opacity: number[] = [];
  const boundaries = [...new Set(tracks.flatMap((t) => t.starts))].sort((a, b) => a - b);
  for (const frame of boundaries) {
    for (const step of ramps) if (step.track.starts[step.key + 1] === frame) step.key++;
    const current = driver.samples[driver.key]?.[channel];
    const initial = driver.start[channel];
    if (current === undefined || initial === undefined) return;
    const mix = (current - initial) / range;
    if (mix < 0 || mix > 1) return;
    for (const { samples, key, start, delta } of ramps) {
      const color = samples[key];
      if (
        !color?.every(
          (v, i) => Math.abs(Math.round((start[i] ?? 0) + mix * (delta[i] ?? 0)) - v) <= 1,
        )
      )
        return;
    }
    if (mix === opacity.at(-1)) continue;
    offset.push(frame / frames);
    opacity.push(mix);
  }
  offset.push(1);
  opacity.push(1);
  return { colors, offset, opacity };
}
