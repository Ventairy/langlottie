import assert from "node:assert/strict";
import { once } from "node:events";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "langlottie";
import { prepare } from "../dist/render.js";
import { bouncingDot } from "./fixture.mjs";

// Drive the browser clock and viewport explicitly. The component, SVG and renderer
// all run unchanged, including the dynamic-import boundary.
const { window } = new JSDOM("", { pretendToBeVisual: true });
const motion = Object.assign(new window.EventTarget(), { matches: false });
const observers = new Set();
const frames = new Map();
let id = 0;
Object.assign(globalThis, {
  window,
  document: window.document,
  customElements: window.customElements,
  HTMLElement: window.HTMLElement,
  AbortController: window.AbortController,
  Event: window.Event,
  EventTarget: window.EventTarget,
  ErrorEvent: window.ErrorEvent,
  matchMedia: () => motion,
  requestAnimationFrame(callback) {
    frames.set(++id, callback);
    return id;
  },
  cancelAnimationFrame(handle) {
    frames.delete(handle);
  },
});
globalThis.IntersectionObserver = window.IntersectionObserver = class {
  constructor(callback) {
    this.callback = callback;
  }
  observe(target) {
    this.target = target;
    observers.add(this);
  }
  disconnect() {
    observers.delete(this);
  }
};

const { register } = await import("../dist/client.js");
const { svg, timeline } = compile(bouncingDot());
function mount(t, props, name = "Dot") {
  const { markup, attributes } = prepare(props, name, timeline.frames, svg);
  const element = document.createElement("astro-lottie");
  for (const [key, value] of Object.entries(attributes)) {
    if (value !== undefined) element.setAttribute(key, value);
  }
  element.innerHTML = markup;
  document.body.append(element);
  t.after(() => {
    element.remove();
    motion.matches = false;
    assert.equal(observers.size, 0);
    assert.equal(frames.size, 0);
  });
  return element;
}

function visibility(target, ...ratios) {
  for (const observer of observers) {
    if (observer.target === target) {
      observer.callback(
        ratios.map((ratio) => ({ isIntersecting: ratio > 0, intersectionRatio: ratio })),
      );
    }
  }
}

function tick(milliseconds) {
  const callbacks = [...frames.values()];
  frames.clear();
  for (const callback of callbacks) callback(milliseconds);
}

register("Dot", async () => ({ default: timeline }));

test("a manual one-shot honors speed and allows replay", async (t) => {
  const element = mount(t, { autoplay: false, loop: false, speed: 2 });
  assert.equal(element.paused, true);
  assert.equal(element.finished, false);
  assert.equal(element.progress, 0);
  const samples = [];
  element.addEventListener("frame", () => {
    samples.push([element.currentFrame, element.progress]);
  });
  const first = element.innerHTML;
  const ready = once(element, "ready");
  element.play();
  await ready;
  tick(0);
  assert.equal(element.paused, false);
  tick(125);
  assert.deepEqual(samples.at(-1), [6, 0.5]);
  assert.notEqual(element.innerHTML, first);
  const completed = once(element, "finish");
  tick(250);
  await completed;
  assert.deepEqual(samples.at(-1), [element.totalFrames - 1, 1]);
  assert.equal(element.finished, true);
  assert.equal(element.paused, true);
  assert.equal(frames.size, 0);
  element.play();
  assert.equal(element.finished, false);
  assert.equal(element.progress, 0);
  tick(500);
  assert.equal(element.innerHTML, first);
  element.pause();
  assert.equal(element.paused, true);
  assert.equal(frames.size, 0);
});

test("looping wraps progress without finishing and paused seeks update it immediately", async (t) => {
  const element = mount(t, { autoplay: false });
  const ready = once(element, "ready");
  element.play();
  await ready;
  tick(0);
  tick(625);
  assert.equal(element.currentFrame, 3);
  assert.equal(element.progress, 0.25);
  assert.equal(element.finished, false);
  element.pause();
  element.seek(6);
  assert.equal(element.progress, 0.5);
  assert.equal(element.currentFrame, 6);
  assert.equal(element.paused, true);
});

test("a manual player preloads near the viewport but waits for play()", async (t) => {
  const element = mount(t, { autoplay: false });
  const ready = once(element, "ready");
  visibility(element, 1);
  await ready;
  assert.equal(frames.size, 0);
  element.play();
  assert.equal(frames.size, 1);
});

test("a play request survives registration of its timeline after another component", async (t) => {
  const element = mount(t, { autoplay: false }, "Late");
  const ready = once(element, "ready");
  element.play();
  assert.equal(frames.size, 0);
  register("Late", async () => ({ default: timeline }));
  await ready;
  assert.equal(frames.size, 1);
});

