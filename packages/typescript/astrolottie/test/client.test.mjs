import assert from "node:assert/strict";
import { once } from "node:events";
import { test } from "node:test";
import {
  artwork,
  frames,
  motion,
  mount,
  observers,
  register,
  tick,
  timeline,
  visibility,
} from "./browser.mjs";

register("Dot", async () => ({ default: timeline }));

// A static first pose, then a jump at frame 9. Use the monotonic clock
// for progress and an independent alarm to simulate a long hold.
register("Held", async () => ({
  default: {
    ...timeline,
    tracks: [{ node: 0, attribute: "opacity", starts: [0, 9], values: [null, "0.5"] }],
  },
  holds: [0, 9, 9, 12],
}));

async function duringHold(t, props = {}) {
  const clock = { currentTime: 1000 };
  const timers = new Map();
  let id = 0;
  t.mock.method(performance, "now", () => clock.currentTime);
  t.mock.method(window, "setTimeout", (fn, ms) => {
    timers.set(++id, { fn, ms });
    return id;
  });
  t.mock.method(window, "clearTimeout", (handle) => timers.delete(handle));
  const player = mount(t, { autoplay: false, ...props }, "Held");
  const ready = once(player, "ready");
  player.play();
  await ready;
  tick(clock.currentTime);
  assert.equal(timers.size, 1);
  assert.equal(frames.size, 0);
  return { player, clock, timers };
}

test("holds keep time without frame callbacks and resume on the original source clock", async (t) => {
  const { player, clock, timers } = await duringHold(t, { loop: false });
  const [alarm] = timers.values();
  assert.ok(alarm.ms > 0 && alarm.ms < 375);
  const first = artwork(player);
  clock.currentTime += 250;
  assert.equal(player.currentFrame, 6);
  assert.equal(player.progress, 0.5);
  assert.equal(artwork(player), first);
  alarm.fn();
  assert.equal(player.currentFrame, 6);
  tick(clock.currentTime + 125);
  assert.equal(player.currentFrame, 9);
  assert.notEqual(artwork(player), first);
  const finished = once(player, "finish");
  for (const { fn } of timers.values()) fn();
  tick(clock.currentTime + 250);
  await finished;
  assert.equal(player.progress, 1);
  assert.equal(player.hasAttribute("data-lottie-playing"), false);
  assert.equal(timers.size, 0);
});

test("a paused hold keeps its elapsed fraction and a seek cancels pending sleep", async (t) => {
  const { player, clock, timers } = await duringHold(t);
  clock.currentTime += 125;
  player.pause();
  assert.equal(timers.size, 0);
  clock.currentTime += 1000;
  assert.equal(player.currentFrame, 3);
  player.play();
  tick(clock.currentTime);
  assert.equal(timers.size, 1);
  player.seek(10);
  assert.equal(timers.size, 0);
  tick(clock.currentTime + 100);
  assert.equal(player.currentFrame, 10);
});

test("attaching a frame listener during a hold wakes the player without a jump", async (t) => {
  const { player, clock, timers } = await duringHold(t);
  const seen = [];
  player.addEventListener("frame", () => seen.push(player.currentFrame));
  assert.equal(timers.size, 0);
  tick(clock.currentTime + 50);
  tick(clock.currentTime + 100);
  assert.deepEqual(seen, [1, 2]);
  assert.equal(frames.size, 1);
});

test("removing a listener lets a long hold sleep again without losing its clock", async (t) => {
  const { player, clock, timers } = await duringHold(t);
  const calls = [];
  function listener(event) {
    assert.equal(this, player);
    calls.push(event.currentTarget.currentFrame);
  }
  player.addEventListener("frame", listener);
  player.addEventListener("frame", listener);
  player.addEventListener("frame", listener, true);
  clock.currentTime += 50;
  tick(clock.currentTime);
  player.removeEventListener("frame", listener, true);
  clock.currentTime += 50;
  tick(clock.currentTime);
  player.removeEventListener("frame", listener);
  clock.currentTime += 50;
  tick(clock.currentTime);
  clock.currentTime += 50;
  tick(clock.currentTime);
  assert.deepEqual(calls, [1, 1, 2]);
  assert.equal(frames.size, 0);
  assert.equal(timers.size, 1);
  clock.currentTime += 50;
  assert.equal(player.currentFrame, 6);
});

