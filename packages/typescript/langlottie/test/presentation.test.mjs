import assert from "node:assert/strict";
import { test } from "node:test";
import { compile } from "langlottie";
import { Scene } from "../dist/drawing.js";
import { insideClip, rebase, relativeMotion, stretch } from "../dist/presentation/transform.js";
import { multiply } from "../dist/sample.js";

const ellipse = { ty: "el", p: { k: [30, 40] }, s: { k: [20, 20] } };
const fill = { ty: "fl", c: { k: [0, 0.5, 1, 1] } };
const solid = { ty: 4, ip: 0, op: 8, ks: {}, shapes: [ellipse, fill] };
const motion = {
  a: 1,
  k: [
    { t: 0, s: [0, 0] },
    { t: 7, s: [12, 20] },
  ],
};
const move = (frame) => `matrix(1,0,0,1,${frame},0)`;

function authored(...layers) {
  const source = JSON.stringify({ w: 100, h: 80, fr: 30, ip: 0, op: 8, layers });
  const normal = compile(source);
  const compiled = compile(source, { layers: true });
  assert.equal(normal.layers, undefined);
  assert.equal(compiled.svg, normal.svg);
  assert.deepEqual(compiled.timeline, normal.timeline);
  return compiled;
}

function scene(draw, frames = 8) {
  const scene = new Scene(100, 80);
  const root = scene.root.add("g");
  scene.clip(root, 100, 80);
  draw(root, scene);
  return scene.compile(frames, 60, true).layers;
}

test("a leaf uses its largest drawing as the reference and keeps nonuniform timing", () => {
  const result = scene((root) =>
    root
      .add("g", {
        transform: (t) => (t < 4 ? "matrix(1,0,0,1,25,20)" : "matrix(2,0,0,2,50,40)"),
        opacity: (t) => (t < 3 ? 0.5 : 1),
        style: (t) => (t < 2 ? "display: none;" : "display: block;"),
      })
      .add("path"),
  );
  assert.deepEqual(result.tracks, []);
  assert.equal(result.layers.length, 1);
  const [layer] = result.layers;
  assert.equal(layer.anchor, "matrix(2,0,0,2,50,40)");
  assert.deepEqual(layer.animation.offset, [0, 2 / 8, 3 / 8, 4 / 8, 1]);
  assert.deepEqual(layer.animation.transform, [
    "matrix(0.5,0,0,0.5,0,0)",
    "matrix(0.5,0,0,0.5,0,0)",
    "matrix(0.5,0,0,0.5,0,0)",
    "none",
    "none",
  ]);
  assert.deepEqual(layer.animation.opacity, ["0", "0.5", "1", "1", "1"]);
});

test("siblings keep separate drawing order and group opacity", () => {
  const plan = scene((root) => {
    const group = root.add("g", { opacity: 0.6, transform: move });
    group.add("g", { transform: move, opacity: (t) => t / 8 }).add("path");
    group.add("g", { transform: (t) => move(-t) }).add("path");
  });
  const [parent, left, right] = plan.layers;
  assert.equal(parent.opacity, "0.6");
  assert.equal(parent.animation.offset, undefined);
  assert.deepEqual(left.source, [0, 0]);
  assert.deepEqual(right.source, [0, 1]);
  assert.equal(left.parent, 0);
  assert.equal(right.parent, 0);
  assert.equal(left.animation.opacity.at(-1), "0.875");
});

test("large nested artwork and its clip share their largest on-screen scale", () => {
  const plan = scene((root, drawing) => {
    const group = root.add("g", {
      transform: (t) =>
        t < 4 ? "matrix(0.0625,0,0,0.0625,3,4)" : "matrix(0.03125,0,0,0.03125,3,4)",
    });
    drawing.clip(group, 1024, 512);
    group
      .add("g", {
        transform: (t) => (t < 4 ? "matrix(1,0,0,1,512,256)" : "matrix(1,0,0,1,640,320)"),
      })
      .add("path");
    group.add("g", { transform: "matrix(1,0,0,1,256,128)" }).add("path");
  });
  const [group, moving, fixed] = plan.layers;
  assert.equal(group.clip, "inset(0 36% 60% 0)");
  assert.equal(group.animation.transform[0], "translate(3%,5%)");
  assert.equal(group.animation.transform[1], "translate(3%,5%) matrix(0.5,0,0,0.5,0,0)");
  assert.equal(moving.anchor, "matrix(0.0625,0,0,0.0625,32,16)");
  assert.equal(moving.animation.transform[1], "translate(8%,5%)");
  assert.equal(fixed.anchor, "matrix(0.0625,0,0,0.0625,16,8)");
});

