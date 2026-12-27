import type { Clock, Scene, SvgNode } from "./drawing.js";
import type { Gradient, Paint, Stroke, Vector } from "./model.js";
import { animated, scalar, segment, vector } from "./sample.js";

// All channels in a validated palette share an easing curve. Read just the
// required channels, even if the packed gradient has hundreds of stops.
function palette(property: Vector | undefined, time: number) {
  if (property == null) return (index: number) => (index === 3 ? 1 : 0);
  const { start, end, progress } = segment(property, time);
  return (index: number) => {
    const from = start[index] ?? 1;
    const to = end[index] ?? 1;
    return Math.fround(from + (to - from) * progress);
  };
}

function rgb(values: ReturnType<typeof palette>, offset = 0) {
  // SVG exports quantize solid channels by truncation and gradient stops by rounding.
  function channel(index: number) {
    const component = values(index) * 255;
    return offset === 0 ? Math.floor(Math.fround(component)) : Math.round(component);
  }
  return `rgb(${channel(offset)},${channel(offset + 1)},${channel(offset + 2)})`;
}

function stroke(path: SvgNode, style: Stroke) {
  const cap = ["butt", "round", "square"][(style.lc ?? 1) - 1];
  const join = ["miter", "round", "bevel"][(style.lj ?? 1) - 1];
  if (!cap || !join) throw new TypeError("Unsupported line cap or join");
  path.set("stroke-linecap", cap).set("stroke-linejoin", join).set("fill-opacity", 0);
  if (join === "miter") path.set("stroke-miterlimit", style.ml ?? 4);
  const width = (time: number) => Math.max(0, scalar(style.w, time));
  path.set("stroke-width", animated(style.w) ? width : width(0));

  const lengths = [];
  for (const dash of style.d ?? []) {
    if (dash.n === "o") {
      const offset = (time: number) => Math.fround(scalar(dash.v, time));
      path.set("stroke-dashoffset", animated(dash.v) ? offset : offset(0));
    } else {
      lengths.push(scalar(dash.v, 0));
    }
  }
  // A single SVG dash length also specifies the following gap.
  if (lengths.length) path.set("stroke-dasharray", lengths.join(" "));
}

function gradient(scene: Scene, style: Gradient, id: string, clock: Clock) {
  const [x1 = 0, y1 = 0] = vector(style.s, 0);
  const [x2 = 0, y2 = 0] = vector(style.e, 0);
  const common = { id, spreadMethod: "pad", gradientUnits: "userSpaceOnUse" };
  if (style.t === 1)
    return scene.definition("linearGradient", { ...common, x1, y1, x2, y2 }, clock);
  return scene.definition(
    "radialGradient",
    {
      ...common,
      cx: x1,
      cy: y1,
      r: Math.hypot(x2 - x1, y2 - y1),
      fx: x1,
      fy: y1,
    },
    clock,
  );
}

// Colors use (position, r, g, b), followed by optional (position, alpha) pairs.
function alignedStops(values: readonly number[], count: number) {
  if (values.length !== count * 6) return false;
  for (let i = 0; i < count; i++) {
    if (values[i * 4] !== values[count * 4 + i * 2]) return false;
  }
  return true;
}

// A fixed, single-color gradient is entirely described by its opacity ramp.
// Repeating that color at the alpha stops avoids drawing the path again as a mask.
function solidRamp(values: readonly number[], count: number) {
  for (let offset = 4; offset < count * 4; offset += 4) {
    if (
      values[offset + 1] !== values[1] ||
      values[offset + 2] !== values[2] ||
      values[offset + 3] !== values[3]
    )
      return false;
  }
  return true;
}

function gradientFill(scene: Scene, path: SvgNode, style: Gradient) {
  const { p: count, k: property } = style.g;
  const moves = animated(property);
  const initial = vector(property, 0);
  const split = count * 4;
  const offsets = (index: number) => `${Math.round(Number(initial[index]) * 100)}%`;
  const alpha = (index: number) =>
    moves ? (time: number) => palette(property, time)(index) : Number(initial[index]);
  const shared = alignedStops(initial, count);
  const id = scene.id();
  const colors = gradient(scene, style, id, path.clock);
  path.set("fill", `url(#${id})`).set("fill-opacity", scalar(style.o, 0, 100) / 100);
  if (!moves && !shared && initial.length > split && solidRamp(initial, count)) {
    const color = rgb(palette(property, 0), 1);
    for (let i = split; i < initial.length; i += 2) {
      colors.add("stop", { offset: offsets(i), "stop-color": color, "stop-opacity": alpha(i + 1) });
    }
    return;
  }
  for (let i = 0; i < count; i++) {
    const color = (time: number) => rgb(palette(property, time), i * 4 + 1);
    const stop = colors.add("stop", {
      offset: offsets(i * 4),
      "stop-color": moves ? color : color(0),
    });
    if (shared) stop.set("stop-opacity", alpha(split + i * 2 + 1));
  }

  if (shared || initial.length === split) return;
  // Independent opacity stops require their own ramp over the same geometry.
  const geometry = path.get("d");
  if (geometry == null) throw new TypeError("Gradient mask requires a path");
  const opacityId = scene.id();
  const maskId = scene.id();
  const mask = scene.definition("mask", { id: maskId }, path.clock);
  mask.add("path", { fill: `url(#${opacityId})`, d: geometry });
  const opacity = gradient(scene, style, opacityId, path.clock);
  for (let i = split; i < initial.length; i += 2) {
    opacity.add("stop", {
      offset: offsets(i),
      "stop-color": "rgb(255,255,255)",
      "stop-opacity": alpha(i + 1),
    });
  }
  path.set("mask", `url(#${maskId})`);
}

/** Attach one validated paint to its geometry, preserving the layer's local clock. */
export function paint(scene: Scene, path: SvgNode, style: Paint): void {
  if (style.ty === "st") stroke(path, style);
  else if (style.r === 2) path.set("fill-rule", "evenodd");
  if (style.ty === "gf") {
    gradientFill(scene, path, style);
    return;
  }

  const attribute = style.ty === "fl" ? "fill" : "stroke";
  const moves = animated(style.c);
  const initial = palette(style.c, 0);
  const values = (time: number) => (moves ? palette(style.c, time) : initial);
  const color = (time: number) => rgb(values(time));
  const opacity = (time: number) => (scalar(style.o, time, 100) / 100) * values(time)(3);
  path.set(attribute, moves ? color : color(0));
  path.set(`${attribute}-opacity`, moves || animated(style.o) ? opacity : opacity(0));
}
