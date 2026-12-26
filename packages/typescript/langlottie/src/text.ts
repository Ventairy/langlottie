import type { SvgNode } from "./drawing.js";
import type { Font, TextLayer } from "./model.js";

const alignment = [
  { anchor: "start", align: "left" },
  { anchor: "end", align: "right" },
  { anchor: "middle", align: "center" },
] as const;

function weight(style: string): number {
  if (style.includes("thin")) return 100;
  if (/(extra|ultra)light/.test(style)) return 200;
  if (style.includes("light")) return 300;
  if (style.includes("medium")) return 500;
  if (/(semi|demi)bold/.test(style)) return 600;
  if (/(extra|ultra)bold/.test(style)) return 800;
  if (style.includes("bold")) return 700;
  if (/black|heavy/.test(style)) return 900;
  return 400;
}

export function text(parent: SvgNode, layer: TextLayer, fonts: ReadonlyMap<string, Font>): void {
  const style = layer.t.d.k[0].s;
  const value = style.t.replace(/\r\n?/g, "\n");
  const font = fonts.get(style.f);
  const family = font?.fFamily ?? style.f;
  if (typeof family !== "string" || !/^[\p{L}\p{M}\p{N} ._-]+$/u.test(family)) {
    throw new TypeError("Invalid text font family");
  }
  const face = font?.fStyle?.toLowerCase().replaceAll(" ", "") ?? "";
  const fontWeight = String(weight(face));
  const fontStyle = face.includes("italic") ? "italic" : "normal";
  const size = style.s;
  const leading = style.lh ?? size;
  const tracking = `${(style.tr ?? 0) / 1000}em`;
  const { anchor, align } = alignment[style.j ?? 0];
  const [r, g, b, alpha = 1] = style.fc;
  const color = `rgb(${[r, g, b].map((v) => Math.round(v * 255)).join(", ")})`;

  // Let the browser wrap paragraphs using the actual page font. Build machines
  // may have a completely different set of fonts installed.
  if (style.sz != null) {
    const [width, height] = style.sz;
    const box = parent.add("foreignObject", { x: 0, y: 0, width, height, overflow: "hidden" });
    const maxLines = Math.max(1, Math.floor(height / leading));
    const css = [
      `font-family: '${family}'`,
      `font-size: ${size}px`,
      `font-style: ${fontStyle}`,
      `font-weight: ${fontWeight}`,
      `color: ${color}`,
      `opacity: ${alpha}`,
      `letter-spacing: ${tracking}`,
      `line-height: ${leading}px`,
      `text-align: ${align}`,
      "white-space: pre-wrap",
      "overflow-wrap: anywhere",
      "overflow: hidden",
      `max-height: ${maxLines * leading}px`,
    ].join("; ");
    box.add("div", { xmlns: "http://www.w3.org/1999/xhtml", style: css }).text(value);
    return;
  }

  const node = parent.add("text", {
    "font-family": family,
    "font-size": size,
    "font-weight": fontWeight,
    "font-style": fontStyle,
    "letter-spacing": tracking,
    "text-anchor": anchor,
    fill: color,
    "fill-opacity": alpha,
    "xml:space": "preserve",
  });
  value.split("\n").forEach((line, index) => {
    node.add("tspan", { x: 0, y: index * leading }).text(line);
  });
}
