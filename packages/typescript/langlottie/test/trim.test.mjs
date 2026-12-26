import assert from "node:assert/strict";
import { test } from "node:test";
import { trim } from "../dist/trim.js";

function line(x, end) {
  const vertices = [
    [x, 0],
    [end, 0],
  ];
  return { v: vertices, i: vertices, o: vertices, c: false };
}

function range(start, end, offset = 0, mode = 1) {
  return { s: { k: start }, e: { k: end }, o: { k: offset }, m: mode };
}

function close(x, expected) {
  assert.ok(Math.abs(x - expected) < 0.01, `expected ${x} to be close to ${expected}`);
}

test("full and empty ranges clamp, preserve the original path and accept reversed endpoints", () => {
  const path = line(0, 100);
  assert.equal(trim([path], range(120, -5, 20), 0)[0], path);
  assert.deepEqual(trim([path], range(40, 40), 0), []);
  assert.deepEqual(trim([path], range(80, 20), 0), trim([path], range(20, 80), 0));
});

test("partial curves keep their cubic controls throughout animated trim and reverse seeks", () => {
  const curve = {
    v: [
      [0, 0],
      [100, 0],
    ],
    i: [
      [0, 0],
      [100, 100],
    ],
    o: [
      [0, 100],
      [100, 0],
    ],
    c: false,
  };
  const modifier = range(0, 0);
  modifier.e = {
    a: 1,
    k: [
      { t: 0, s: [0] },
      { t: 10, s: [100] },
    ],
  };
  const firstHalf = {
    v: [
      [0, 0],
      [50, 75],
    ],
    i: [
      [0, 0],
      [25, 75],
    ],
    o: [
      [0, 50],
      [50, 75],
    ],
    c: false,
  };
  assert.deepEqual(trim([curve], modifier, 5), [firstHalf]);
  assert.equal(trim([curve], modifier, 10)[0], curve);
  assert.deepEqual(trim([curve], modifier, 5), [firstHalf]);
  assert.deepEqual(trim([curve], modifier, 0), []);
});

test("parallel trims apply per contour, sequential trims use cumulative distance", () => {
  const paths = [line(0, 100), line(150, 350)];
  const parallel = trim(paths, range(0, 50), 0);
  close(parallel[0].v.at(-1)[0], 50);
  close(parallel[1].v.at(-1)[0], 250);
  const sequential = trim(paths, range(0, 50, 0, 2), 0);
  assert.equal(sequential[0], paths[0]);
  close(sequential[1].v.at(-1)[0], 200);
  assert.deepEqual(trim([line(20, 20)], range(0, 50, 0, 2), 0), []);
});

test("negative offsets wrap open contours without drawing a connecting line", () => {
  const paths = [line(0, 100)];
  const result = trim(paths, range(0, 50, -90), 0);
  assert.deepEqual(result, trim(paths, range(0, 50, 630), 0));
  assert.equal(result.length, 2);
  close(result[0].v[0][0], 75);
  close(result[0].v.at(-1)[0], 100);
  close(result[1].v[0][0], 0);
  close(result[1].v.at(-1)[0], 25);
});

test("a closed path wraps through its first vertex without a second stroke cap", () => {
  const vertices = [
    [0, 0],
    [100, 0],
    [100, 100],
    [0, 100],
  ];
  const square = { v: vertices, i: vertices, o: vertices, c: true };
  const pieces = trim([square], range(0, 50, -90), 0);
  assert.equal(pieces.length, 1);
  assert.equal(pieces[0].c, false);
  assert.deepEqual(pieces[0].v, [
    [0, 100],
    [0, 0],
    [100, 0],
  ]);
});

test("a drawing entering the next segment keeps the first sampled join in place", () => {
  const vertices = [
    [0, 0],
    [100, 0],
    [100, 100],
  ];
  const corner = { v: vertices, i: vertices, o: vertices, c: false };
  const start = trim([corner], range(0, 50.1), 0);
  assert.deepEqual(start[0].v.at(-1), [100, 0]);
  const later = trim([corner], range(0, 51), 0);
  close(later[0].v.at(-1)[1], 2);
});
