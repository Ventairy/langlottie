import assert from "node:assert/strict";
import { test } from "node:test";
import { motionModule } from "../dist/motion.js";

async function emitted(tracks, frames = 30) {
  const timeline = { frames, fps: 30, tracks };
  const source = motionModule(timeline);
  const result = await import(`data:text/javascript,${encodeURIComponent(source)}`);
  assert.deepEqual(result.default, timeline);
  return result;
}

test("keys and values can be shared independently without changing the timeline", async () => {
  const track = { node: 0, attribute: "opacity", starts: [0, 8, 13], values: ["1", null, "0"] };
  const { default: timeline, holds } = await emitted([
    track,
    { ...track, node: 1, values: [null, "1", "0"] },
    { ...track, node: 2, starts: [0, 1, 14] },
  ]);
  assert.equal(timeline.tracks[0].starts, timeline.tracks[1].starts);
  assert.equal(timeline.tracks[0].values, timeline.tracks[2].values);
  assert.deepEqual(holds, [1, 8, 8, 13, 14, 30]);
});

test("a constant composition holds until its out-point", async () => {
  assert.deepEqual((await emitted([])).holds, [0, 30]);
});

test("continuously changing artwork needs no hold table", async () => {
  const { holds } = await emitted(
    [{ node: 0, attribute: "fill", starts: [0, 1, 3], values: ["red", "blue", "green"] }],
    4,
  );
  assert.equal(holds, undefined);
});
test("layer modules share repeated transforms and preserve literal text safely", async () => {
  const frames = ["translate(12.345%,67.891%)", "none", "translate(12.345%,67.891%)"];
  const timeline = {
    frames: 2,
    fps: 24,
    tracks: [],
    layers: [
      { animation: { transform: frames } },
      { animation: { transform: frames }, label: "</script>\u2028\u2029" },
    ],
  };
  const script = motionModule(timeline);
  assert.doesNotMatch(script, /<|\u2028|\u2029/);
  const { default: plan, holds } = await import(
    `data:text/javascript,${encodeURIComponent(script)}`
  );
  assert.deepEqual(plan, timeline);
  assert.equal(plan.layers[0].animation.transform, plan.layers[1].animation.transform);
  assert.equal(holds, undefined);
});
