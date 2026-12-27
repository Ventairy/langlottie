import { availablePixels, sheetPixels } from "./budget.js";
import type { LayerSource } from "./compositor.js";

export type Rendering = "layers" | "contours" | "svg";

interface Request {
  readonly effects: number;
  readonly layers: () => LayerSource | undefined;
  readonly prepare: (mode: Rendering, area: DOMRectReadOnly) => void;
}

// A large batch of effects adds compositor work even for unchanged poses.
const effectBudget = 48;
// Bound the additional transforms around paths painted on demand.
const contourEffectBudget = 24;
// Curved clipping requires additional intermediate surfaces per player.
const clippedPlayerBudget = 2;
const waiting = new Map<Element, Set<Request>>();
let observer: IntersectionObserver | undefined;

interface Group {
  items: [Request, DOMRectReadOnly][];
  effects: number;
  clips: number;
  pixels: number;
}

function receive(entries: IntersectionObserverEntry[]) {
  const latest = new Map(entries.map((entry) => [entry.target, entry]));
  const batch = new Map<LayerSource, Group>();
  for (const [target, entry] of latest) {
    const requests = waiting.get(target);
    if (!requests || !entry.isIntersecting) continue;
    observer?.unobserve(target);
    waiting.delete(target);
    const area = entry.boundingClientRect;
    for (const item of requests) {
      const layers = item.layers();
      if (!layers || !item.effects) {
        item.prepare("layers", area);
        continue;
      }
      const pixels = layers.atlas ? sheetPixels(layers.atlas, area) : 0;
      if (pixels === Infinity && !layers.contours) {
        item.prepare("svg", area);
        continue;
      }
      let group = batch.get(layers);
      if (!group) {
        group = { items: [], pixels: 0, effects: 0, clips: 0 };
        batch.set(layers, group);
      }
      group.items.push([item, area]);
      group.pixels += pixels;
      group.effects += item.effects;
      if (layers.shape) group.clips++;
    }
    requests.clear();
  }
  // Prefer small surfaces and keep copies of one timeline together. A
  // complex illustration can fall back without forcing the whole grid to
  // run on the main thread or making identical players load both modules.
  let pixels = availablePixels();
  let effects = effectBudget;
  let clips = clippedPlayerBudget;
  let contours = contourEffectBudget;
  for (const [layers, group] of [...batch].sort((a, b) => a[1].pixels - b[1].pixels)) {
    let mode: Rendering = "svg";
    if (group.effects <= effects && group.clips <= clips && group.pixels <= pixels) {
      mode = "layers";
      effects -= group.effects;
      pixels -= group.pixels;
    } else if (layers.contours && group.clips <= clips) {
      const size = layers.contours;
      const cost = group.items.reduce((sum, [, area]) => sum + sheetPixels(size, area), 0);
      const transforms = Math.max(
        group.items.length,
        group.effects - size.cells.length * group.items.length,
      );
      if (cost <= pixels && transforms <= contours) {
        mode = "contours";
        contours -= transforms;
        pixels -= cost;
      }
    }
    if (mode !== "svg") clips -= group.clips;
    for (const [item, area] of group.items) item.prepare(mode, area);
  }
}

// Several players may follow the same target. Extend the viewport and
// nested scroll containers for preloading only, never for playback.
export function preload(target: Element, signal: AbortSignal, request: Request) {
  observer ??= new IntersectionObserver(receive, { rootMargin: "1000px", scrollMargin: "1000px" });
  let group = waiting.get(target);
  if (!group) {
    group = new Set();
    waiting.set(target, group);
    observer.observe(target);
  }
  group.add(request);
  signal.addEventListener("abort", () => {
    const current = waiting.get(target);
    if (current?.delete(request) && !current.size) {
      waiting.delete(target);
      observer?.unobserve(target);
    }
  });
}
