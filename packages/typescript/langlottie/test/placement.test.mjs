import assert from "node:assert/strict";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "langlottie";
import { createRenderer } from "langlottie/runtime";

const motion = {
  a: 1,
  k: [
    { t: 0, s: [0, 0] },
    { t: 4, s: [12, 4] },
  ],
};
const shape = {
  ty: 4,
  ip: 0,
  op: 5,
  shapes: [
    { ty: "rc", p: { k: [10, 5] }, s: { k: [20, 10] } },
    { ty: "fl", c: { k: [1, 0, 0, 1] } },
  ],
};
const owner = { ...shape, ind: 1, ks: { p: motion, o: { k: 75 } } };
const child = { ...shape, ind: 2, parent: 1, ks: { p: { k: [0, 4] }, o: { k: 25 } } };

function scene(...layers) {
  const { svg, timeline } = compile(JSON.stringify({ w: 64, h: 64, fr: 60, ip: 0, op: 5, layers }));
  const element = JSDOM.fragment(svg).querySelector("svg");
  return { element, timeline, seek: createRenderer(element, timeline) };
}

test("adjacent artwork shares only its parent's motion, leaving alpha and stacking independent", () => {
  const { element, timeline, seek } = scene(owner, child);
  assert.equal(timeline.tracks.length, 1);
  assert.equal(timeline.tracks[0].attribute, "transform");
  const group = element.querySelector("g[data-ll-plane]");
  assert.ok(element.hasAttribute("data-ll-plane"));
  const [back, front] = group.children;
  assert.equal(back.getAttribute("opacity"), "0.25");
  assert.equal(front.getAttribute("opacity"), "0.75");
  assert.equal(front.getAttribute("transform"), null);
  seek(4);
  assert.equal(group.getAttribute("transform"), "matrix(1,0,0,1,12,4)");
  assert.equal(back.getAttribute("transform"), "matrix(1,0,0,1,0,4)");
});

test("local animation and independent visibility stay inside the shared transform", () => {
  const { element, seek } = scene({ ...child, ks: { p: motion } }, { ...owner, op: 3 });
  assert.equal(element.querySelector("[data-ll-plane]"), null);
  const [back, front] = element.querySelectorAll("g > g > g");
  seek(4);
  assert.equal(back.style.display, "none");
  assert.equal(front.style.display, "block");
  assert.equal(front.getAttribute("transform"), "matrix(1,0,0,1,12,4)");
  seek(0);
  assert.equal(back.style.display, "block");
});

test("unrelated siblings prevent grouping and keep their original draw order", () => {
  const { element, seek } = scene(owner, { ...shape, ind: 3, ks: {} }, child);
  assert.equal(element.querySelector("[data-ll-plane]"), null);
  seek(4);
  const [back, middle, front] = element.lastElementChild.children;
  assert.equal(back.getAttribute("transform"), "matrix(1,0,0,1,12,8)");
  assert.equal(middle.getAttribute("transform"), "matrix(1,0,0,1,0,0)");
  assert.equal(front.getAttribute("transform"), "matrix(1,0,0,1,12,4)");
});
