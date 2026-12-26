import assert from "node:assert/strict";
import test from "node:test";
import { Scene } from "../dist/drawing.js";
import { shapes } from "../dist/shapes.js";
import { scopeSvg } from "../dist/svg.js";

const rect = { ty: "rc", s: { k: [4, 2] }, p: { k: [5, 2] } };
const red = { ty: "fl", c: { k: [1, 0, 0, 1] } };
const stroke = { ty: "st", c: { k: [0, 1, 0, 1] }, w: { k: 3 } };
const trim = {
  ty: "tm",
  s: { k: 0 },
  o: { k: 0 },
  m: 1,
  e: {
    a: 1,
    k: [
      { t: 0, s: [0] },
      { t: 4, s: [100] },
    ],
  },
};

function draw(items, clock) {
  const scene = new Scene(64, 64);
  const group = scene.root.add("g", {}, clock);
  shapes(scene, group, items);
  return { ...scene.compile(5, 10), paths: group.children };
}

test("stacked paints keep independent attributes and reference the same outline", () => {
  const { paths } = draw([rect, stroke, red]);
  assert.equal(paths.length, 2);
  const [fill, edge] = paths;
  assert.equal(fill.get("fill"), "rgb(255,0,0)");
  assert.equal(fill.get("stroke"), undefined);
  assert.equal(edge.get("stroke"), "rgb(0,255,0)");
  assert.equal(edge.get("fill"), undefined);
  assert.equal(fill.get("d"), edge.get("d"));
});

test("an inherited paint joins transformed geometry without moving local paint", () => {
  const child = { ty: "gr", it: [rect, red, { ty: "tr", p: { k: [10, 20] } }] };
  const { paths } = draw([child, rect, stroke]);
  const [edge, local] = paths;
  assert.match(edge.get("d"), /^M7,1 .*M17,21 /);
  assert.equal(local.get("transform"), "matrix(1,0,0,1,10,20)");
  assert.match(local.children[0].get("d"), /^M7,1 /);
  assert.doesNotMatch(local.children[0].get("d"), /M17,21 /);
});

test("a rotating cutout stays in one even-odd path with its fixed outline", () => {
  const triangle = {
    ty: "sh",
    ks: {
      k: {
        v: [
          [4, 2],
          [5, 1],
          [6, 2],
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
      },
    },
  };
  const r = {
    a: 1,
    k: [
      { t: 0, s: [0] },
      { t: 4, s: [90] },
    ],
  };
  const child = { ty: "gr", it: [triangle, { ty: "tr", r }] };
  const { paths, timeline } = draw([child, triangle, { ...red, r: 2 }]);
  assert.equal(paths.length, 1);
  assert.equal(timeline.tracks.length, 1);
  assert.equal(paths[0].get("fill-rule"), "evenodd");
  const outline = timeline.tracks.find((track) => track.attribute === "d");
  assert.match(outline.values.at(0), /^M4,2 .*M4,2 /);
  assert.match(outline.values.at(-1), /^M4,2 .*M-2,4 /);
});

test("a trim applies to each stroke in a stack", () => {
  const { timeline } = draw([rect, stroke, { ...stroke, w: { k: 6 } }, trim]);
  const [a, b] = timeline.tracks.filter((track) => track.attribute === "d");
  assert.deepEqual(a.values, b.values);
  assert.equal(a.values[0], "M0 0");
  assert.match(a.values.at(-1), /^M7,1 .*z$/);
});

test("an inherited stroke respects the child group's trim and transform", () => {
  const child = { ty: "gr", it: [rect, trim, { ty: "tr", p: { k: [10, 20] } }] };
  const { paths, timeline } = draw([child, stroke]);
  assert.equal(paths.length, 1);
  const [d] = timeline.tracks;
  assert.equal(d.attribute, "d");
  assert.equal(d.values[0], "M0 0");
  assert.match(d.values.at(-1), /^M17,21 .*z$/);
});

test("repeaters reuse a single scoped path and render later copies behind earlier ones", () => {
  const tr = { p: { k: [12, 1] }, so: { k: 100 }, eo: { k: 0 } };
  const { paths, svg } = draw([rect, red, { ty: "rp", c: { k: 3 }, tr }]);
  const scoped = scopeSvg(svg, "first");
  const pathId = /<path id="([^"]+)"/.exec(scoped)[1];
  assert.deepEqual(
    [...scoped.matchAll(/<use href="#([^"]+)"/g)].map((match) => match[1]),
    [pathId, pathId, pathId],
  );
  assert.deepEqual(
    paths.map((copy) => [copy.get("x"), copy.get("y"), copy.get("opacity")]),
    [
      [24, 2, 0],
      [12, 1, 0.5],
      [0, 0, 1],
    ],
  );
});

test("a repeated animated fill inherits the enclosing composition clock", () => {
  const c = {
    a: 1,
    k: [
      { t: 0, s: [1, 0, 0, 1] },
      { t: 2, s: [0, 0, 1, 1] },
    ],
  };
  const { timeline } = draw([rect, { ...red, c }, { ty: "rp", c: { k: 3 }, tr: {} }], (time) =>
    Math.max(0, time - 2),
  );
  const fill = timeline.tracks.find((track) => track.attribute === "fill");
  assert.deepEqual(fill.starts, [0, 3, 4]);
  assert.equal(fill.values.at(-1), "rgb(0,0,255)");
});
