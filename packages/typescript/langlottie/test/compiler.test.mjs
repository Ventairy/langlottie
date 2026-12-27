import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "langlottie";
import { createRenderer } from "langlottie/runtime";
import { scopeSvg } from "langlottie/svg";

test("the bundled compiler omits the build user's home directory", () => {
  const binary = readFileSync(new URL("../dist/core.wasm", import.meta.url));
  assert.equal(binary.includes(homedir()), false);
});

function rectangle(layer = {}, document = {}) {
  return JSON.stringify({
    v: "5.12.2",
    w: 30,
    h: 20,
    fr: 30,
    ip: 10,
    op: 16,
    layers: [
      {
        ty: 4,
        ind: 1,
        ip: 10,
        op: 16,
        shapes: [
          { ty: "rc", p: { k: [10, 5] }, s: { k: [20, 10] } },
          { ty: "fl", c: { k: [1, 0, 0, 1] } },
        ],
        ks: {
          o: {
            a: 1,
            k: [
              { t: 10, s: [100], h: 1 },
              { t: 13, s: [25], h: 1 },
              { t: 15, s: [50] },
            ],
          },
        },
        ...layer,
      },
    ],
    ...document,
  });
}

test("nonzero in-point, held values and the exclusive out-point survive compilation", () => {
  const { svg, timeline } = compile(rectangle({ ln: "unscoped", cl: "custom" }));
  assert.doesNotMatch(svg, /unscoped|custom/);
  assert.match(svg, /fill="rgb\(255,0,0\)"/);
  assert.equal(timeline.fps, 30);
  assert.equal(timeline.frames, 6);
  const opacity = timeline.tracks.find((track) => track.attribute === "opacity");
  assert.deepEqual(opacity.starts, [0, 3, 5]);
  assert.deepEqual(opacity.values, ["1", "0.25", "0.5"]);
});

test("the same input compiles deterministically, with independently scoped SVG references", () => {
  const compiled = compile(rectangle());
  assert.deepEqual(compile(rectangle()), compiled);
  const first = scopeSvg(compiled.svg, "one");
  const second = scopeSvg(compiled.svg, "two");
  const doc = JSDOM.fragment(first + second);
  const ids = new Set();
  for (const svg of doc.querySelectorAll("svg")) {
    const clip = svg.querySelector("clipPath").id;
    assert.ok(!ids.has(clip));
    ids.add(clip);
    assert.equal(svg.querySelector("[clip-path]").getAttribute("clip-path"), `url(#${clip})`);
  }
  assert.equal(ids.size, 2);
  assert.throws(() => scopeSvg(compiled.svg, 'x"><script>'), /scope/);
});

test("playback skips repeated writes and supports seeks in both directions", () => {
  const { svg, timeline } = compile(rectangle());
  const element = JSDOM.fragment(svg).querySelector("svg");
  const node = element.querySelector("[data-ll]");
  const render = createRenderer(element, timeline);
  const poster = element.outerHTML;
  const writes = [];
  const set = node.setAttribute.bind(node);
  node.setAttribute = (name, value) => {
    writes.push([name, value]);
    set(name, value);
  };
  for (const frame of [0, 2, 3, 3.9, 4, 90, 3, -1]) render(frame);
  assert.deepEqual(
    writes,
    ["0.25", "0.5", "0.25", "1"].map((value) => ["opacity", value]),
  );
  assert.equal(element.outerHTML, poster);
  assert.throws(() => render(NaN), /finite/);
  node.remove();
  assert.throws(() => createRenderer(element, timeline), /do not match/);
});

test("a hidden layer restores its initial style on replay", () => {
  const { svg, timeline } = compile(rectangle({ ip: 12, op: 15 }));
  const element = JSDOM.fragment(svg).querySelector("svg");
  const render = createRenderer(element, timeline);
  const artwork = element.querySelector("path[fill]").parentElement;
  assert.equal(artwork.style.display, "none");
  render(2);
  assert.notEqual(artwork.style.display, "none");
  render(5);
  assert.equal(artwork.style.display, "none");
  render(0);
  assert.equal(artwork.style.display, "none");
});

