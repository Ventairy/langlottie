import assert from "node:assert/strict";
import { once } from "node:events";
import { beforeEach, test } from "node:test";
import { isolateArtwork } from "../dist/artwork.js";
import { atlas } from "../dist/atlas.js";
import { availablePixels, reserve } from "../dist/budget.js";
import {
  artwork,
  frames,
  layers,
  motion,
  mount,
  register,
  tick,
  timeline,
  visibility,
} from "./browser.mjs";

// jsdom has no compositor. Retain the native effect boundaries and drive
// document time and animation time independently to detect clock drift.
const animations = [];
const templates = [];
window.CSS = { supports: () => true };
window.KeyframeEffect = class {
  constructor(original, keyframes) {
    if (keyframes) {
      this.keyframes = keyframes;
      templates.push(this);
    } else {
      this.keyframes = original.keyframes;
    }
  }
  updateTiming(timing) {
    this.timing = timing;
  }
};
window.Animation = class {
  constructor(effect) {
    this.effect = effect;
    animations.push(this);
  }
  cancel() {
    this.cancelled = true;
  }
};

const fallback = async () => ({ default: timeline });
const source = { load: async () => ({ default: layers }), shape: false, blend: false };
register("Native", fallback, source);

test("a local sheet scales the whole grid and leaves its source artwork untouched", () => {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.innerHTML = '<defs/><g><path data-ll="" fill="red"/><path data-ll="" stroke="black"/></g>';
  const poster = svg.outerHTML;
  const sheet = atlas(svg, {
    local: true,
    scale: 0.5,
    tiles: [
      {
        x: 72,
        y: 36,
        paths: [
          { node: 1, attributes: { "stroke-width": "3", d: "M0,1 L4,4" } },
          { node: 0, attributes: { fill: "rgb(0,0,12)" } },
        ],
      },
    ],
  });
  const [stroke, fill] = sheet.children;
  assert.equal(stroke.getAttribute("transform"), "scale(0.5) translate(72 36)");
  assert.equal(stroke.getAttribute("stroke-width"), "3");
  assert.equal(stroke.getAttribute("stroke"), "black");
  assert.equal(fill.getAttribute("fill"), "rgb(0,0,12)");
  assert.equal(svg.outerHTML, poster);
});

beforeEach(() => {
  animations.length = 0;
});

test("poster paint references resolve inside the shadow tree on first adoption", (t) => {
  const host = document.createElement("div");
  host.innerHTML = `<svg>
    <defs><linearGradient id="paint"/><mask id="cover"/></defs>
    <path d="M0 0" fill="url(#paint)" mask="url(#cover)" stroke="red"/>
  </svg>`;
  const svg = host.firstElementChild;
  const path = svg.querySelector("path");
  const poster = svg.outerHTML;
  const bound = [];
  const set = path.setAttribute.bind(path);
  t.mock.method(path, "setAttribute", (name, value) => {
    assert.equal(path.getRootNode(), host.shadowRoot);
    assert.ok(host.shadowRoot.getElementById(value.slice(5, -1)));
    bound.push(name);
    set(name, value);
  });

  isolateArtwork(host, svg);
  isolateArtwork(host, svg);
  assert.deepEqual(bound, ["fill", "mask"]);
  assert.equal(svg.outerHTML, poster);
});

test("a native loop yields the main thread and reads its displayed frame from the animation", async (t) => {
  const player = mount(t, { autoplay: false }, "Native");
  const poster = player.querySelector("svg");
  const original = artwork(player);
  const ready = once(player, "ready");
  player.play();
  await ready;
  assert.equal(animations.length, 1);
  const [animation] = animations;
  assert.equal(animation.effect.target.querySelector("svg"), poster);
  assert.equal(animation.effect.keyframes.easing, "steps(1,end)");
  tick(110);
  assert.equal(animation.startTime, 110);
  assert.equal(frames.size, 0);
  animation.currentTime = 750;
  assert.equal(player.currentFrame, 6);
  assert.equal(player.progress, 0.5);
  player.pause();
  assert.equal(animation.startTime, null);
  assert.equal(player.currentFrame, 6);
  player.seek(8);
  assert.equal(player.currentFrame, 8);
  assert.equal(Math.floor(animation.currentTime * 0.024), 8);
  player.remove();
  assert.ok(animation.cancelled);
  assert.equal(artwork(player), original);

  const again = once(player, "ready");
  document.body.append(player);
  await again;
  assert.equal(player.currentFrame, 8);
  assert.equal(animations.length, 2);
  assert.equal(animations[1].effect.target.querySelector("svg"), poster);
});

