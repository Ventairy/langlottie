import assert from "node:assert/strict";
import test from "node:test";
import { geometry, pathString } from "../dist/geometry.js";

const curve = {
  v: [
    [0, 0],
    [10, 5],
  ],
  i: [
    [0, 0],
    [-2, 1],
  ],
  o: [
    [2, -1],
    [0, 0],
  ],
  c: false,
};

test("path coordinates are absolute, reuse static contours and include a final cubic when closed", () => {
  const shape = { ty: "sh", ks: { k: curve } };
  const path = geometry(shape, 0);
  assert.equal(path, geometry(shape, 9));
  assert.equal(pathString(path), "M0,0 C2,-1 8,6 10,5");
  assert.equal(pathString({ ...path, c: true }), "M0,0 C2,-1 8,6 10,5 C10,5 0,0 0,0z");
  assert.equal(pathString({ v: [], i: [], o: [], c: false }), "");
});

test("a path morph interpolates each vertex and its relative tangents", () => {
  const end = {
    v: [
      [2, 4],
      [12, 9],
    ],
    i: [
      [0, 0],
      [-4, 3],
    ],
    o: [
      [6, -3],
      [0, 0],
    ],
    c: false,
  };
  const shape = {
    ty: "sh",
    ks: {
      k: [
        { t: 0, s: [curve] },
        { t: 10, s: [end] },
      ],
    },
  };
  assert.equal(pathString(geometry(shape, 5)), "M1,2 C5,0 8,9 11,7");
  assert.equal(pathString(geometry(shape, 10)), "M2,4 C8,1 8,12 12,9");
  assert.equal(pathString(geometry(shape, 0)), "M0,0 C2,-1 8,6 10,5");
});

test("baking a nested transform moves the control points as well as the vertices", () => {
  const path = geometry({ ty: "sh", ks: { k: curve } }, 0);
  assert.equal(pathString(path, [0, 1, -1, 0, 4, 3]), "M4,3 C5,5 -2,11 -1,13");
  assert.equal(pathString(path), "M0,0 C2,-1 8,6 10,5");
});

test("ellipse direction preserves the first point and swaps incoming and outgoing handles", () => {
  const oval = { ty: "el", p: { k: [1, 2] }, s: { k: [20, 10] } };
  const normal = geometry(oval, 0);
  const reversed = geometry({ ...oval, d: 3 }, 0);
  assert.deepEqual(normal.v, [
    [1, -3],
    [11, 2],
    [1, 7],
    [-9, 2],
  ]);
  assert.deepEqual(normal.o[0], [Math.fround(6.519), -3]);
  assert.deepEqual(reversed.v, [
    [1, -3],
    [-9, 2],
    [1, 7],
    [11, 2],
  ]);
  assert.deepEqual(reversed.i[0], normal.o[0]);
  assert.deepEqual(reversed.o[0], normal.i[0]);
});

test("rectangle winding, rounded corners and degenerate sizes match SVG shapes", () => {
  const rect = { ty: "rc", s: { k: [20, 10] } };
  assert.deepEqual(geometry(rect, 0).v, [
    [10, -5],
    [-10, -5],
    [-10, 5],
    [10, 5],
  ]);
  const rounded = geometry({ ...rect, d: 1, r: { k: 40 } }, 0);
  assert.equal(rounded.v.length, 8);
  assert.deepEqual(rounded.v.slice(0, 3), [
    [10, 0],
    [10, 0],
    [5, 5],
  ]);
  assert.deepEqual(rounded.o[1], [10, Math.fround(2.7595)]);
  const flat = geometry({ ...rect, s: { k: [0, 10] }, r: { k: 2 } }, 0);
  assert.equal(flat.v.length, 4);
  assert.doesNotMatch(pathString(flat), /NaN|Infinity/);
});

test("split position and size can animate together on a rectangle", () => {
  const shape = {
    ty: "rc",
    p: {
      s: true,
      x: {
        k: [
          { t: 0, s: [0] },
          { t: 10, s: [4] },
        ],
      },
      y: { k: 4 },
    },
    s: {
      k: [
        { t: 0, s: [10, 8] },
        { t: 10, s: [14, 4] },
      ],
    },
  };
  assert.deepEqual(geometry(shape, 0).v[0], [5, 0]);
  assert.deepEqual(geometry(shape, 5).v[0], [8, 1]);
  assert.deepEqual(geometry(shape, 10).v[0], [11, 2]);
});

test("unsupported geometry and mismatched morphs cannot silently disappear", () => {
  assert.throws(() => geometry({ ty: "sr" }, 0), /Unsupported geometry/);
  const shape = {
    ty: "sh",
    ks: {
      k: [
        { t: 0, s: [curve] },
        { t: 10, s: [{ ...curve, c: true }] },
      ],
    },
  };
  assert.throws(() => geometry(shape, 5), /matching vertex counts and closure/);
});
