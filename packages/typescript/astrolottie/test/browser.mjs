import assert from "node:assert/strict";
import { JSDOM } from "jsdom";
import { compile } from "langlottie";
import { prepare } from "../dist/render.js";
import { bouncingDot } from "./fixture.mjs";

// Drive the browser clock and viewport explicitly. The component, SVG and renderer
// all run unchanged, including the dynamic-import boundary.
const { window } = new JSDOM("", { pretendToBeVisual: true });
// jsdom implements constructable sheets, but has no rendering pipeline.
Object.defineProperty(window.ShadowRoot.prototype, "adoptedStyleSheets", {
  writable: true,
  value: [],
});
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
  targets = new Set();
  constructor(callback) {
    this.callback = callback;
  }
  observe(target) {
    this.targets.add(target);
    observers.add(this);
  }
  unobserve(target) {
    this.targets.delete(target);
    if (!this.targets.size) observers.delete(this);
  }
  disconnect() {
    this.targets.clear();
    observers.delete(this);
  }
};

const { register } = await import("../dist/client.js");
const { svg, timeline, layers } = compile(bouncingDot(), { layers: true });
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
    if (document.body.childElementCount) return;
    document.body.replaceChildren();
    motion.matches = false;
    assert.equal(observers.size, 0);
    assert.equal(frames.size, 0);
  });
  return element;
}

function artwork(player) {
  return (player.shadowRoot ?? player).querySelector("svg").outerHTML;
}

function visibility(target, ...ratios) {
  for (const observer of observers) {
    if (observer.targets.has(target)) {
      observer.callback(
        ratios.map((ratio) => ({
          target,
          isIntersecting: ratio > 0,
          intersectionRatio: ratio,
          boundingClientRect: { width: 100, height: 100 },
        })),
      );
    }
  }
}

function tick(milliseconds) {
  const callbacks = [...frames.values()];
  frames.clear();
  for (const callback of callbacks) callback(milliseconds);
}

export { artwork, frames, layers, motion, mount, observers, register, tick, timeline, visibility };