test("once and aborted frame listeners do not keep requesting frames", async (t) => {
  const { player, clock, timers } = await duringHold(t);
  const controller = new AbortController();
  const calls = [];
  const listener = {
    handleEvent() {
      assert.equal(this, listener);
      calls.push("observed");
    },
  };
  player.addEventListener("frame", listener, { signal: controller.signal });
  player.addEventListener("frame", () => calls.push("once"), { once: true });
  clock.currentTime += 50;
  tick(clock.currentTime);
  controller.abort();
  clock.currentTime += 50;
  tick(clock.currentTime);
  clock.currentTime += 50;
  tick(clock.currentTime);
  player.addEventListener("frame", listener, { signal: controller.signal });
  assert.deepEqual(calls, ["observed", "once"]);
  assert.equal(frames.size, 0);
  assert.equal(timers.size, 1);
});

test("a constant loop advances through many iterations with no timers or animation requests", async (t) => {
  register("Still", async () => ({ default: { ...timeline, tracks: [] } }));
  let now = 0;
  t.mock.method(performance, "now", () => now);
  t.mock.method(window, "setTimeout", () => assert.fail("Unexpected wake-up"));
  const player = mount(t, { autoplay: false }, "Still");
  const ready = once(player, "ready");
  player.play();
  await ready;
  tick(0);
  now = 1250;
  assert.equal(player.progress, 0.5);
  player.play();
  assert.equal(frames.size, 0);
  player.pause();
  now += 100;
  assert.equal(player.currentFrame, 6);
  player.play();
  tick(now);
  assert.equal(frames.size, 0);
  const next = once(player, "frame");
  tick(now + 125);
  await next;
  assert.equal(player.currentFrame, 9);
});

test("slow playback sleeps until the next source frame even without a hold table", async (t) => {
  let now = 0;
  let wake;
  t.mock.method(performance, "now", () => now);
  t.mock.method(window, "setTimeout", (fn) => {
    wake = fn;
    return 1;
  });
  t.mock.method(window, "clearTimeout", () => {});
  const player = mount(t, { autoplay: false, speed: 0.1 });
  const ready = once(player, "ready");
  player.play();
  await ready;
  tick(0);
  assert.equal(frames.size, 0);
  now = 250;
  assert.equal(player.currentFrame, 0);
  assert.ok(Math.abs(player.progress - 0.05) < 1e-10);
  wake();
  tick(450);
  assert.equal(player.currentFrame, 1);
});

test("reduced motion and disconnect cancel wake-ups and release compositing hints", async (t) => {
  const { player, clock, timers } = await duringHold(t);
  motion.matches = true;
  motion.dispatchEvent(new Event("change"));
  assert.equal(timers.size + frames.size, 0);
  assert.equal(player.hasAttribute("data-lottie-playing"), false);
  motion.matches = false;
  motion.dispatchEvent(new Event("change"));
  tick(clock.currentTime);
  assert.equal(timers.size, 1);
  player.remove();
  assert.equal(timers.size + frames.size, 0);
  assert.equal(player.hasAttribute("data-lottie-playing"), false);
});

test("playback keeps the inline SVG and isolates its writes from page observers", async (t) => {
  const element = mount(t, { autoplay: false });
  const poster = element.querySelector("svg");
  const ready = once(element, "ready");
  element.play();
  await ready;
  assert.equal(element.shadowRoot.querySelector("svg"), poster);
  const observer = new window.MutationObserver(() => {});
  observer.observe(element, { subtree: true, attributes: true });
  const first = artwork(element);
  tick(0);
  tick(100);
  assert.notEqual(artwork(element), first);
  assert.deepEqual(observer.takeRecords(), []);
  observer.disconnect();
});

