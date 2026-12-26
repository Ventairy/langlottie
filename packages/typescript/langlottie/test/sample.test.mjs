import assert from "node:assert/strict";
import { test } from "node:test";
import {
  animated,
  matrixString,
  multiply,
  scalar,
  segment,
  transform,
  vector,
} from "../dist/sample.js";

test("seeking clamps outside key times and preserves holds, explicit ends and exact boundaries", () => {
  const property = {
    k: [
      { t: 1.5, s: [4], e: [12] },
      { t: 5.5, s: [20], h: 1 },
      { t: 10, s: [6] },
    ],
  };
  assert.equal(scalar(property, 11), 6);
  assert.equal(scalar(property, 5.5), 20);
  assert.equal(scalar(property, 9.9), 20);
  assert.equal(scalar(property, 3.5), 8);
  assert.equal(scalar(property, -1), 4);
});

test("each axis uses its authored handles with an incoming handle fallback on the next key", () => {
  const property = {
    k: [
      { t: 0, s: [0, 0], o: { x: [1 / 3], y: [0, 1] } },
      { t: 1, s: [8, 8], i: { x: [2 / 3], y: [0, 1] } },
    ],
  };
  assert.deepEqual(vector(property, 0.5), [1, 7]);
  property.k[0].i = { x: 2 / 3, y: 1 };
  assert.deepEqual(vector(property, 0.5), [4, 7]);
});

test("time curves are inverted before evaluation and allow positional overshoot", () => {
  const property = {
    k: [
      { t: 0, s: [0], o: { x: 0, y: 2 }, i: { x: 0, y: 2 } },
      { t: 1, s: [8] },
    ],
  };
  // At u=0.5, x=u³=0.125 and y=1.625.
  assert.ok(Math.abs(scalar(property, 0.125) - 13) < 1e-10);
});

test("an explicit disabled split flag preserves the combined position", () => {
  const position = { s: false, k: [12, 20] };
  assert.deepEqual(vector(position, 0), [12, 20]);
});

test("split position properties use their own clocks", () => {
  const property = {
    s: true,
    x: { k: 2 },
    y: {
      k: [
        { t: 2, s: [3] },
        { t: 4, s: [7] },
      ],
    },
  };
  assert.equal(animated(property), true);
  assert.equal(animated(property.x), false);
  assert.deepEqual(vector(property, 3), [2, 5]);
  assert.deepEqual(vector({ ...property, s: 1 }, 4), [2, 7]);
});

test("spatial positions use a common distance across Rust's arc-length samples", () => {
  const property = {
    k: [
      {
        t: 0,
        s: [0, 0],
        llMotion: [
          [0, 5, 10],
          [0, 5, 0],
        ],
        o: { x: [1 / 3], y: [0, 1] },
        i: { x: [2 / 3], y: [0, 1] },
      },
      { t: 1, s: [10, 0] },
    ],
  };
  assert.deepEqual(vector(property, 0.5), [1.25, 1.25]);
  assert.deepEqual(vector(property, 1), [10, 0]);
});

test("shape segments preserve geometry and use the first easing axis", () => {
  const from = { v: [[0, 2]] };
  const to = { v: [[10, 5]] };
  assert.deepEqual(segment({ k: from }, 5), { start: from, end: from, progress: 0 });
  const property = {
    k: [
      { t: 0, s: [from], o: { x: 1 / 3, y: 0 }, i: { x: 2 / 3, y: 0 } },
      { t: 10, s: [to] },
    ],
  };
  assert.deepEqual(segment(property, 5), { start: [from], end: [to], progress: 0.125 });
});

test("a timestamp-only terminal path key reuses the previous end or held pose", () => {
  const pose = [{ v: [[12, 14]] }];
  const final = { t: 8 };
  assert.equal(segment({ k: [{ t: 0, s: [], e: pose }, final] }, 8).start, pose);
  assert.equal(segment({ k: [{ t: 0, s: pose, h: 1 }, final] }, 9).start, pose);
});

test("matrix composition applies the anchor before local scale and rotation, then the parent", () => {
  const local = transform(
    { a: { k: [2, 3] }, p: { k: [5, 7] }, s: { k: [200, 300] }, r: { k: 90 } },
    0,
  );
  const parent = transform({ p: { k: [30, 20] }, r: { k: 180 } }, 0);
  assert.equal(matrixString(local), "matrix(0,2,-3,0,14,3)");
  assert.equal(matrixString(multiply(parent, local)), "matrix(0,-2,3,0,16,17)");
});

test("default values apply only to absent properties", () => {
  assert.equal(scalar(undefined, 0, 100), 100);
  assert.deepEqual(vector(undefined, 0, [100, 100]), [100, 100]);
  assert.equal(matrixString(transform(undefined, 0)), "matrix(1,0,0,1,0,0)");
  assert.throws(() => scalar({ k: "10" }, 0), /finite/);
  assert.throws(() => vector({ k: 10 }, 0), /vector/);
  assert.throws(() => vector({ k: [1, NaN] }, 0), /finite/);
});
