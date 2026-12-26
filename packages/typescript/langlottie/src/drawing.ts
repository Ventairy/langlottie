import type { Track } from "./runtime.js";

type Literal = string | number | null;
type Sample = (time: number) => Literal;
type Value = Literal | Sample;
type Attributes = Record<string, Value>;

// A null time means the enclosing composition is hidden at this frame.
export type Clock = (frame: number) => number | null;

export class SvgNode {
  readonly children: SvgNode[] = [];
  content = "";

  constructor(
    readonly tag: string,
    readonly attributes: Attributes = {},
    readonly clock: Clock = (frame) => frame,
  ) {}

  set(name: string, value: Value) {
    this.attributes[name] = value;
    return this;
  }

  get(name: string): Value | undefined {
    return this.attributes[name];
  }

  add(tag: string, attributes: Attributes = {}, clock = this.clock) {
    const child = new SvgNode(tag, attributes, clock);
    this.children.push(child);
    return child;
  }

  text(value: string) {
    this.content = value;
    return this;
  }
}

function escapeXml(value: string) {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function literal(value: Literal) {
  if (value === null) return null;
  if (typeof value === "number" && !Number.isFinite(value))
    throw new TypeError("Non-finite SVG attribute");
  return String(value);
}

/** Evaluate one attribute at its composition's local time. Only changes
 * after the first visible value need a browser track. */
function sample(value: Sample, clock: Clock, frames: number) {
  const starts: number[] = [];
  const values: (string | null)[] = [];
  let previousTime: number | undefined;
  for (let frame = 0; frame < frames; frame++) {
    const time = clock(frame);
    if (time === null || time === previousTime) continue;
    previousTime = time;
    const current = literal(value(time));
    if (current === values.at(-1)) continue;
    starts.push(values.length ? frame : 0);
    values.push(current);
  }
  return { starts, values };
}

/** A scene shares definitions across nested compositions. Each instance
 * receives a fresh set of IDs when its initial SVG is inlined on the page. */
export class Scene {
  readonly root: SvgNode;
  readonly #defs: SvgNode;
  readonly #clips = new Map<string, string>();
  #nextId = 0;

  constructor(width: number, height: number) {
    this.root = new SvgNode("svg", {
      xmlns: "http://www.w3.org/2000/svg",
      viewBox: `0 0 ${width} ${height}`,
      width,
      height,
      style:
        "width: 100%; height: 100%; transform: translate3d(0,0,0); content-visibility: visible;",
      preserveAspectRatio: "xMidYMid meet",
    });
    this.#defs = this.root.add("defs");
  }

  id() {
    return `__ll_id_${++this.#nextId}`;
  }

  definition(tag: string, attributes?: Attributes, clock?: Clock) {
    return this.#defs.add(tag, attributes, clock);
  }

  clip(target: SvgNode, width: number, height: number) {
    const bounds = `${width}x${height}`;
    let id = this.#clips.get(bounds);
    if (!id) {
      id = this.id();
      this.definition("clipPath", { id }).add("rect", { width, height });
      this.#clips.set(bounds, id);
    }
    target.set("clip-path", `url(#${id})`);
  }

  // Many instances of one composition can share a contour. Keep paints,
  // transforms and animated attributes on each instance. For short paths
  // the definition and two references would cost more than the geometry.
  #sharePaths() {
    const paths = new Map<string, SvgNode[]>();
    function collect(node: SvgNode) {
      const { d } = node.attributes;
      if (node.tag === "path" && typeof d === "string" && d.length > 120) {
        const instances = paths.get(d);
        if (instances) instances.push(node);
        else paths.set(d, [node]);
      }
      for (const child of node.children) collect(child);
    }
    for (const node of this.root.children) if (node !== this.#defs) collect(node);
    const references = new Map<SvgNode, string>();
    for (const [d, instances] of paths) {
      if (instances.length < 2) continue;
      const id = this.id();
      this.definition("path", { id, d });
      for (const instance of instances) references.set(instance, `#${id}`);
    }
    return references;
  }

  compile(frames: number, fps: number) {
    const tracks: Track[] = [];
    const references = this.#sharePaths();
    let index = 0;

    function initialValue(node: SvgNode, attribute: string, value: Value) {
      if (typeof value !== "function") return literal(value);
      const keys = sample(value, node.clock, frames);
      if (keys.starts.length > 1) tracks.push({ node: index, attribute, ...keys });
      return keys.values[0];
    }

    // Emit in document order so the runtime can bind by index without an ID lookup.
    function serialize(node: SvgNode): string {
      const before = tracks.length;
      const href = references.get(node);
      const tag = href ? "use" : node.tag;
      let output = href ? `<use href="${href}"` : `<${tag}`;
      for (const [attribute, value] of Object.entries(node.attributes)) {
        if (href && attribute === "d") continue;
        const first = initialValue(node, attribute, value);
        if (first != null) output += ` ${attribute}="${escapeXml(first)}"`;
      }
      if (tracks.length > before) {
        output += ' data-ll=""';
        index++;
      }
      return `${output}>${escapeXml(node.content)}${node.children.map(serialize).join("")}</${tag}>`;
    }
    return { svg: serialize(this.root), timeline: { frames, fps, tracks } };
  }
}
