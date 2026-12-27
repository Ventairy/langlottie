import type { LayerPlan } from "langlottie";

import { pixels } from "./budget.js";

type Sheet = NonNullable<LayerPlan["layers"][number]["sheet"]>;
type Contour = NonNullable<Sheet["contour"]>;

// Keep the parsed paths shared only while a player needs them. Neither the
// document nor the compiled timeline should retain a canvas after removal.
const shapes = new WeakMap<Sheet, WeakRef<Path2D[][]>>();

function paths(sheet: Sheet) {
  const existing = shapes.get(sheet)?.deref();
  if (existing) return existing;
  const result = sheet.tiles.map(({ paths }) =>
    paths.map((piece) => {
      if (!("d" in piece)) throw new Error("Missing path data");
      return new Path2D(piece.d);
    }),
  );
  shapes.set(sheet, new WeakRef(result));
  return result;
}

function paint(source: Element, ctx: CanvasRenderingContext2D, sheet: Sheet) {
  const attr = (name: string) => source.getAttribute(name);
  const stroke = attr("stroke");
  if (stroke) {
    const dashes = attr("stroke-dasharray")?.split(" ").map(Number) ?? [];
    const path = dashes.length ? new Path2D(attr("d") ?? "") : undefined;
    const poses = path ? undefined : paths(sheet);
    const offsets =
      path &&
      sheet.tiles.map(({ paths }) => {
        const piece = paths[0];
        if (!piece || !("offset" in piece)) throw new Error("Missing dash offset");
        return Number(piece.offset);
      });
    return {
      setup() {
        ctx.globalAlpha = Number(attr("stroke-opacity") ?? 1);
        ctx.strokeStyle = stroke;
        ctx.lineCap = attr("stroke-linecap") as CanvasLineCap;
        ctx.lineJoin = attr("stroke-linejoin") as CanvasLineJoin;
        ctx.miterLimit = Number(attr("stroke-miterlimit") ?? 4);
        ctx.lineWidth = Number(attr("stroke-width"));
        ctx.setLineDash(dashes);
      },
      draw(index: number) {
        if (path && offsets) {
          ctx.lineDashOffset = offsets[index] ?? 0;
          ctx.stroke(path);
        } else if (poses) {
          for (const p of poses[index] ?? []) ctx.stroke(p);
        }
      },
    };
  }
  const fill = attr("fill");
  if (!fill) throw new Error("Missing contour color");
  const rule = attr("fill-rule") === "evenodd" ? "evenodd" : "nonzero";
  const poses = paths(sheet);
  return {
    setup() {
      ctx.globalAlpha = Number(attr("fill-opacity") ?? 1);
      ctx.fillStyle = fill;
    },
    draw(index: number) {
      for (const path of poses[index] ?? []) ctx.fill(path, rule);
    },
  };
}

function tile({ starts, order }: Contour, frame: number) {
  let key = 0;
  if (starts) {
    let end = starts.length;
    while (key + 1 < end) {
      const mid = (key + end) >>> 1;
      if ((starts[mid] ?? Infinity) <= frame) key = mid;
      else end = mid;
    }
  } else {
    key = Math.min(Math.floor(frame), order.length - 1);
  }
  return order[key] ?? 0;
}

// Limit repainting to this contour's projected bounds. All parent transforms,
// clipping, and opacity continue to use the original Web Animations tracks.
function drawing(source: Element, sheet: Sheet, cell: Contour, bounds: SVGRect) {
  const canvas = document.createElement("canvas");
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Canvas 2D is unavailable");
  const brush = paint(source, ctx, sheet);
  const { x, y, width, height } = cell;
  const scale = sheet.scale ?? 1;
  canvas.style.cssText = `position:absolute;left:${100 * x}%;top:${100 * y}%;width:${100 * width}%;height:${100 * height}%;transform:translateZ(0)`;
  let current = -1;

  const redraw = () => {
    if (current < 0 || !canvas.width || !canvas.height) return;
    ctx.resetTransform();
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    const sx = canvas.width / width;
    const sy = canvas.height / height;
    ctx.setTransform(sx / bounds.width, 0, 0, sy / bounds.height, -x * sx, -y * sy);
    brush.draw(current);
  };

  function reset() {
    brush.setup();
    redraw();
  }

  canvas.addEventListener("contextrestored", reset);
  return {
    canvas,
    resize(w: number, h: number) {
      const nextWidth = Math.ceil(w * (width * scale));
      const nextHeight = Math.ceil(h * (height * scale));
      if (canvas.width === nextWidth && canvas.height === nextHeight && current >= 0) return;
      canvas.width = nextWidth;
      canvas.height = nextHeight;
      reset();
    },
    update(frame: number) {
      const index = tile(cell, frame);
      if (index === current) return;
      current = index;
      redraw();
    },
    dispose() {
      canvas.removeEventListener("contextrestored", reset);
      canvas.width = 0;
    },
  };
}

export function paintContours(svg: SVGSVGElement, area: DOMRectReadOnly) {
  const bounds = svg.viewBox.baseVal;
  const ratio = bounds.width / bounds.height;
  const nodes = svg.querySelectorAll("[data-ll]");
  const drawings: ReturnType<typeof drawing>[] = [];
  const initial = pixels(ratio, area);

  return {
    mount(plane: HTMLElement, sheet: Sheet) {
      const cell = sheet.contour;
      const source = cell && nodes[cell.node];
      if (!cell || !source) throw new Error("Missing contour");
      const item = drawing(source, sheet, cell, bounds);
      item.resize(initial.width, initial.height);
      plane.append(item.canvas);
      drawings.push(item);
    },
    resize(area: DOMRectReadOnly) {
      const { width, height } = pixels(ratio, area);
      for (const item of drawings) item.resize(width, height);
    },
    update(frame: number) {
      for (const item of drawings) item.update(frame);
    },
    dispose() {
      for (const item of drawings) item.dispose();
    },
  };
}
