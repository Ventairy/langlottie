import type { LayerPlan } from "langlottie";

type Sheet = NonNullable<LayerPlan["layers"][number]["sheet"]>;

export function atlas(svg: SVGSVGElement, { tiles, local, scale }: Sheet) {
  const defs = svg.firstElementChild;
  const scene = svg.lastElementChild;
  if (!defs || !scene) throw new Error("Missing composition group");
  const paths = svg.querySelectorAll("[data-ll]");
  const sheet = svg.cloneNode(false) as SVGSVGElement;
  if (!local) sheet.append(defs.cloneNode(true));
  const prefix = scale ? `scale(${scale}) ` : "";
  for (const { x, y, paths: pieces } of tiles) {
    if (!pieces.length) continue;
    const cell = local ? undefined : (scene.cloneNode(false) as SVGGElement);
    const transform = `${prefix}translate(${x} ${y})`;
    cell?.setAttribute("transform", transform);
    for (const piece of pieces) {
      const source = paths[piece.node];
      if (!source) throw new Error("Timeline and SVG do not match");
      const path = source.cloneNode(false) as SVGPathElement;
      if ("d" in piece) path.setAttribute("d", piece.d);
      else if ("offset" in piece) path.setAttribute("stroke-dashoffset", piece.offset);
      else
        for (const [name, value] of Object.entries(piece.attributes))
          path.setAttribute(name, value);
      if (!cell) path.setAttribute("transform", transform);
      (cell ?? sheet).append(path);
    }
    if (cell) sheet.append(cell);
  }
  return sheet;
}