test("rescaling a nested drawing preserves rotations, reflections and translations", () => {
  const outer = [0, 0.125, -0.125, 0, 37, 9];
  const inner = [-0.5, 0.25, 0, 0.5, -50, 3];
  const art = [1, 0, 0, 1, 240, 12];
  const expected = multiply(outer, multiply(inner, art));
  const child = multiply(rebase(inner, 0.125, 0.0625), rebase(art, 0.0625));
  assert.deepEqual(multiply(rebase(outer, 1, 0.125), child), expected);
});

test("a single child absorbs a visibility gate without losing its alpha", () => {
  const plan = scene((root) =>
    root
      .add("g", { style: (t) => (t < 4 ? "display: none;" : "display: block;") })
      .add("g", { opacity: (t) => t / 8 })
      .add("path"),
  );
  const [outer, inner] = plan.layers;
  assert.equal(outer.animation, undefined);
  assert.deepEqual(inner.animation.opacity, ["0", "0.5", "0.625", "0.75", "0.875", "0.875"]);
  assert.equal(inner.animation.offset[1], 0.5);
});

test("filled ellipses and sharp rectangles animate size without resizing their contour", () => {
  for (const ty of ["el", "rc"]) {
    const shape = { ...ellipse, ty, s: motion };
    const moving = authored({ ...solid, shapes: [shape, fill] });
    assert.deepEqual(
      moving.timeline.tracks.map((t) => t.attribute),
      ["transform"],
    );
    assert.deepEqual(moving.layers.tracks, []);
    assert.match(moving.svg, /transform="matrix\(0,0,0,0,30,40\)"/);
    const stroke = { ty: "st", c: fill.c, w: { k: 2 } };
    const outlined = authored({ ...solid, shapes: [shape, stroke] });
    assert.equal(outlined.timeline.tracks[0].attribute, "d");
  }
  const rounded = authored({
    ...solid,
    shapes: [{ ...ellipse, ty: "rc", s: motion, r: { k: 3 } }, fill],
  });
  assert.equal(rounded.timeline.tracks[0].attribute, "d");
});

test("two independent matrix clocks preserve their world-space positions", () => {
  const content = {
    starts: [0, 2],
    values: [
      [1, 0, 0, 1, 0, 0],
      [2, 0, 0, 2, 5, 6],
    ],
  };
  const mask = {
    starts: [0, 1, 3],
    values: [
      [0, 1, -1, 0, 1, 1],
      [1, 0, 0, 1, 4, 1],
      [-0.5, 0, 0, 2, 0, 1],
    ],
  };
  const relative = insideClip(content, mask);
  assert.deepEqual(relative.starts, [0, 1, 2, 3]);
  for (const [i, value] of relative.values.entries()) {
    assert.deepEqual(
      multiply(mask.values[[0, 1, 1, 2][i]], value).map((n) => n || 0),
      content.values[i < 2 ? 0 : 1],
    );
  }
  assert.equal(insideClip(content, { starts: [0], values: [[0, 0, 0, 1, 0, 0]] }), undefined);
  for (const matrix of ["matrix(0,0,0,0,0,0)", "matrix(1,0,1,1e-10,0,0)"]) {
    assert.equal(relativeMotion({ starts: [0], values: [matrix] }, 1), undefined);
  }
});

