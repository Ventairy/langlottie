// Only the compiler creates these references. Match the three forms it emits
// so literal text, font families and image URLs keep their authored values.
const reference = /( id="| href="#|="url\(#)__ll_id_(?=\d+[")])/g;

/** Give every rendered instance its own local SVG definitions. */
export function scopeSvg(svg: string, id: string): string {
  if (!/^[a-zA-Z0-9_-]+$/.test(id)) throw new TypeError("Invalid SVG scope");
  return svg.replace(reference, `$1ll_${id}_`);
}
