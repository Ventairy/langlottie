import type { LayerPlan } from "langlottie";

type Blend = NonNullable<LayerPlan["blend"]>;

// A palette transition has identical geometry at both ends. Only gradients
// need their own definitions, all fixed artwork can reference the originals.
export function endColors(svg: SVGSVGElement, { colors }: Blend) {
  const end = svg.cloneNode(true) as SVGSVGElement;
  const targets = end.querySelectorAll("[data-ll]");
  for (const { node, attribute, value } of colors) {
    const target = targets[node];
    if (!target) throw new Error("Timeline and SVG do not match");
    target.setAttribute(attribute, value);
  }
  const definitions = end.firstElementChild;
  if (!definitions) throw new Error("Missing SVG definitions");
  for (const child of Array.from(definitions.children)) {
    if (child.localName === "linearGradient" || child.localName === "radialGradient")
      child.id += "-end";
    else child.remove();
  }
  for (const node of end.querySelectorAll('[fill^="url(#"],[stroke^="url(#"]')) {
    for (const attribute of ["fill", "stroke"]) {
      const paint = node.getAttribute(attribute);
      if (paint?.startsWith("url(#")) node.setAttribute(attribute, `${paint.slice(0, -1)}-end)`);
    }
  }
  return end;
}