test("WebViews without container units size the drawing on resize and still use native motion", async (t) => {
  t.mock.method(window.CSS, "supports", (name) => name !== "container-type");
  let measured;
  let resize;
  window.ResizeObserver = class {
    constructor(callback) {
      resize = (width, height) => callback([{ contentRect: { width, height } }]);
    }
    observe(target) {
      measured = target;
    }
    disconnect() {
      measured = undefined;
    }
  };
  t.after(() => {
    delete window.ResizeObserver;
  });
  register("Measured", fallback, source);
  const player = mount(t, { "data-lottie-effects": 1 }, "Measured");
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;

  assert.equal(measured, player.shadowRoot.querySelector(".viewport"));
  const clip = measured.querySelector(".clip.measured");
  resize(240, 128);
  assert.equal(clip.style.width, "128px");
  assert.equal(clip.style.getPropertyValue("--w"), "240px");
  resize(110.5, 300);
  assert.equal(clip.style.width, "110.5px");
  assert.equal(clip.style.getPropertyValue("--h"), "300px");
  tick(100);
  assert.equal(animations.length, 1);
  assert.equal(frames.size, 0);
  player.remove();
  assert.equal(measured, undefined);
});

test("without a way to size native layers the original SVG stays in use", async (t) => {
  t.mock.method(window.CSS, "supports", (name) => name !== "container-type");
  register("Unmeasured", fallback, source);
  const player = mount(t, { "data-lottie-effects": 1 }, "Unmeasured");
  const poster = player.querySelector("svg");
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  assert.equal(player.shadowRoot.firstElementChild, poster);
  assert.equal(animations.length, 0);
});

test("copies share parsed keyframes without sharing targets, rate or repeat count", async (t) => {
  const first = mount(t, { autoplay: false }, "Native");
  const second = mount(t, { autoplay: false, loop: false, speed: 2 }, "Native");
  const ready = Promise.all([once(first, "ready"), once(second, "ready")]);
  first.play();
  second.play();
  await ready;
  const [a, b] = animations;
  assert.equal(a.effect.keyframes, b.effect.keyframes);
  assert.notEqual(a.effect.target, b.effect.target);
  assert.equal(a.effect.timing.duration, 500);
  assert.equal(b.effect.timing.duration, 250);
  assert.equal(a.effect.timing.iterations, Infinity);
  assert.equal(b.effect.timing.iterations, 1);
  assert.ok(templates.every((t) => !t.target && !t.timing));
  tick(0);
  tick(250);
  assert.equal(second.finished, true);
  assert.equal(second.progress, 1);
  assert.equal(first.paused, false);
});

test("adding a listener wakes a native loop and aborting releases it again", async (t) => {
  const player = mount(t, { autoplay: false }, "Native");
  const ready = once(player, "ready");
  player.play();
  await ready;
  tick(100);
  assert.equal(frames.size, 0);
  const controller = new AbortController();
  const displayed = [];
  player.addEventListener("frame", () => displayed.push(player.currentFrame), {
    signal: controller.signal,
  });
  tick(350);
  controller.abort();
  animations[0].currentTime = 500;
  tick(600);
  tick(616);
  assert.deepEqual(displayed, [6]);
  assert.equal(frames.size, 0);
  assert.equal(player.currentFrame, 0);
});