test("without constructable stylesheets playback continues in the original document", async (t) => {
  const sheet = window.CSSStyleSheet;
  window.CSSStyleSheet = undefined;
  t.after(() => {
    window.CSSStyleSheet = sheet;
  });
  const element = mount(t, { autoplay: false });
  const first = artwork(element);
  const ready = once(element, "ready");
  element.seek(6);
  await ready;
  assert.equal(element.shadowRoot, null);
  assert.notEqual(artwork(element), first);
});

test("a manual one-shot honors speed and allows replay", async (t) => {
  const element = mount(t, { autoplay: false, loop: false, speed: 2 });
  assert.equal(element.paused, true);
  assert.equal(element.finished, false);
  assert.equal(element.progress, 0);
  const samples = [];
  element.addEventListener("frame", () => {
    samples.push([element.currentFrame, element.progress]);
  });
  const first = artwork(element);
  const ready = once(element, "ready");
  element.play();
  await ready;
  tick(0);
  assert.equal(element.paused, false);
  tick(125);
  assert.deepEqual(samples.at(-1), [6, 0.5]);
  assert.notEqual(artwork(element), first);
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
  assert.equal(artwork(element), first);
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
  const first = artwork(element);
  const ready = once(element, "ready");
  element.seek(6);
  register("Seek", async () => ({ default: timeline }));
  await ready;
  assert.notEqual(artwork(element), first);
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
  const first = artwork(element);
  const ready = once(element, "ready");
  element.seek(6);
  await ready;
  assert.notEqual(artwork(element), first);
  element.remove();
  const rebound = once(element, "ready");
  document.body.append(element);
  element.seek(0);
  await rebound;
  assert.equal(artwork(element), first);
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
  const paused = artwork(element);
  visibility(element, 0);
  assert.equal(frames.size, 0);
  visibility(element, 1);
  tick(5000);
  assert.equal(artwork(element), paused);
  tick(5100);
  assert.notEqual(artwork(element), paused);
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
  const first = artwork(element);
  await once(element, "ready");
  assert.notEqual(artwork(element), first);
  visibility(element, 1);
  assert.equal(frames.size, 0);
  motion.matches = false;
  motion.dispatchEvent(new window.Event("change"));
  tick(0);
  assert.equal(artwork(element), first);
});

test("a paused seek is preserved behind the reduced-motion still frame", async (t) => {
  const element = mount(t, { autoplay: false, stillFrame: 8 });
  const first = artwork(element);
  const ready = once(element, "ready");
  element.seek(6);
  await ready;
  motion.matches = true;
  motion.dispatchEvent(new window.Event("change"));
  const still = artwork(element);
  assert.notEqual(still, first);
  element.seek(0);
  assert.equal(artwork(element), still);
  motion.matches = false;
  motion.dispatchEvent(new window.Event("change"));
  assert.equal(artwork(element), first);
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
  const first = artwork(element);
  const error = once(element, "error");
  visibility(element, 1);
  const [event] = await error;
  assert.equal(event.error.message, "Offline");
  assert.equal(artwork(element), first);
  assert.equal(frames.size, 0);
});
test("one browser callback drives siblings and a listener can cancel a pending sibling", async (t) => {
  const a = mount(t, { autoplay: false });
  const b = mount(t, { autoplay: false });
  const loaded = Promise.all([once(a, "ready"), once(b, "ready")]);
  a.play();
  b.play();
  await loaded;
  assert.equal(frames.size, 1);
  tick(0);
  assert.equal(frames.size, 1);
  a.addEventListener(
    "frame",
    () => {
      b.pause();
      b.play();
      a.pause();
    },
    { once: true },
  );
  tick(250);
  assert.equal(a.currentFrame, 6);
  assert.equal(b.currentFrame, 0);
  tick(300);
  tick(425);
  assert.equal(b.currentFrame, 3);
  assert.equal(a.currentFrame, 6);
  b.pause();
  assert.equal(frames.size, 0);
});
