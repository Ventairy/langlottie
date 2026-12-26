import { type Clock, Scene, type SvgNode } from "./drawing.js";
import { geometry, pathString } from "./geometry.js";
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
import { matrixString, multiply, scalar, transform } from "./sample.js";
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

function matte(scene: Scene, parent: SvgNode, bounds: Bounds, inverted: boolean) {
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

function hierarchy(layer: Layer, indexed: Map<number, Layer>) {
  const chain: Layer[] = [];
  let ancestor = layer.parent;
  while (ancestor != null) {
    const parent = indexed.get(ancestor);
    if (!parent) throw new Error(`Missing parent layer ${ancestor}`);
    chain.push(parent);
    ancestor = parent.parent;
  }
  return (time: number) => {
    let matrix = transform(layer.ks, time);
    for (const parent of chain) matrix = multiply(transform(parent.ks, time), matrix);
    return matrixString(matrix);
  };
}

function visible(layer: Layer, time: number) {
  return time >= layer.ip && time < layer.op;
}

function localClock(layer: Layer & Precomposition, parent: Clock, fps: number): Clock {
  return (frame) => {
    const time = parent(frame);
    if (time === null || !visible(layer, time)) return null;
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

  constructor(model: Composition) {
    this.scene = new Scene(model.w, model.h);
    this.fps = model.fr;
    this.fonts = new Map(model.fonts?.list.map((font) => [font.fName, font]));
    this.assets = new Map(model.assets.map((asset) => [asset.id, asset]));
    for (const asset of model.assets) if ("p" in asset) validateImage(asset);
  }

  draw(parent: SvgNode, bounds: Bounds, layers: Layer[], clock: Clock) {
    const indexed = new Map<number, Layer>();
    for (const layer of layers) if (layer.ind != null) indexed.set(layer.ind, layer);

    // Lottie stores frontmost first. A track matte consumes the preceding
    // layer as a stencil and never draws it a second time.
    for (let index = layers.length - 1; index >= 0; index--) {
      const layer = layers[index];
      if (!layer) throw new Error(`Missing layer ${index}`);
      if (!layer.tt) {
        this.#layer(layer, parent, indexed, clock);
        continue;
      }
      const source = layers[--index];
      if (!source) throw new Error("Missing matte layer");
      const { target, stencil } = matte(this.scene, parent, bounds, layer.tt === 2);
      this.#layer(source, stencil, indexed, clock);
      this.#layer(layer, target, indexed, clock);
    }
  }

  #layer(layer: Layer, container: SvgNode, indexed: Map<number, Layer>, clock: Clock) {
    // Null layers participate only in the parent chain.
    if (layer.ty === 3) return;
    const placement = hierarchy(layer, indexed);
    const group = container.add(
      "g",
      {
        style: (time) => (visible(layer, time) ? "display: block;" : "display: none;"),
        transform: (time) => (visible(layer, time) ? placement(time) : null),
        opacity: (time) => (visible(layer, time) ? scalar(layer.ks?.o, time, 100) / 100 : null),
      },
      clock,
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
        this.draw(content, { w, h }, asset.layers, localClock(layer, clock, this.fps));
      }
    }
  }
}

export function render(model: Composition) {
  const frames = Math.floor(model.op - model.ip);
  if (frames < 1 || frames > 36_000) throw new RangeError("Expected between 1 and 36000 frames");
  const renderer = new CompositionRenderer(model);
  const root = renderer.scene.root.add("g");
  renderer.scene.clip(root, model.w, model.h);
  renderer.draw(root, model, model.layers, (frame) => frame + model.ip);
  return renderer.scene.compile(frames, model.fr);
}