test("one-shot progress cannot go backwards when the last listener leaves", async (t) => {
  t.mock.method(performance, "now", () => 1300);
  const player = mount(t, { autoplay: false, loop: false }, "Native");
  const ready = once(player, "ready");
  player.play();
  await ready;
  player.addEventListener("frame", () => {}, { once: true });
  tick(1000);
  tick(1250);
  animations[0].currentTime = 125;
  tick(1300);
  assert.equal(frames.size, 0);
  assert.equal(player.currentFrame, 7);
  animations[0].currentTime = 375;
  assert.equal(player.currentFrame, 9);
});

test("a sleeping SVG track follows the current native iteration after a loop", async (t) => {
  t.mock.method(performance, "now", () => 1500);
  register("Hybrid", fallback, {
    ...source,
    load: async () => ({
      default: {
        ...layers,
        tracks: [{ node: 0, attribute: "opacity", starts: [0, 9], values: [null, "0.5"] }],
      },
      holds: [0, 9, 9, 12],
    }),
  });
  const player = mount(t, { autoplay: false }, "Hybrid");
  const ready = once(player, "ready");
  player.play();
  await ready;
  // Observe the initial frame and let the first callback of the next lap sleep.
  player.addEventListener("frame", () => {}, { once: true });
  tick(1000);
  tick(1450);
  tick(1500);
  assert.equal(frames.size, 0);
  animations[0].currentTime = 625;
  assert.equal(player.currentFrame, 3);
  player.pause();
  assert.equal(player.progress, 0.25);
});

test("rejected effects fall back to the original SVG before becoming ready", async (t) => {
  t.mock.method(window.KeyframeEffect.prototype, "updateTiming", () => {
    throw Error("unsupported");
  });
  const player = mount(t, { autoplay: false }, "Native");
  const poster = player.querySelector("svg");
  const original = artwork(player);
  const ready = once(player, "ready");
  player.play();
  await ready;
  assert.equal(animations.length, 0);
  assert.equal(player.shadowRoot.querySelector("svg"), poster);
  tick(0);
  tick(250);
  assert.notEqual(artwork(player), original);
  assert.equal(player.currentFrame, 6);
});

test("players observing the same ancestor share a compositor budget and release detached requests", async (t) => {
  const props = { observe: "body", "data-lottie-effects": 30 };
  const left = mount(t, props, "Native");
  const right = mount(t, props, "Native");
  const ready = Promise.all([once(left, "ready"), once(right, "ready")]);
  visibility(document.body, 1);
  await ready;
  assert.equal(animations.length, 0);
  const next = mount(t, props, "Native");
  mount(t, props, "Native").remove();
  const loaded = once(next, "ready");
  visibility(document.body, 1);
  await loaded;
  assert.equal(animations.length, 1);
  visibility(document.body, 0);
  assert.equal(animations[0].startTime, null);
});

test("one heavy timeline can fall back without disabling native playback for its neighbors", async (t) => {
  register("Simple", fallback, { ...source });
  register("Svg", fallback);
  const large = { observe: "body", "data-lottie-effects": 30 };
  const first = mount(t, large, "Native");
  const next = mount(t, large, "Native");
  const svg = mount(t, { observe: "body" }, "Svg");
  const simple = mount(t, { observe: "body", "data-lottie-effects": 1 }, "Simple");
  const ready = Promise.all([first, next, svg, simple].map((player) => once(player, "ready")));
  visibility(document.body, 1);
  await ready;
  assert.equal(animations.length, 1);
  assert.ok(simple.shadowRoot.contains(animations[0].effect.target));
});

test("small sheets keep their place even when a larger drawing enters the batch first", async (t) => {
  const props = { observe: "body", "data-lottie-effects": 1 };
  function sheet(name, side) {
    register(name, fallback, {
      ...source,
      atlas: { ratio: 1, width: side, height: side, area: side * side },
    });
    return mount(t, props, name);
  }
  const large = sheet("Large", 20);
  const small = sheet("Small", 16);
  const ready = Promise.all([once(large, "ready"), once(small, "ready")]);
  visibility(document.body, 1);
  await ready;
  assert.equal(animations.length, 1);
  assert.ok(small.shadowRoot.contains(animations[0].effect.target));
});