test("a pending seek is applied when its module registers", async (t) => {
  const element = mount(t, { autoplay: false }, "Seek");
  const first = element.innerHTML;
  const ready = once(element, "ready");
  element.seek(6);
  register("Seek", async () => ({ default: timeline }));
  await ready;
  assert.notEqual(element.innerHTML, first);
  assert.equal(frames.size, 0);
});

test("late registration skips disconnected instances", async (t) => {
  const element = mount(t, { autoplay: false }, "Detached");
  element.play();
  element.remove();
  register("Detached", async () => ({ default: timeline }));
  assert.equal(observers.size, 0);
  const ready = once(element, "ready");
  document.body.append(element);
  await ready;
  assert.equal(frames.size, 1);
});

test("a stale import cannot start playback after reconnection", async (t) => {
  const stale = Promise.withResolvers();
  const current = Promise.withResolvers();
  const imports = [stale, current];
  register("Reconnect", () => imports.shift().promise);
  const element = mount(t, { autoplay: false }, "Reconnect");
  element.play();
  element.remove();
  document.body.append(element);
  stale.resolve({ default: timeline });
  await stale.promise;
  assert.equal(element.dataset.lottieReady, undefined);
  assert.equal(frames.size, 0);
  const ready = once(element, "ready");
  current.resolve({ default: timeline });
  await ready;
  assert.equal(frames.size, 1);
});

test("reconnecting a player allows seeking to the original artwork", async (t) => {
  const element = mount(t, { autoplay: false });
  const first = element.innerHTML;
  const ready = once(element, "ready");
  element.seek(6);
  await ready;
  assert.notEqual(element.innerHTML, first);
  element.remove();
  const rebound = once(element, "ready");
  document.body.append(element);
  element.seek(0);
  await rebound;
  assert.equal(element.innerHTML, first);
});

test("preparing a timeline does not advance playback before the target is visible", async (t) => {
  const element = mount(t, { threshold: 0.8 });
  const ready = once(element, "ready");
  visibility(element, 0.5);
  await ready;
  assert.equal(frames.size, 0);
  visibility(element, 0.9);
  tick(0);
  tick(100);
  const paused = element.innerHTML;
  visibility(element, 0);
  assert.equal(frames.size, 0);
  visibility(element, 1);
  tick(5000);
  assert.equal(element.innerHTML, paused);
  tick(5100);
  assert.notEqual(element.innerHTML, paused);
});

test("only the latest intersection in a batch controls playback", async (t) => {
  const element = mount(t, { observe: "body", threshold: 0.8 });
  const ready = once(element, "ready");
  visibility(document.body, 1, 0.5);
  await ready;
  assert.equal(frames.size, 0);
  visibility(document.body, 0, 1);
  assert.equal(frames.size, 1);
  visibility(document.body, 1, 0);
  assert.equal(frames.size, 0);
});

test("reduced motion keeps a still frame and never queues animation work", async (t) => {
  motion.matches = true;
  const element = mount(t, { stillFrame: 8 });
  const first = element.innerHTML;
  await once(element, "ready");
  assert.notEqual(element.innerHTML, first);
  visibility(element, 1);
  assert.equal(frames.size, 0);
  motion.matches = false;
  motion.dispatchEvent(new window.Event("change"));
  tick(0);
  assert.equal(element.innerHTML, first);
});

test("a paused seek is preserved behind the reduced-motion still frame", async (t) => {
  const element = mount(t, { autoplay: false, stillFrame: 8 });
  const first = element.innerHTML;
  const ready = once(element, "ready");
  element.seek(6);
  await ready;
  motion.matches = true;
  motion.dispatchEvent(new window.Event("change"));
  const still = element.innerHTML;
  assert.notEqual(still, first);
  element.seek(0);
  assert.equal(element.innerHTML, still);
  motion.matches = false;
  motion.dispatchEvent(new window.Event("change"));
  assert.equal(element.innerHTML, first);
  assert.equal(frames.size, 0);
});

test("an error handler can immediately retry a failed timeline load", async (t) => {
  let attempts = 0;
  register("Retry", async () => {
    if (++attempts === 1) throw new Error("Offline");
    return { default: timeline };
  });
  const element = mount(t, { autoplay: false }, "Retry");
  element.addEventListener("error", () => element.play(), { once: true });
  const error = once(element, "error");
  element.play();
  await error;
  assert.equal(attempts, 2);
  assert.equal(element.dataset.lottieReady, "");
  assert.equal(frames.size, 1);
});

test("a missing timeline leaves the original SVG visible", async (t) => {
  const element = mount(t, {}, "Unavailable");
  register("Unavailable", async () => {
    throw new Error("Offline");
  });
  const first = element.innerHTML;
  const error = once(element, "error");
  visibility(element, 1);
  const [event] = await error;
  assert.equal(event.error.message, "Offline");
  assert.equal(element.innerHTML, first);
  assert.equal(frames.size, 0);
});