test("only visibility ticks outside a layer's active interval, including nested paints", () => {
  const source = JSON.parse(rectangle({ ip: 12, op: 14 }));
  const [layer] = source.layers;
  layer.shapes[1].c = {
    a: 1,
    k: [
      { t: 10, s: [1, 0, 0, 1] },
      { t: 15, s: [0, 0, 1, 1] },
    ],
  };
  const { svg, timeline } = compile(JSON.stringify(source));
  const tracks = Object.fromEntries(timeline.tracks.map((track) => [track.attribute, track]));
  assert.deepEqual(tracks.style.starts, [0, 2, 4]);
  assert.deepEqual(tracks.fill.starts, [0, 3]);
  assert.deepEqual(tracks.opacity.starts, [0, 3]);
  const element = JSDOM.fragment(svg).querySelector("svg");
  const path = element.querySelector("path[fill]");
  const seek = createRenderer(element, timeline);
  seek(5);
  assert.equal(path.parentElement.style.display, "none");
  seek(2);
  assert.equal(path.getAttribute("fill"), "rgb(153,0,102)");
  seek(3);
  assert.equal(path.getAttribute("fill"), "rgb(102,0,153)");
});

test("a nested composition can hold, advance and rewind its own clock in seconds", () => {
  const document = JSON.parse(rectangle());
  const [child] = document.layers;
  document.assets = [{ id: "art", w: 30, h: 20, layers: [child] }];
  document.layers = [
    {
      ty: 0,
      ip: 10,
      op: 16,
      refId: "art",
      tm: {
        a: 1,
        k: [
          { t: 10, s: [10 / 30], h: 1 },
          { t: 12, s: [13 / 30], h: 1 },
          { t: 13, s: [15 / 30], h: 1 },
          { t: 15, s: [10 / 30] },
        ],
      },
    },
  ];
  const { svg, timeline } = compile(JSON.stringify(document));
  const element = JSDOM.fragment(svg).querySelector("svg");
  const render = createRenderer(element, timeline);
  const layer = element.querySelector("path[fill]").parentElement;
  for (const [frame, opacity] of ["1", "1", "0.25", "0.5", "0.5", "1"].entries()) {
    render(frame);
    assert.equal(layer.getAttribute("opacity"), opacity);
  }
  assert.equal(element.querySelectorAll("clipPath").length, 1);
});

test("repeated contours share geometry and keep independent paint and playback", () => {
  const document = JSON.parse(rectangle());
  const [first] = document.layers;
  first.shapes[0] = { ty: "el", s: { k: [13, 7] }, p: { k: [10, 5] } };
  const second = structuredClone(first);
  second.ind = 2;
  second.shapes[1].c.k = [0, 1, 0, 1];
  second.ks = {};
  document.layers.push(second);
  const { svg, timeline } = compile(JSON.stringify(document));
  const element = JSDOM.fragment(scopeSvg(svg, "art")).querySelector("svg");
  const paths = element.querySelectorAll("path");
  assert.equal(paths.length, 1);
  const instances = [...element.querySelectorAll("use")];
  assert.deepEqual(
    instances.map((node) => node.getAttribute("fill")),
    ["rgb(0,255,0)", "rgb(255,0,0)"],
  );
  for (const node of instances) assert.equal(node.getAttribute("href"), `#${paths[0].id}`);
  createRenderer(element, timeline)(3);
  assert.deepEqual(
    instances.map((node) => node.parentElement.getAttribute("opacity")),
    ["1", "0.25"],
  );
});

test("malformed documents fail with compiler diagnostics and do not poison later builds", () => {
  assert.throws(() => compile("{"), /Invalid JSON/);
  assert.throws(() => compile(rectangle({}, { fr: 0 })), /fr/);
  assert.throws(() => compile(rectangle({ parent: 1 })), /cycl|parent/i);
  assert.throws(() => compile(rectangle({ ty: 0, refId: "missing" })), /refId/);
  assert.equal(compile(rectangle()).timeline.frames, 6);
});

test("external files, injected expressions and unsupported layers fail at build time", () => {
  assert.throws(() => compile(rectangle({}, { segments: [{}] })), /segments/);
  for (const p of [
    "https://example.org/file.png",
    "file:///secret",
    "data:image/svg+xml;base64,AA==",
  ]) {
    assert.throws(() => compile(rectangle({}, { assets: [{ id: "image", p }] })), /embedded/);
  }
  assert.throws(() => compile(rectangle({ ty: 2, refId: "missing" })), /embedded/);
  assert.throws(() => compile(rectangle({ ks: { o: { x: "1+1" } } })), /expression/i);
  assert.throws(() => compile(rectangle({ ty: 13 })), /layer type/);
  assert.throws(() => compile(rectangle({ ef: [{ ty: 2 }] })), /effect/);
  assert.throws(() => compile(rectangle({ ty: 1, sc: "#ffffff" })), /layer type 1/);
});
