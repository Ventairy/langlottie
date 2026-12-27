// Expanding a float32 as a JavaScript double can double the size of a path
// or transform. Only shorten a spelling if it recovers the exact same float.
export function svgNumber(value: number): string {
  if (Number.isInteger(value) || Math.fround(value) !== value) return String(value);
  for (let precision = 6; precision <= 9; precision++) {
    const decimal = Number(value.toPrecision(precision));
    if (Math.fround(decimal) === value) return String(decimal);
  }
  return String(value);
}
