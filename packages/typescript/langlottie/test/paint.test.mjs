import assert from "node:assert/strict";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import { Scene } from "../dist/drawing.js";
import { paint } from "../dist/paint.js";
import { createRenderer } from "../dist/runtime.js";
import { scopeSvg } from "../dist/svg.js";

function animation(start, end) {
  return {
    a: 1,
    k: [
      { t: 0, s: start },
      { t: 4, s: end },
    ],
  };
}

function draw(style, clock) {
  const scene = new Scene(32, 32);
  const geometry = scene.root.add("path", { d: "M0 0H20V20H0Z" }, clock);
  paint(scene, geometry, style);
  const { svg, timeline } = scene.compile(5, 30);
  const root = JSDOM.fragment(scopeSvg(svg, "paint")).querySelector("svg");
  return { root, path: root.lastElementChild, seek: createRenderer(root, timeline) };
}

test("a uniform color with independent alpha stops uses a single ramp", () => {
  const { root, path } = draw({
    ty: "gf",
    t: 1,
    s: { k: [0, 0] },
    e: { k: [10, 0] },
    o: { k: 75 },
    g: { p: 2, k: { k: [0, 1, 0.5, 0, 1, 1, 0.5, 0, 0, 1, 0.25, 0.5, 1, 0] } },
  });
  assert.equal(root.querySelector("mask"), null);
  assert.equal(root.querySelectorAll("linearGradient").length, 1);
  assert.equal(path.getAttribute("fill-opacity"), "0.75");
  const stops = [...root.querySelectorAll("stop")];
  assert.deepEqual(
    stops.map((stop) => stop.getAttribute("offset")),
    ["0%", "25%", "100%"],
  );
  assert.deepEqual(
    stops.map((stop) => stop.getAttribute("stop-opacity")),
    ["1", "0.5", "0"],
  );
  for (const stop of stops) assert.equal(stop.getAttribute("stop-color"), "rgb(255,128,0)");
});

test("even-odd solid fill combines channel alpha and path opacity", () => {
  const { path, seek } = draw({
    ty: "fl",
    r: 2,
    o: { k: 50 },
    c: animation([1, 0, 0, 1], [0, 0, 1, 0]),
  });
  assert.equal(path.getAttribute("fill-rule"), "evenodd");
  assert.equal(path.getAttribute("fill"), "rgb(255,0,0)");
  assert.equal(path.getAttribute("fill-opacity"), "0.5");
  seek(2);
  assert.equal(path.getAttribute("fill"), "rgb(127,0,127)");
  assert.equal(path.getAttribute("fill-opacity"), "0.25");
});

test("a dashed stroke animates its width, opacity and offset independently", () => {
  const { path, seek } = draw({
    ty: "st",
    c: { k: [0, 1, 0] },
    w: animation([2], [6]),
    o: animation([100], [50]),
    lc: 2,
    lj: 3,
    d: [
      { n: "d", v: { k: 7 } },
      { n: "g", v: { k: 4 } },
      { n: "o", v: animation([0], [-6]) },
    ],
  });
  assert.equal(path.getAttribute("stroke-linecap"), "round");
  assert.equal(path.getAttribute("stroke-linejoin"), "bevel");
  assert.equal(path.getAttribute("stroke-dasharray"), "7 4");
  assert.equal(path.getAttribute("fill-opacity"), "0");
  seek(2);
  assert.equal(path.getAttribute("stroke-dashoffset"), "-3");
  assert.equal(path.getAttribute("stroke-width"), "4");
  assert.equal(path.getAttribute("stroke-opacity"), "0.75");
  seek(0);
  assert.equal(path.getAttribute("stroke-dashoffset"), "0");
});

test("aligned color and opacity stops share the path's local time in a nested composition", () => {
  const { root, path, seek } = draw(
    {
      ty: "gf",
      t: 1,
      s: { k: [1, 2] },
      e: { k: [3, 4] },
      g: {
        p: 2,
        k: animation([0, 0, 0, 0, 1, 1, 0, 0, 0, 1, 1, 0], [0, 1, 1, 1, 1, 0, 0, 1, 0, 0, 1, 1]),
      },
    },
    (frame) => frame / 2,
  );
  const gradient = root.querySelector("linearGradient");
  assert.equal(gradient.getAttribute("gradientUnits"), "userSpaceOnUse");
  assert.equal(gradient.getAttribute("x1"), "1");
  assert.equal(gradient.getAttribute("y2"), "4");
  assert.equal(path.getAttribute("fill"), `url(#${gradient.id})`);
  assert.equal(root.querySelector("mask"), null);
  seek(4);
  assert.equal(gradient.firstElementChild.getAttribute("stop-opacity"), "0.5");
  assert.equal(gradient.lastElementChild.getAttribute("stop-color"), "rgb(128,0,128)");
});

test("gradient channels retain single precision before rounding to bytes", () => {
  const { root, seek } = draw(
    {
      ty: "gf",
      t: 1,
      s: { k: [20, 10] },
      e: { k: [30, 10] },
      g: { p: 2, k: animation([0, 0, 1, 0, 1, 0, 1, 0], [0, 1, 0, 0, 1, 1, 1, 0]) },
    },
    (frame) => frame * 0.4,
  );
  seek(3);
  assert.equal(root.querySelector("stop").getAttribute("stop-color"), "rgb(77,178,0)");
});

test("radial alpha ramps with independent offsets mask the original path", () => {
  const { root, path } = draw({
    ty: "gf",
    t: 2,
    s: { k: [10, 10] },
    e: { k: [13, 14] },
    g: { p: 2, k: { k: [0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 0.75, 0.25, 1, 0] } },
  });
  const [colors, alpha] = root.querySelectorAll("radialGradient");
  assert.equal(colors.getAttribute("r"), "5");
  assert.equal(colors.children.length, 2);
  assert.equal(alpha.children.length, 3);
  assert.equal(alpha.children[1].getAttribute("offset"), "75%");
  assert.equal(alpha.children[1].getAttribute("stop-opacity"), "0.25");
  const mask = root.querySelector("mask");
  assert.equal(path.getAttribute("mask"), `url(#${mask.id})`);
  assert.equal(mask.firstElementChild.getAttribute("d"), path.getAttribute("d"));
  assert.equal(mask.firstElementChild.getAttribute("fill"), `url(#${alpha.id})`);
});