test("reduced motion needs only the still SVG and never creates effects", async (t) => {
  motion.matches = true;
  const player = mount(t, { "data-lottie-effects": 2 }, "Native");
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  assert.equal(animations.length, 0);
  assert.equal(frames.size, 0);
  assert.equal(player.currentFrame, 0);
});

test("vector sheets share a pixel budget and release it on disconnect", () => {
  const sheet = { ratio: 2, width: 8, height: 4, area: 32 };
  assert.equal(reserve(sheet), undefined);
  assert.equal(reserve(sheet, { width: 513, height: 257 }), undefined);
  assert.equal(reserve({ ...sheet, area: 64 }, { width: 400, height: 200 }), undefined);
  const first = reserve(sheet, { width: 512, height: 1000 });
  assert.ok(first);
  assert.equal(reserve(sheet, { width: 1000, height: 256 }), undefined);
  first.release();
  const second = reserve(sheet, { width: 1000, height: 256 });
  assert.ok(second);
  second.release();
});

test("growing past the sheet limit preserves the live position while fetching the SVG", async (t) => {
  let notify;
  window.ResizeObserver = class {
    constructor(callback) {
      notify = callback;
    }
    observe() {}
    disconnect() {
      notify = undefined;
    }
  };
  t.after(() => {
    delete window.ResizeObserver;
  });
  const request = Promise.withResolvers();
  register("Growing", () => request.promise, {
    ...source,
    atlas: { ratio: 1, width: 5, height: 5, area: 25 },
  });
  const player = mount(t, { "data-lottie-effects": 1 }, "Growing");
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  tick(100);
  const [animation] = animations;
  animation.currentTime = 125;
  notify([{ contentRect: { width: 128, height: 128 } }]);
  assert.equal(player.currentFrame, 3);
  notify([{ contentRect: { width: 512, height: 512 } }]);
  assert.equal(notify, undefined);
  assert.ok(!animation.cancelled);
  animation.currentTime = 250;
  let duplicate = 0;
  player.addEventListener("ready", () => duplicate++);
  request.resolve({ default: timeline });
  await request.promise;
  assert.ok(animation.cancelled);
  assert.equal(duplicate, 0);
  assert.equal(player.currentFrame, 6);
  assert.equal(player.paused, false);
  assert.equal(player.shadowRoot.firstElementChild.localName, "svg");
  tick(350);
  tick(475);
  assert.equal(player.currentFrame, 9);
});
test("a crowded batch keeps one renderer when only some sheets would fit", async (t) => {
  register("Sheet", fallback, { ...source, atlas: { ratio: 1, width: 16, height: 16, area: 256 } });
  const props = { observe: "body", "data-lottie-effects": 1 };
  const players = Array.from({ length: 3 }, () => mount(t, props, "Sheet"));
  const ready = Promise.all(players.map((p) => once(p, "ready")));
  visibility(document.body, 1);
  await ready;
  assert.equal(animations.length, 0);
  const solo = mount(t, props, "Sheet");
  const loaded = once(solo, "ready");
  visibility(document.body, 1);
  await loaded;
  assert.equal(animations.length, 1);
});