test("a moving inverted matte has the original cubics and a closed contour for older WebViews", () => {
  const stencil = { ...solid, ind: 1, td: 1, ks: { p: motion } };
  const content = { ...solid, ind: 2, tt: 2, ks: { p: motion } };
  for (const tt of [1, 2]) {
    const plan = authored(stencil, { ...content, tt }).layers;
    const [clip, child] = plan.layers;
    assert.deepEqual(plan.tracks, []);
    assert.match(clip.clip, /^shape\(evenodd .*curve to/);
    assert.equal(clip.clip.includes("move to"), tt === 2);
    assert.match(clip.polygon, /^polygon\(evenodd,/);
    assert.equal(clip.polygon.split(",").length, tt === 1 ? 129 : 135);
    assert.equal(child.parent, 0);
  }
});

test("a single solid stroke can animate its length without distorting its round caps", () => {
  function variant(attrs = {}) {
    return scene((root) =>
      root.add("g", { transform: move }).add("path", {
        stroke: "rgb(20,40,60)",
        "stroke-width": 6,
        "stroke-opacity": 1,
        "stroke-linecap": "round",
        "fill-opacity": 0,
        d: (t) => (t ? `M0 0 C0 0 ${t} 0 ${t} 0` : "M0 0"),
        ...attrs,
      }),
    );
  }
  const round = variant();
  assert.deepEqual(round.tracks, []);
  assert.deepEqual(
    round.layers.slice(1).map((l) => l.primitive.round),
    [false, true, true],
  );
  for (const l of round.layers.slice(1)) assert.equal(l.animation.transform[0], "scale(0)");
  assert.equal(variant({ "stroke-linecap": "square" }).layers.length, 2);
  assert.equal(variant({ "stroke-linecap": "butt" }).layers.length, 2);
  assert.equal(variant({ "stroke-opacity": 0.5 }), undefined);
  assert.equal(variant({ "stroke-dasharray": "1 4" }), undefined);
  assert.equal(variant({ d: (t) => `M0 0 C1 3 4 1 ${t} 0` }), undefined);
});

test("short contour animations share a bounded sheet, never flattening other visible artwork", () => {
  const change = (t) => `M0,1 C0,1 2,2 ${t},1`;
  const draw = (root) => root.add("g").add("path", { d: change });
  const plan = scene(draw);
  assert.equal(plan.layers[0].sheet.tiles.length, 8);
  assert.deepEqual(plan.tracks, []);
  assert.equal(scene(draw, 41), undefined);
  assert.equal(
    scene((root) => {
      draw(root);
      root.add("path", { d: "M2,3" });
    }),
    undefined,
  );
  assert.equal(
    scene((root) => root.add("g", { opacity: 0.5 }).add("path", { d: change })),
    undefined,
  );
});

test("a small buffer can stroke a whole pose only when the paths share a solid paint", () => {
  const sheet = (paint = {}) =>
    scene((root) => {
      const style = { stroke: "rgb(1,2,3)", "stroke-width": 2, opacity: null };
      root.add("path", { ...style, d: (t) => `M1,1 C1,1 2,2 ${t},1` });
      root.add("path", {
        ...style,
        ...paint,
        d: (t) => (t < 3 ? "M0 0" : `M2,1 C2,1 2,2 ${t},2`),
      });
    }).layers[0].sheet;
  const shared = sheet();
  assert.equal(shared.contour.node, 0);
  assert.deepEqual(
    shared.tiles[2].paths.map((p) => p.node),
    [0],
  );
  assert.deepEqual(
    shared.tiles[3].paths.map((p) => p.node),
    [0, 1],
  );
  assert.equal(sheet({ stroke: "rgb(9,9,9)" }).contour, undefined);
  assert.equal(sheet({ stroke: "url(#paint)" }).contour, undefined);
  assert.equal(sheet({ "stroke-width": 3 }).contour, undefined);
  assert.equal(sheet({ opacity: 0.5 }).contour, undefined);
});

test("portrait sheets omit unused columns without adding rows", () => {
  const drawing = new Scene(32, 96);
  const root = drawing.root.add("g");
  drawing.clip(root, 32, 96);
  root.add("path", { d: (t) => `M1,1 C1,1 2,2 ${t},1` });
  const { sheet } = drawing.compile(6, 60, true).layers.layers[0];
  assert.deepEqual([sheet.width, sheet.height], [3, 2]);
  assert.deepEqual(
    sheet.tiles.map(({ x, y }) => [x, y]),
    [
      [0, 0],
      [32, 0],
      [64, 0],
      [0, 96],
      [32, 96],
      [64, 96],
    ],
  );
});

test("a moving repeated trim reuses its distinct poses in local coordinates", () => {
  const plan = scene((root) =>
    root.add("g", { transform: move }).add("path", {
      fill: "rgb(1,2,3)",
      d: (t) => `M-4,1 C-2,0 2,2 ${t % 3},1`,
    }),
  );
  const [moving, clip, art] = plan.layers;
  assert.ok(moving.animation.transform.length);
  assert.equal(clip.parent, 0);
  assert.match(clip.clip, /^inset\(/);
  assert.equal(art.sheet.local, true);
  assert.equal(art.sheet.tiles.length, 3);
  assert.equal(art.sheet.contour.starts, undefined);
  assert.deepEqual(art.sheet.contour.order, [0, 1, 2, 0, 1, 2, 0, 1]);
  assert.equal(art.animation.transform[0], art.animation.transform[3]);
  assert.deepEqual(plan.tracks, []);
});

test("single-contour playback preserves holds and excludes combined paints", () => {
  function fill(extra = {}) {
    return scene((root) =>
      root.add("g", { transform: move }).add("path", {
        fill: "rgb(2,3,4)",
        d: (t) => (t < 2 || t > 4 ? "M0 0" : "M0,1 C3,0 2,2 1,1"),
        ...extra,
      }),
    ).layers[2].sheet;
  }
  assert.deepEqual(fill().contour.starts, [0, 2, 5]);
  assert.deepEqual(fill().contour.order, [0, 1, 0]);
  assert.equal(fill({ stroke: "rgb(1,2,3)" }).contour, undefined);
  assert.equal(fill({ opacity: 0.5 }).contour, undefined);
});

test("a common paint ramp blends, but independent colors and paint in shared definitions do not", () => {
  const red = (t) => `rgb(${t * 10},0,0)`;
  const green = (t) => `rgb(0,${t * 20},0)`;
  const colors = (second) =>
    scene((root) => {
      const group = root.add("g");
      group.add("path", { fill: red });
      group.add("path", { stroke: second });
    });
  assert.deepEqual(
    colors(green).blend.colors.map((c) => c.value),
    ["rgb(70,0,0)", "rgb(0,140,0)"],
  );
  assert.equal(
    colors((t) => green(t < 3 ? 0 : t)),
    undefined,
  );
  assert.equal(
    colors((t) => green(t === 4 ? 9 : t)),
    undefined,
  );
  assert.equal(
    scene((root, scene) => {
      scene.definition("path", { id: "bar", fill: red });
      root.add("g").add("use", { href: "#bar" });
    }),
    undefined,
  );
});

test("a small residual timeline keeps original SVG indices and frequent updates keep one SVG", () => {
  const example = (change) =>
    scene((root) => root.add("g", { transform: move }).add("path", { d: change }));
  const partial = example((t) => (t < 6 ? "M1,1" : "M1,2"));
  assert.equal(partial.tracks.length, 1);
  assert.equal(partial.tracks[0].node, 1);
  assert.equal(
    example((t) => `M1,${t}`),
    undefined,
  );
  assert.equal(
    scene((root) => {
      for (let i = 0; i < 49; i++) root.add("g", { transform: move }).add("path");
    }),
    undefined,
  );
});
test("near-equal reference scales prefer the longest held pose", () => {
  const motion = relativeMotion(
    {
      node: 0,
      attribute: "transform",
      starts: [0, 1, 3],
      values: ["matrix(1,0,0,1,0,0)", "matrix(0.8,0,0,0.8,8,4)", "matrix(0.998,0,0,0.998,25,20)"],
    },
    30,
  );
  assert.deepEqual(motion.base, [0.998, 0, 0, 0.998, 25, 20]);
  assert.deepEqual(motion.motion.values[2], [1, 0, 0, 1, 0, 0]);
});

test("dash phases wrap over whole patterns, including negative offsets and odd-length lists", () => {
  function dashed(pattern, offset = (t) => -t, extra = {}) {
    return scene(
      (root) =>
        root.add("g").add("path", {
          d: "M0,0 C1,0 2,3 4,5",
          stroke: "rgb(10,20,30)",
          "stroke-width": 1,
          "stroke-dasharray": pattern,
          "stroke-dashoffset": offset,
          ...extra,
        }),
      16,
    );
  }
  for (const pattern of ["1 3", "2"]) {
    const result = dashed(pattern);
    assert.equal(result.layers[2].sheet.tiles.length, 4);
    assert.deepEqual(result.layers[2].sheet.contour.order.slice(0, 5), [0, 1, 2, 3, 0]);
    assert.deepEqual(result.layers[2].sheet.tiles[1].paths, [{ node: 0, offset: "-1" }]);
    assert.equal(result.layers[2].animation.transform[1], result.layers[2].animation.transform[5]);
    assert.equal(result.tracks.length, 0);
  }
  assert.equal(dashed("0 0"), undefined);
  assert.equal(dashed("2 15"), undefined);
  assert.equal(
    dashed("2 2", (t) => t * 1.02),
    undefined,
  );
  assert.equal(dashed("2 2", undefined, { stroke: "url(#other)" }), undefined);
});

test("a changing compound path has one local pose per key and a bounded sheet", () => {
  const draw = (root) =>
    root.add("g", { transform: move }).add("path", {
      fill: "rgb(0,200,150)",
      d: (t) => `M0,0 C0,1 1,0 1,1 M-4,-15 C1,3 2,0 ${t / 12},1`,
    });
  const plan = scene(draw, 120);
  assert.equal(plan.layers[2].sheet.tiles.length, 120);
  assert.equal(plan.tracks.length, 0);
  assert.equal(scene(draw, 400), undefined);
});

test("a nested path sheet accounts for the largest stretch, including skew and reflection", () => {
  assert.equal(stretch("matrix(-1,0,0,4,3,9)"), 4);
  assert.equal(stretch("matrix(1,0,2,1,0,0)"), 1 + Math.SQRT2);
  const draw = (root) => {
    const group = root.add("g", {
      transform: (t) => (t < 2 ? "matrix(.1,0,0,.1,0,0)" : "matrix(0,.2,-.2,0,20,0)"),
    });
    group.add("g", { transform: "matrix(1,0,0,1,35,22)" }).add("path", {
      d: (t) => `M0,0 C0,100 200,10 100,${t}`,
      fill: "rgb(255,0,0)",
    });
  };
  const { tracks, layers } = scene(draw);
  assert.deepEqual(tracks, []);
  assert.equal(layers[1].transform, "translate(35%,27.5%)");
  const { sheet, animation } = layers[3];
  assert.equal(sheet.scale, 0.2);
  assert.equal(sheet.tiles.length, 8);
  assert.ok(sheet.width * sheet.height < 2);
  assert.match(animation.transform[0], /matrix\(5,0,0,5,0,0\)/);
});

test("painted path groups preserve stroke order and the union of authored key times", () => {
  const { layers, tracks } = scene((root) => {
    const group = root.add("g", { transform: move });
    group.add("path", {
      d: (t) => (t < 2 ? "M0 0" : "M0,0 C1,0 5,0 5,5"),
      stroke: "rgb(255,255,255)",
      "stroke-width": (t) => (t < 3 ? 2 : 8),
    });
    group.add("path", {
      d: "M0,0 C2,0 3,4 2,2",
      fill: (t) => (t < 5 ? "rgb(255,0,0)" : "rgb(255,128,0)"),
    });
  });
  assert.deepEqual(tracks, []);
  const { sheet, animation } = layers[2];
  assert.deepEqual(animation.offset, [0, 2 / 8, 3 / 8, 5 / 8, 1]);
  const poses = sheet.tiles.map((tile) => tile.paths);
  assert.deepEqual(
    poses[0].map((p) => p.node),
    [2],
  );
  assert.deepEqual(
    poses[1].map((p) => p.node),
    [1, 2],
  );
  assert.equal(poses[1][0].attributes["stroke-width"], "2");
  assert.equal(poses[2][0].attributes["stroke-width"], "8");
  assert.equal(poses[2][1].attributes.fill, "rgb(255,0,0)");
  assert.equal(poses[3][1].attributes.fill, "rgb(255,128,0)");
});

test("painted paths with external references, unmatched siblings or too many poses stay in SVG", () => {
  const draw =
    (options = {}) =>
    (root) => {
      const group = root.add("g", { transform: move });
      group.add("path", {
        d: (t) => `M1,1 C2,2 3,3 4,${t}`,
        fill: (t) => (options.gradient && t === 2 ? "url(#paint)" : `rgb(0,0,${t})`),
      });
      if (options.extra) group.add("rect", { width: 5, height: 2 });
      if (options.shared) {
        for (let i = 0; i < 2; i++) {
          group.add("path", {
            d: `M0,0${" C2,4 3,5 8,12".repeat(12)}`,
            fill: (t) => `rgb(255,0,${t})`,
          });
        }
      }
    };
  assert.equal(scene(draw({ gradient: true })), undefined);
  assert.equal(scene(draw({ extra: true })), undefined);
  assert.equal(scene(draw({ shared: true })), undefined);
  assert.equal(scene(draw(), 49), undefined);
});

test("an all-dash sheet needs no shared drawing definitions after the poster is detached", () => {
  const scene = new Scene(100, 80);
  const root = scene.root.add("g");
  scene.clip(root, 100, 80);
  for (let i = 0; i < 2; i++) {
    root.add("g").add("path", {
      d: `M0,0${" C2,4 3,5 8,12".repeat(12)}`,
      stroke: "rgb(0,0,0)",
      "stroke-dasharray": "2 2",
      "stroke-dashoffset": (t) => t,
    });
  }
  const { svg, layers } = scene.compile(16, 60, true);
  assert.doesNotMatch(svg, /<use /);
  assert.equal(layers.layers.filter((l) => l.sheet).length, 2);
});
