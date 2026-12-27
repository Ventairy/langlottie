import assert from "node:assert/strict";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "langlottie";
import { createRenderer } from "langlottie/runtime";

const ellipse = { ty: "el", p: { k: [8, 8] }, s: { k: [16, 16] } };
const fill = { ty: "fl", c: { k: [0, 0, 0, 1] } };
const motion = {
  a: 1,
  k: [
    { t: 0, s: [0, 0] },
    { t: 4, s: [8, 0] },
  ],
};

function scene(source = {}, tt = 2, parents = []) {
  const layer = { ty: 4, ip: 0, op: 5, ks: {}, shapes: [ellipse, fill] };
  const layers = [...parents, { ...layer, ind: 1, td: 1, ...source }, { ...layer, ind: 2, tt }];
  const { svg, timeline } = compile(JSON.stringify({ w: 64, h: 64, ip: 0, op: 5, fr: 30, layers }));
  const element = JSDOM.fragment(svg).querySelector("svg");
  return { element, seek: createRenderer(element, timeline) };
}

test("opaque mattes clip without an offscreen mask and only inverted mattes add the outer contour", () => {
  for (const tt of [1, 2]) {
    const { element, seek } = scene({ ks: { p: motion } }, tt);
    assert.equal(element.querySelector("mask, filter"), null);
    const clip = element.querySelector("clipPath path");
    assert.equal(clip.getAttribute("clip-rule"), "evenodd");
    assert.equal(clip.getAttribute("d").split("M").length, tt === 2 ? 3 : 2);
    const first = clip.getAttribute("transform");
    seek(4);
    assert.equal(clip.getAttribute("transform"), "matrix(1,0,0,1,8,0)");
    seek(0);
    assert.equal(clip.getAttribute("transform"), first);
  }
});

test("the inverse clip covers the composition at every pose of a moving parent", () => {
  const parent = { ind: 3, ty: 3, ip: 0, op: 5, ks: { p: motion, s: { k: [50, 50] } } };
  const { element, seek } = scene({ parent: 3 }, 2, [parent]);
  const clip = element.querySelector("clipPath path");
  assert.match(clip.getAttribute("d"), /M-17,-1H129V129H-17Z$/);
  seek(4);
  assert.equal(clip.getAttribute("transform"), "matrix(0.5,0,0,0.5,8,0)");
});

test("an inverted clip covers all four corners after reflection and rotation", () => {
  const { element } = scene({ ks: { s: { k: [-50, 100] }, r: { k: 90 }, p: { k: [12, -4] } } });
  const outer = element.querySelector("clipPath path").getAttribute("d");
  assert.match(outer, /M-137,-53H-7V13H-137Z$/);
});

test("matte compositing remains intact for partial coverage, opacity, multiple shapes and singular poses", () => {
  for (const source of [
    { ip: 1 },
    { op: 4 },
    { ks: { o: { k: 50 } } },
    { ks: { s: { k: [0, 0] } } },
    { shapes: [ellipse, { ...fill, o: { k: 25 } }] },
    { shapes: [ellipse, { ...fill, c: { k: [0, 0, 0, 0.5] } }] },
    { shapes: [ellipse, ellipse, fill] },
    {
      ks: {
        s: {
          a: 1,
          k: [
            { t: 0, s: [100, 100] },
            { t: 4, s: [0, 0] },
          ],
        },
      },
    },
  ]) {
    const { element } = scene(source);
    assert.ok(element.querySelector("mask[mask-type=alpha]"));
    assert.ok(element.querySelector("filter feFuncA"));
  }
});

test("the clipping shortcut cannot bypass validation of a moving ellipse", () => {
  assert.throws(() => scene({ shapes: [{ ...ellipse, p: motion }, fill] }), /fixed property/);
});

const zero = [
  [0, 0],
  [0, 0],
];
const segment = {
  v: [
    [1, 2],
    [9, 2],
  ],
  i: zero,
  o: zero,
  c: false,
};
const line = { ty: "sh", ks: { k: segment } };
const ink = { ty: "st", c: { k: [1, 1, 1, 1] }, w: { k: 2 }, lc: 2 };
function stroke(tr = {}, paint = ink, geometry = line) {
  return { ty: "gr", it: [geometry, paint, { ty: "tr", ...tr }] };
}

test("overlapping inverted strokes intersect their clips and keep local and parent motion", () => {
  const source = { ks: { p: motion }, shapes: [stroke(), stroke({ p: motion })] };
  const { element, seek } = scene(source);
  assert.equal(element.querySelector("filter,mask"), null);
  const clips = element.querySelectorAll("clipPath path");
  assert.equal(clips.length, 2);
  assert.ok(element.querySelector("[clip-path] > [clip-path] > [clip-path]"));
  seek(4);
  assert.equal(clips[0].getAttribute("transform"), "matrix(1,0,0,1,9,2)");
  assert.equal(clips[1].getAttribute("transform"), "matrix(1,0,0,1,17,2)");
  assert.ok(scene(source, 1).element.querySelector("mask"));
});

test("stroke coverage honors butt, round and square caps", () => {
  for (const [lc, outline] of [
    [1, /^M0,-1H8L/],
    [2, /^M0,-1H8A1,1/],
    [3, /^M-1,-1H9L/],
  ]) {
    const { element } = scene({ shapes: [stroke({}, { ...ink, lc })] }, 1);
    assert.match(element.querySelector("clipPath path").getAttribute("d"), outline);
  }
});

test("a large stroke collection keeps a single mask instead of nesting a clip per stroke", () => {
  const { element } = scene({ shapes: Array.from({ length: 64 }, () => stroke()) });
  assert.equal(element.querySelectorAll("mask").length, 1);
  assert.equal(element.querySelector("clipPath path"), null);
});

test("a transparent, bent or degenerate stroke keeps the original alpha mask", () => {
  for (const shape of [
    stroke({ o: { k: 50 } }),
    stroke({}, { ...ink, c: { k: [1, 1, 1, 0.5] } }),
    stroke({}, ink, {
      ty: "sh",
      ks: {
        k: {
          ...segment,
          i: [
            [0, 0],
            [2, 1],
          ],
        },
      },
    }),
    stroke({}, ink, { ty: "sh", ks: { k: { ...segment, v: zero } } }),
  ]) {
    const { element } = scene({ shapes: [stroke(), shape] });
    assert.ok(element.querySelector("mask[mask-type=alpha]"));
    assert.equal(element.querySelector("clipPath path"), null);
  }
});
test("a moving cutout inside a fixed stroke keeps the drawing stationary", () => {
  const base = { ty: 4, ip: 0, op: 5, ks: {} };
  const source = { ...base, ind: 1, td: 1, shapes: [stroke(), stroke({ p: motion })] };
  const target = { ...base, ind: 2, tt: 2, shapes: [ellipse, fill] };
  const { layers } = compile(
    JSON.stringify({ w: 64, h: 64, ip: 0, op: 5, fr: 30, layers: [source, target] }),
    { layers: true },
  );
  assert.equal(layers.tracks.length, 0);
  const [fixed, moving, art] = layers.layers;
  assert.match(fixed.clip, /^shape\(evenodd/);
  assert.equal(fixed.animation, undefined);
  assert.match(moving.polygon, /^polygon\(evenodd/);
  assert.equal(moving.animation.transform.at(-1), "translate(12.5%,0%)");
  assert.equal(art.animation.transform.at(-1), "translate(-12.5%,0%)");
});
