import assert from "node:assert/strict";
import { test } from "node:test";
import { createRenderer } from "langlottie/runtime";

function bind(timeline) {
  const state = timeline.tracks.map(({ values }) => values[0]);
  const nodes = state.map((_, index) => ({
    setAttribute(_, value) {
      state[index] = value;
    },
    removeAttribute() {
      state[index] = null;
    },
  }));
  return { state, seek: createRenderer({ querySelectorAll: () => nodes }, timeline) };
}

for (const density of ["sparse", "dense"]) {
  test(`${density} tracks support forward, backward, repeated, skipped and looping frames`, () => {
    const frames = 60;
    const tracks = Array.from({ length: 25 }, (_, node) => {
      const starts =
        density === "sparse"
          ? [0, node + 1, 26, node + 30]
          : Array.from({ length: frames }, (_, i) => i);
      const values = starts.map((frame, i) => (i % 3 === 0 ? null : String(frame)));
      return { node, attribute: "opacity", starts, values };
    });
    const timeline = { tracks, frames, fps: 30 };
    const first = bind(timeline);
    const second = bind(timeline);
    const forward = Array.from({ length: frames }, (_, i) => i);
    function expected(position) {
      return tracks.map(
        ({ starts, values }) => values[starts.findLastIndex((start) => start <= position)],
      );
    }
    second.seek(26);
    for (const position of [...forward, 0, 25, 25.9, 26, 26, 59, ...forward.reverse(), 37, 0]) {
      first.seek(position);
      assert.deepEqual(first.state, expected(position));
      assert.deepEqual(second.state, expected(26));
    }
    second.seek(25);
    assert.deepEqual(second.state, expected(25));
  });
}

test("dropped frames can cross several keys, land inside a hold and reach the last key", () => {
  const { state, seek } = bind({
    frames: 40,
    fps: 60,
    tracks: [
      {
        node: 0,
        attribute: "opacity",
        starts: [0, 1, 2, 4, 8, 10],
        values: ["0", ".1", ".2", ".4", ".8", "1"],
      },
    ],
  });
  for (const [frame, value] of [
    [3, ".2"],
    [6, ".4"],
    [10, "1"],
    [0, "0"],
    [7, ".4"],
    [9, ".8"],
    [13, "1"],
  ]) {
    seek(frame);
    assert.equal(state[0], value);
  }
});

test("skipping a whole change and return does not invalidate the SVG", () => {
  const writes = [];
  const node = { setAttribute: (...args) => writes.push(args) };
  const tracks = Array.from({ length: 20 }, (_, index) => ({
    node: 0,
    attribute: String(index),
    starts: [0, index * 3 + 1, index * 3 + 2],
    values: ["1", "0", "1"],
  }));
  const seek = createRenderer({ querySelectorAll: () => [node] }, { tracks, frames: 60, fps: 30 });
  seek(3);
  seek(7);
  seek(0);
  assert.deepEqual(writes, [
    ["2", "0"],
    ["2", "1"],
  ]);
});

test("the change index holds more than 65,535 keys", () => {
  const starts = Array.from({ length: 257 }, (_, i) => i * 8);
  const values = starts.map(String);
  const tracks = Array.from({ length: 257 }, (_, node) => ({
    node,
    starts,
    values,
    attribute: "x",
  }));
  const { state, seek } = bind({ tracks, frames: 2050, fps: 30 });
  seek(2047);
  seek(2048);
  assert.ok(state.every((x) => x === "2048"));
  seek(2044);
  assert.ok(state.every((x) => x === "2040"));
});
