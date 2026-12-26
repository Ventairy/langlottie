import assert from "node:assert/strict";
import test from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "../dist/index.js";

const rectangle = { ty: "rc", s: { k: [8, 8] }, p: { k: [10, 10] } };
const fill = { ty: "fl", c: { k: [1, 0, 0, 1] } };

function render(layer, assets = []) {
  const { svg, timeline } = compile(
    JSON.stringify({
      v: "5.12.2",
      fr: 30,
      ip: 0,
      op: 10,
      w: 90,
      h: 65,
      assets,
      layers: [{ ty: 4, ind: 1, ip: 0, op: 10, ...layer }],
    }),
  );
  assert.doesNotMatch(svg, /undefined|NaN/);
  return { root: JSDOM.fragment(svg), tracks: timeline.tracks };
}

test("a nested group can inherit a paint without a transform", () => {
  const { root } = render({
    shapes: [
      { ty: "gr", it: [rectangle] },
      fill,
      { ty: "st", w: { k: 2 }, c: { k: [0, 1, 0, 1] } },
    ],
  });
  const stroke = root.querySelector("path[stroke]");
  const paint = root.querySelector("path[fill]");
  assert.match(stroke.getAttribute("d"), /M14,6/);
  assert.equal(stroke.getAttribute("d"), paint.getAttribute("d"));
  assert.equal(stroke.getAttribute("stroke-linecap"), "butt");
  assert.equal(stroke.getAttribute("stroke-linejoin"), "miter");
  assert.equal(stroke.getAttribute("stroke-opacity"), "1");
  assert.equal(paint.getAttribute("fill-opacity"), "1");
});

test("a nested unsupported shape fails compilation instead of disappearing", () => {
  assert.throws(
    () => render({ shapes: [{ ty: "gr", it: [rectangle, { ty: "unknown" }] }, fill] }),
    /Unsupported: .*\.ty.*unknown/,
  );
});

test("a precomp uses its asset bounds and resolves children with omitted transforms", () => {
  const layer = { ty: 4, ind: 1, ip: 0, op: 10, shapes: [rectangle, fill] };
  const { root } = render({ ty: 0, refId: "box" }, [{ id: "box", w: 40, h: 36, layers: [layer] }]);
  assert.ok(root.querySelector('clipPath rect[width="40"][height="36"]'));
  assert.ok(root.querySelector('path[fill="rgb(255,0,0)"]'));
});

test("a repeater requires a fixed, bounded number of copies", () => {
  for (const k of [0, 1.5, 65]) {
    assert.throws(
      () => render({ shapes: [rectangle, fill, { ty: "rp", c: { k } }] }),
      /\.c requires 1–64 fixed copies/,
    );
  }
  const c = {
    a: 1,
    k: [
      { t: 0, s: [2] },
      { t: 8, s: [4] },
    ],
  };
  assert.throws(
    () => render({ shapes: [rectangle, fill, { ty: "rp", c }] }),
    /\.c must be a fixed property/,
  );
});

test("a repeater accepts only a rectangle and its own fill", () => {
  assert.throws(
    () =>
      render({
        shapes: [
          { ty: "gr", it: [rectangle, fill, { ty: "tr", p: { k: [5, 6] } }] },
          { ty: "rp", c: { k: 2 }, tr: { p: { k: [12, 0] } } },
        ],
      }),
    /repeater after one rectangle/,
  );
});

test("a mask with only a path clips the layer", () => {
  const path = {
    v: [
      [0, 0],
      [9, 0],
      [9, 9],
    ],
    i: [
      [0, 0],
      [0, 0],
      [0, 0],
    ],
    o: [
      [0, 0],
      [0, 0],
      [0, 0],
    ],
    c: true,
  };
  const { root } = render({
    masksProperties: [{ mode: "a", pt: { k: path } }],
    shapes: [rectangle, fill],
  });
  assert.match(root.querySelector("clipPath path").getAttribute("d"), /9,9/);
  assert.equal(root.querySelectorAll("g[clip-path]").length, 2);
});

function motion(start = {}, end = {}) {
  const k = [
    { t: 0, s: [0, 0], ...start },
    { t: 8, s: [40, 20], ...end },
  ];
  const { tracks } = render({ ks: { p: { a: 1, k } }, shapes: [rectangle, fill] });
  return tracks.find((track) => track.attribute === "transform");
}

test("missing easing draws a linear segment, while a hold stays still", () => {
  assert.equal(motion().values[4], "matrix(1,0,0,1,20,10)");
  assert.deepEqual(motion({ h: 1 }).starts, [0, 8]);
});

test("a destination easing handle is used only when the source omits it", () => {
  const o = { x: 0.5, y: 0 };
  const i = { x: 0.7, y: 0.1 };
  const original = motion({ o, i });
  assert.notDeepEqual(original, motion());
  assert.deepEqual(motion({ o }, { i }), original);
  assert.deepEqual(motion({ o, i }, { i: { x: 0.2, y: 0.9 } }), original);
});
