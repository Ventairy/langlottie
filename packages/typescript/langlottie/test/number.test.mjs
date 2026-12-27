import assert from "node:assert/strict";
import { test } from "node:test";
import { svgNumber } from "../dist/number.js";

test("path coordinates preserve the same float32 through SVG serialization", () => {
  assert.equal(svgNumber(Math.fround(0.1)), "0.1");
  assert.equal(svgNumber(Math.PI), String(Math.PI));
  const bits = new Uint32Array(1);
  const floats = new Float32Array(bits.buffer);
  for (let exponent = 0; exponent < 255; exponent++) {
    for (const mantissa of [0, 1, 0x314159, 0x7fffff]) {
      bits[0] = (exponent << 23) | mantissa;
      for (const value of [floats[0], -floats[0]]) {
        assert.equal(Math.fround(Number(svgNumber(value))), value || 0);
      }
    }
  }
});