function drawSetup(t, name, { stroke = false, available = true } = {}) {
  const log = [];
  const ctx = {
    resetTransform() {},
    setTransform(...args) {
      this.transform = args;
    },
    clearRect() {
      log.push("clear");
    },
    fill(path, rule) {
      log.push([path.d, rule, this.fillStyle, this.globalAlpha]);
    },
    setLineDash(pattern) {
      this.pattern = pattern;
    },
    stroke(path) {
      log.push([path.d, this.strokeStyle, this.pattern, this.lineDashOffset]);
    },
  };
  t.mock.method(window.HTMLCanvasElement.prototype, "getContext", () => (available ? ctx : null));
  globalThis.Path2D = class {
    constructor(d) {
      this.d = d;
    }
  };
  let resize;
  window.ResizeObserver = class {
    constructor(onResize) {
      resize = (width, height) => onResize([{ contentRect: { width, height } }]);
    }
    observe() {}
    disconnect() {
      resize = undefined;
    }
  };
  t.after(() => {
    delete globalThis.Path2D;
    delete window.ResizeObserver;
  });
  const sheet = {
    local: true,
    scale: 0.5,
    width: 21,
    height: 21,
    contour: {
      node: 0,
      x: -0.25,
      y: 0,
      width: 1,
      height: 0.5,
      starts: [0, 3, 7],
      order: [0, 1, 0],
    },
    tiles: stroke
      ? [{ paths: [{ node: 0, offset: "0" }] }, { paths: [{ node: 0, offset: "-4" }] }]
      : [{ paths: [{ node: 0, d: "M1 2" }] }, { paths: [] }],
  };
  register(name, fallback, {
    ...source,
    atlas: { ratio: 1, width: 21, height: 21, area: 441 },
    contours: { ratio: 1, cells: [[0.5, 0.25]] },
    load: async () => ({ default: { ...layers, layers: [{ sheet }] } }),
  });
  const player = mount(t, { "data-lottie-effects": 1 }, name);
  const svg = player.querySelector("svg");
  const paint = stroke
    ? 'stroke="black" stroke-width="1" stroke-dasharray="4 2"'
    : 'fill="red" fill-opacity=".75" fill-rule="evenodd"';
  svg.innerHTML = `<defs/><g><path data-ll="" d="M1 2" ${paint}/></g>`;
  return { ctx, log, svg, player, resize: (width, height) => resize(width, height) };
}

test("large fills draw one pose, clear empty intervals and release the buffer on disconnect", async (t) => {
  const { ctx, log, svg, player, resize } = drawSetup(t, "LargeFill");
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  const canvas = player.shadowRoot.querySelector("canvas");
  assert.equal(canvas.width, 50);
  assert.equal(canvas.height, 25);
  assert.deepEqual(ctx.transform.slice(0, 5), [50 / 32, 0, 0, 50 / 32, 12.5]);
  const first = ["M1 2", "evenodd", "red", 0.75];
  tick(100);
  tick(200);
  assert.deepEqual(log, ["clear", first]);
  tick(300);
  assert.deepEqual(log, ["clear", first, "clear"]);
  player.pause();
  player.seek(8);
  assert.deepEqual(log.at(-1), first);
  resize(30, 60);
  assert.equal(canvas.width, 15);
  assert.equal(canvas.height, 8);
  assert.deepEqual(log.at(-1), first);
  player.seek(4);
  assert.equal(log.at(-1), "clear");
  player.remove();
  assert.equal(canvas.width, 0);
  assert.equal(player.shadowRoot.querySelector("svg"), svg);
});

test("dashes keep their source phase, including on context restoration", async (t) => {
  const { log, player } = drawSetup(t, "LargeDash", { stroke: true });
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  player.pause();
  player.seek(3);
  const last = ["M1 2", "black", [4, 2], -4];
  assert.deepEqual(log.at(-1), last);
  log.length = 0;
  player.shadowRoot.querySelector("canvas").dispatchEvent(new Event("contextrestored"));
  assert.deepEqual(log, ["clear", last]);
  player.seek(0);
  assert.equal(log.at(-1).at(-1), 0);
});

test("unavailable 2D context retains the original SVG and releases its reservation", async (t) => {
  const before = availablePixels();
  const { player, svg } = drawSetup(t, "NoCanvas", { available: false });
  const ready = once(player, "ready");
  visibility(player, 1);
  await ready;
  assert.equal(player.shadowRoot.querySelector("svg"), svg);
  assert.equal(player.shadowRoot.querySelector("canvas"), null);
  assert.equal(availablePixels(), before);
});
