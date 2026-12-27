import type { Scene, SvgNode } from "./drawing.js";
import { geometry, pathString } from "./geometry.js";
import type { Geometry, Repeater, Shape, Transform, Trim } from "./model.js";
import { paint } from "./paint.js";
import {
  animated,
  type Matrix,
  matrixString,
  multiply,
  scalar,
  transform,
  transformMoves,
  vector,
} from "./sample.js";
import { trim } from "./trim.js";

interface Contour {
  shape: Geometry;
  transforms: Transform[];
  modifier?: Trim;
}

function matrix(transforms: Transform[], time: number) {
  let result: Matrix | undefined;
  for (const item of transforms) {
    const local = transform(item, time);
    result = result ? multiply(result, local) : local;
  }
  return result;
}

function opacity(transforms: Transform[]) {
  return transforms.reduce((value, item) => (value * scalar(item.o, 0, 100)) / 100, 1);
}

// A paint belongs to the group where it appears. Geometry from a child group
// must be transformed into that space before joining the compound path.
function collect(items: Shape[], transforms: Transform[], contours: Contour[], modifier?: Trim) {
  for (const shape of items) {
    switch (shape.ty) {
      case "rc":
      case "el":
      case "sh":
        contours.push({ shape, transforms, modifier });
        break;
      case "gr": {
        const children = shape.it;
        const tr = children.find((item) => item.ty === "tr");
        if (tr && scalar(tr.o, 0, 100) === 0) break;
        const trim = children.find((item) => item.ty === "tm");
        collect(children, tr ? [...transforms, tr] : transforms, contours, trim);
        break;
      }
    }
  }
}

function geometryMoves(shape: Geometry) {
  if (shape.ty === "sh") return animated(shape.ks);
  return animated(shape.p) || animated(shape.s) || animated(shape.r);
}

// A solid ellipse or square-corner rectangle keeps the same contour as
// it grows. A gradient, stroke, rounded corner or trim has its own scale
// in user space and must stay on the original geometry path.
function movingPrimitive(scene: Scene, node: SvgNode, items: Shape[]) {
  const [shape, fill, last] = items;
  if (
    items.length > 3 ||
    (last && last.ty !== "tr") ||
    (shape?.ty !== "el" && shape?.ty !== "rc") ||
    fill?.ty !== "fl" ||
    !geometryMoves(shape) ||
    animated(shape.r) ||
    scalar(shape.r, 0) !== 0
  )
    return false;
  const unit = geometry({ ty: shape.ty, d: shape.d, s: { k: [2, 2] } }, 0);
  const size = shape.s;
  const position = shape.p;
  function placement(time: number) {
    const [x = 0, y = 0] = vector(position, time);
    const [width = 0, height = 0] = vector(size, time);
    return matrixString([width / 2, 0, 0, height / 2, x, y]);
  }
  const group = node.add("g", { transform: placement });
  paint(scene, group.add("path", { d: pathString(unit) }), fill);
  return true;
}

function outline(items: Shape[], localTrim?: Trim) {
  const contours: Contour[] = [];
  collect(items, [], contours, localTrim);
  const [first] = contours;
  if (!first) return;

  // Draw trimmed paths back to front, but measure their lengths in authored order.
  const { modifier, transforms } = first;
  const paths = modifier && contours.map(({ shape }) => geometry(shape, 0));
  function draw(time: number) {
    if (modifier && paths) {
      const placement = matrix(transforms, time);
      const visible = trim(paths, modifier, time);
      return (
        visible
          .reverse()
          .map((path) => pathString(path, placement))
          .join(" ") || "M0 0"
      );
    }
    return contours
      .map(({ shape, transforms }) => pathString(geometry(shape, time), matrix(transforms, time)))
      .reverse()
      .join(" ");
  }
  const alpha = opacity(transforms);
  const dynamic =
    (modifier && [modifier.s, modifier.e, modifier.o].some(animated)) ||
    contours.some(
      ({ shape, transforms }) => geometryMoves(shape) || transforms.some(transformMoves),
    );
  const d = dynamic ? draw : draw(0);
  return { d, opacity: alpha === 1 ? null : alpha };
}

function repeat(scene: Scene, parent: SvgNode, items: Shape[], repeater: Repeater) {
  // Validation limits a repeater to one translated rectangle and its fill.
  const [rectangle, style] = items;
  if (rectangle?.ty !== "rc" || (style?.ty !== "fl" && style?.ty !== "gf")) {
    throw new Error("A repeater requires a rectangle and its fill");
  }
  const id = scene.id();
  const d = (time: number) => pathString(geometry(rectangle, time));
  const path = scene.definition(
    "path",
    { id, d: geometryMoves(rectangle) ? d : d(0) },
    parent.clock,
  );
  paint(scene, path, style);

  const copies = scalar(repeater.c, 0, 1);
  const tr = repeater.tr ?? {};
  const [dx = 0, dy = 0] = vector(tr.p, 0);
  const start = scalar(tr.so, 0, 100) / 100;
  const end = scalar(tr.eo, 0, 100) / 100;
  for (let index = copies - 1; index >= 0; index--) {
    parent.add("use", {
      href: `#${id}`,
      x: dx * index,
      y: dy * index,
      opacity: start + ((end - start) * index) / Math.max(1, copies - 1),
    });
  }
}

/** Emit local paints and groups in reverse stack order. Adjacent paints
 * share the same outline, including any trim modifier on the group. */
export function shapes(scene: Scene, parent: SvgNode, items: Shape[]): void {
  // Leaf groups painted only by an ancestor already contributed their
  // transformed geometry there. They need no SVG nodes of their own.
  if (
    items.every(({ ty }) => ty === "tr" || ty === "tm" || ty === "el" || ty === "sh" || ty === "rc")
  )
    return;
  const tr = items.find((item) => item.ty === "tr");
  let node = parent;
  if (tr) {
    const placement = (time: number) => matrixString(transform(tr, time));
    node = parent.add("g", {
      opacity: scalar(tr.o, 0, 100) / 100,
      transform: transformMoves(tr) ? placement : placement(0),
    });
  }

  const repeater = items.find((item) => item.ty === "rp");
  if (repeater) {
    repeat(scene, node, items, repeater);
    return;
  }
  if (movingPrimitive(scene, node, items)) return;

  const modifier = items.find((item) => item.ty === "tm");
  let path: ReturnType<typeof outline>;
  for (let index = items.length - 1; index >= 0; index--) {
    const item = items[index];
    if (!item) throw new Error(`Missing shape at index ${index}`);
    switch (item.ty) {
      case "fl":
      case "gf":
      case "st":
        path ??= outline(items.slice(0, index), modifier);
        if (path) paint(scene, node.add("path", { ...path }), item);
        break;
      case "gr":
        shapes(scene, node, item.it);
        path = undefined;
        break;
      case "rc":
      case "el":
      case "sh":
        path = undefined;
        break;
      case "tm":
      case "tr":
        break;
    }
  }
}
