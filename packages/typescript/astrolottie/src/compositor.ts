import type { LayerPlan } from "langlottie";
import { createRenderer } from "langlottie/runtime";
import { canIsolate, canSizeLayers, sizeLayers } from "./artwork.js";
import { atlas } from "./atlas.js";
import { endColors } from "./blend.js";
import type { ContourSize, SheetSize } from "./budget.js";
import type { Surface } from "./clock.js";
import type { paintContours } from "./contours.js";
import { animate } from "./effects.js";

export interface LayerSource {
  load: () => Promise<{ default: LayerPlan; holds?: readonly number[] }>;
  shape: boolean;
  blend: boolean;
  atlas?: SheetSize;
  contours?: ContourSize;
}

export function supported(source: LayerSource) {
  return !!(
    typeof window.KeyframeEffect === "function" &&
    typeof window.Animation === "function" &&
    typeof WeakRef === "function" &&
    canIsolate() &&
    window.CSS?.supports("overflow", "clip") &&
    canSizeLayers() &&
    (!source.blend || window.CSS.supports("mix-blend-mode", "plus-lighter")) &&
    (!source.shape || window.CSS.supports("clip-path", "polygon(evenodd,0 0,100% 0,100% 100%)"))
  );
}

// A rigid drawing moves as an HTML layer. Animating its SVG transform directly
// can still trigger layout at every refresh in Android WebView.
function box(parent: HTMLElement, className: string) {
  const child = document.createElement("div");
  child.className = className;
  parent.append(child);
  return child;
}

function subtree(node: Element, path: readonly number[]) {
  let target = node;
  for (const index of path) {
    const child = target.children[index];
    if (!child) throw new Error("Timeline and SVG do not match");
    target = child;
  }
  return target;
}

type Layer = LayerPlan["layers"][number];

function styleLayer(plane: HTMLElement, layer: Layer, { width, height }: SVGRect) {
  if (layer.primitive) {
    const { color, thickness, round } = layer.primitive;
    const part = box(plane, "");
    part.style.position = "absolute";
    part.style.backgroundColor = color;
    part.style.width = round ? `${(thickness * 100) / width}%` : "100%";
    part.style.height = `${(thickness * 100) / height}%`;
    part.style.left = round ? `${(-thickness * 50) / width}%` : "0";
    part.style.top = `${(-thickness * 50) / height}%`;
    if (round) part.style.borderRadius = "50%";
  }
  if (layer.clip) {
    plane.style.clipPath = layer.clip;
    if (!plane.style.clipPath && layer.polygon) plane.style.clipPath = layer.polygon;
    if (!plane.style.clipPath) throw new Error("Unsupported clip path");
  }
  if (layer.transform) plane.style.transform = layer.transform;
  if (layer.opacity) plane.style.opacity = layer.opacity;
  if (layer.anchor) {
    plane.classList.add("anchored");
    plane.style.setProperty("--anchor", layer.anchor);
  }
  if (layer.source && (layer.opacity || layer.animation?.opacity)) plane.classList.add("alpha");
}

interface Slot {
  node: Element;
  placeholder: Comment;
  plane: HTMLElement;
  picture: SVGSVGElement;
  overlay?: { picture: SVGSVGElement; node: Element };
}

export function compose(
  svg: SVGSVGElement,
  plan: LayerPlan,
  rate: number,
  once: boolean,
  contours?: ReturnType<typeof paintContours>,
): Surface {
  // Sheet plans contain no residual SVG tracks.
  const update = contours?.update ?? (plan.tracks.length ? createRenderer(svg, plan) : undefined);
  const scene = svg.lastElementChild;
  if (!scene) throw new Error("Missing composition group");
  const end = plan.blend && endColors(svg, plan.blend);
  const overlay = end?.lastElementChild;
  const bounds = svg.viewBox.baseVal;
  const viewport = document.createElement("div");
  viewport.className = "viewport";
  viewport.style.aspectRatio = `${bounds.width}/${bounds.height}`;
  const clip = box(viewport, "clip");

  const drawings: Slot[] = [];
  const animations: Animation[] = [];
  const timing: OptionalEffectTiming = {
    duration: plan.frames / rate,
    iterations: once ? 1 : Infinity,
    fill: "both",
  };
  const mix = plan.blend && { offset: plan.blend.offset, opacity: plan.blend.opacity.map(String) };
  const fade = plan.blend && {
    offset: plan.blend.offset,
    opacity: plan.blend.opacity.map((value) => String(1 - value)),
  };
  const planes: HTMLElement[] = [];
  for (const layer of plan.layers) {
    const parent = layer.parent === undefined ? clip : planes[layer.parent];
    if (!parent) throw new Error("Invalid plane parent");
    const plane = box(parent, "layer");
    planes.push(plane);
    styleLayer(plane, layer, bounds);
    if (layer.sheet && contours) {
      contours.mount(plane, layer.sheet);
      continue;
    }
    if (layer.sheet) plane.append(atlas(svg, layer.sheet));
    if (layer.animation) animations.push(animate(plane, layer.animation, timing));
    if (!layer.source) continue;
    const picture = drawings.length ? (svg.cloneNode(false) as SVGSVGElement) : svg;
    const slot: Slot = {
      node: subtree(scene, layer.source),
      placeholder: document.createComment(""),
      plane,
      picture,
    };
    if (end && overlay && mix && fade) {
      const copy = drawings.length ? (end.cloneNode(false) as SVGSVGElement) : end;
      slot.overlay = { picture: copy, node: subtree(overlay, layer.source) };
      plane.classList.add("blend");
      animations.push(animate(picture, fade, timing), animate(copy, mix, timing));
    }
    drawings.push(slot);
  }
  // Only detach the poster once all the effects were successfully created.
  // The first SVG keeps all shared definitions.
  // Remember each slot so disconnecting restores the original document order.
  const sizing = sizeLayers(viewport, clip, bounds.width / bounds.height);
  svg.replaceWith(viewport);
  scene.remove();
  overlay?.remove();
  for (const { node, placeholder, plane, picture, overlay } of drawings) {
    node.replaceWith(placeholder);
    picture.append(node);
    plane.append(picture);
    if (overlay) {
      overlay.picture.append(overlay.node);
      plane.append(overlay.picture);
    }
  }
  return {
    update,
    resize: contours?.resize,
    position() {
      const time = animations[0]?.currentTime;
      return typeof time === "number" ? time * rate : undefined;
    },
    play(time, frame) {
      for (const motion of animations) motion.startTime = time - frame / rate;
    },
    show(frame) {
      update?.(frame);
      for (const motion of animations) {
        motion.startTime = null;
        motion.currentTime = (Math.floor(frame) + 0.5) / rate;
      }
    },
    dispose() {
      sizing?.disconnect();
      contours?.dispose();
      for (const motion of animations) motion.cancel();
      for (const { node, placeholder } of drawings) placeholder.replaceWith(node);
      svg.append(scene);
      viewport.replaceWith(svg);
    },
  };
}
