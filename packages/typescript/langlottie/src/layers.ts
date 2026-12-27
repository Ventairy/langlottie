import { type Clock, Scene, type SvgNode } from "./drawing.js";
import { geometry, pathString } from "./geometry.js";
import { clipMatte, matte } from "./matte.js";
import type {
  Asset,
  Bounds,
  Composition,
  Font,
  ImageAsset,
  Layer,
  Mask,
  Precomposition,
} from "./model.js";
import { hierarchy, matrix, type Placement, placement, sharedMotion } from "./placement.js";
import { animated, scalar } from "./sample.js";
import { shapes } from "./shapes.js";
import { text } from "./text.js";

function validateImage(asset: ImageAsset) {
  const url = asset.p;
  const prefix = "data:image/webp;base64,";
  const data = url.slice(prefix.length);
  const bytes = Buffer.from(data, "base64");
  if (
    !url.startsWith(prefix) ||
    !/^[a-zA-Z0-9+/]+=*$/.test(data) ||
    bytes.length < 20 ||
    bytes.toString("latin1", 0, 4) !== "RIFF" ||
    bytes.toString("latin1", 8, 12) !== "WEBP" ||
    bytes.readUInt32LE(4) + 8 !== bytes.length
  ) {
    throw new Error(`Invalid embedded WebP at asset ${asset.id}`);
  }
}

function mask(scene: Scene, group: SvgNode, masks: Mask[]) {
  const id = scene.id();
  const paths = scene.definition("clipPath", { id });
  for (const mask of masks) {
    const path = geometry({ ty: "sh", ks: mask.pt }, 0);
    paths.add("path", { d: pathString(path) });
  }
  group.set("clip-path", `url(#${id})`);
}

function visible(layer: Layer, time: number) {
  return time >= layer.ip && time < layer.op;
}

function activeClock(layer: Layer, parent: Clock): Clock {
  return (frame) => {
    const time = parent(frame);
    return time !== null && visible(layer, time) ? time : null;
  };
}

function localClock(layer: Layer & Precomposition, parent: Clock, fps: number): Clock {
  return (frame) => {
    const time = parent(frame);
    if (time === null) return null;
    if (!layer.tm) return (time - layer.st) / layer.sr;
    // Remapped time is in seconds. The out-point is exclusive.
    const mapped = scalar(layer.tm, time) * fps;
    return mapped === layer.op ? mapped - 1 : mapped;
  };
}

class CompositionRenderer {
  readonly scene: Scene;
  readonly fonts: Map<string, Font>;
  readonly assets: Map<string, Asset>;
  readonly fps: number;
  readonly #rootTime: (frame: number) => number;
  readonly #lastTime: number;
  readonly #frames: number;

  constructor(model: Composition, frames: number) {
    this.#frames = frames;
    this.#rootTime = (frame) => frame + model.ip;
    this.#lastTime = this.#rootTime(frames - 1);
    this.scene = new Scene(model.w, model.h);
    this.fps = model.fr;
    this.fonts = new Map(model.fonts?.list.map((font) => [font.fName, font]));
    this.assets = new Map(model.assets.map((asset) => [asset.id, asset]));
    for (const asset of model.assets) if ("p" in asset) validateImage(asset);
  }

  draw(parent: SvgNode, bounds: Bounds, layers: Layer[], clock: Clock = this.#rootTime) {
    const indexed = new Map<number, Layer>();
    for (const layer of layers) if (layer.ind != null) indexed.set(layer.ind, layer);

    // Lottie stores frontmost first. A track matte consumes the preceding
    // layer as a stencil and never draws it a second time.
    for (let index = layers.length - 1; index >= 0; index--) {
      const layer = layers[index];
      if (!layer) throw new Error(`Missing layer ${index}`);
      const shared = sharedMotion(layers, index, indexed);
      if (shared) {
        const { owner, front } = shared;
        const transform = placement(hierarchy(owner, indexed));
        const group = parent.add("g", { transform }, clock);
        group.motionGroup = clock === this.#rootTime;
        for (let i = index; i >= front; i--) {
          const member = layers[i];
          if (member) this.#layer(member, group, clock, member === owner ? null : matrix(member));
        }
        index = front;
        continue;
      }
      if (!layer.tt) {
        this.#layer(layer, parent, clock, hierarchy(layer, indexed));
        continue;
      }
      const source = layers[--index];
      if (!source) throw new Error("Missing matte layer");
      const clip = clipMatte(
        this.scene,
        parent,
        source,
        layer,
        indexed,
        bounds,
        clock,
        this.#frames,
      );
      if (clip) {
        this.#layer(layer, clip, clock, hierarchy(layer, indexed));
        continue;
      }
      const { target, stencil } = matte(this.scene, parent, bounds, layer.tt === 2);
      this.#layer(source, stencil, clock, hierarchy(source, indexed));
      this.#layer(layer, target, clock, hierarchy(layer, indexed));
    }
  }

  #layer(layer: Layer, container: SvgNode, clock: Clock, pose: Placement | null) {
    // Null layers participate only in the parent chain.
    if (layer.ty === 3) return;
    const transform = pose && placement(pose);
    const alpha = layer.ks?.o;
    // Nested clocks can stop or reverse. Only the root is guaranteed to
    // advance through the entire interval in source-frame order.
    const entire =
      clock === this.#rootTime && layer.ip <= this.#rootTime(0) && layer.op > this.#lastTime;
    const display = (time: number) => (visible(layer, time) ? "display: block;" : "display: none;");
    const opacity = (time: number) => scalar(alpha, time, 100) / 100;
    // Only visibility itself follows the enclosing clock. Skip every hidden
    // sample of the layer, its descendants and their paint definitions.
    const active = entire ? clock : activeClock(layer, clock);
    const group = container.add(
      "g",
      {
        style: entire ? "display: block;" : { clock, sample: display },
        transform,
        opacity: animated(alpha) ? opacity : opacity(0),
      },
      active,
    );
    if (layer.masksProperties?.length) mask(this.scene, group, layer.masksProperties);

    switch (layer.ty) {
      case 4:
        return shapes(this.scene, group, layer.shapes ?? []);
      case 5:
        return text(group, layer, this.fonts);
      case 2: {
        const asset = this.assets.get(layer.refId);
        if (!asset || !("p" in asset)) throw new Error(`Missing image ${layer.refId}`);
        group.add("image", {
          width: asset.w,
          height: asset.h,
          preserveAspectRatio: "xMidYMid slice",
          href: asset.p,
        });
        return;
      }
      case 0: {
        const asset = this.assets.get(layer.refId);
        const w = layer.w ?? asset?.w;
        const h = layer.h ?? asset?.h;
        if (!asset || !("layers" in asset) || !w || !h) {
          throw new Error(`Invalid composition ${layer.refId}`);
        }
        const content = layer.masksProperties?.length ? group.add("g") : group;
        this.scene.clip(content, w, h);
        this.draw(content, { w, h }, asset.layers, localClock(layer, active, this.fps));
      }
    }
  }
}

export function render(model: Composition, layers = false) {
  const frames = Math.floor(model.op - model.ip);
  if (frames < 1 || frames > 36_000) throw new RangeError("Expected between 1 and 36000 frames");
  const renderer = new CompositionRenderer(model, frames);
  const root = renderer.scene.root.add("g");
  renderer.scene.clip(root, model.w, model.h);
  renderer.draw(root, model, model.layers);
  return renderer.scene.compile(frames, model.fr, layers);
}
