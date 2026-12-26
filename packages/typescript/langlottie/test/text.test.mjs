import assert from "node:assert/strict";
import test from "node:test";
import { JSDOM } from "jsdom";
import { compile } from "../dist/index.js";
import { createRenderer } from "../dist/runtime.js";
import { scopeSvg } from "../dist/svg.js";

function fixture(overrides = {}) {
  const style = {
    t: "Preço <script>\rR$ 300",
    f: "Inter-SemiBold",
    s: 22,
    fc: [1, 0.5, 0, 0.75],
    lh: 26,
    tr: 10,
    j: 2,
    ...overrides,
  };
  return {
    v: "5.12.2",
    fr: 30,
    ip: 0,
    op: 10,
    w: 256,
    h: 128,
    assets: [],
    fonts: {
      list: [
        {
          fName: "Inter-SemiBold",
          fFamily: "Inter",
          fStyle: "SemiBold Italic",
          fPath: "https://example.invalid/font.woff",
        },
      ],
    },
    layers: [
      {
        ty: 5,
        ind: 1,
        ip: 0,
        op: 10,
        st: 0,
        sr: 1,
        ks: {
          a: { k: [0, 0] },
          p: { k: [80, 40] },
          r: { k: 0 },
          s: { k: [100, 100] },
          o: { k: 100 },
        },
        t: { d: { k: [{ s: style }] }, a: [] },
      },
    ],
  };
}

function render(model) {
  const { svg } = compile(JSON.stringify(model));
  assert.doesNotMatch(svg, /__ll_text_|example\.invalid/);
  const root = JSDOM.fragment(svg);
  assert.equal(root.querySelector("script"), null);
  return root;
}

test("point text keeps baseline, alignment, spacing and font without loading an external font", () => {
  const text = render(fixture()).querySelector("text");
  assert.equal(text.getAttribute("font-family"), "Inter");
  assert.equal(text.getAttribute("font-style"), "italic");
  assert.equal(text.getAttribute("font-weight"), "600");
  assert.equal(text.getAttribute("font-size"), "22");
  assert.equal(text.getAttribute("letter-spacing"), "0.01em");
  assert.equal(text.getAttribute("fill"), "rgb(255, 128, 0)");
  assert.equal(text.getAttribute("fill-opacity"), "0.75");
  assert.equal(text.getAttribute("text-anchor"), "middle");
  assert.deepEqual(
    Array.from(text.children, (span) => [span.getAttribute("y"), span.textContent]),
    [
      ["0", "Preço <script>"],
      ["26", "R$ 300"],
    ],
  );
});

test("paragraph text wraps inside the authored box and clips to whole lines", () => {
  const box = render(fixture({ sz: [140, 70], ps: [0, 0], j: 1 })).querySelector("foreignObject");
  assert.equal(box.getAttribute("x"), "0");
  assert.equal(box.getAttribute("y"), "0");
  assert.equal(box.getAttribute("width"), "140");
  assert.equal(box.getAttribute("height"), "70");
  const paragraph = box.firstElementChild;
  assert.equal(paragraph.textContent, "Preço <script>\nR$ 300");
  assert.equal(paragraph.style.textAlign, "right");
  assert.equal(paragraph.style.whiteSpace, "pre-wrap");
  assert.equal(paragraph.style.lineHeight, "26px");
  assert.equal(paragraph.style.maxHeight, "52px");
  assert.equal(paragraph.style.overflow, "hidden");
});

test("rejects a paragraph offset instead of silently moving its text", () => {
  const model = fixture({ sz: [140, 70], ps: [5, 10] });
  assert.throws(() => compile(JSON.stringify(model)), /paragraph offset/i);
});

test("paragraph markup stays literal in both inline HTML and standalone SVG", () => {
  const value = '</div></foreignObject><script>bad()</script> & "São Paulo"';
  const { svg } = compile(JSON.stringify(fixture({ sz: [240, 90], t: value })));
  const xml = new JSDOM(svg, { contentType: "image/svg+xml" });
  try {
    for (const doc of [JSDOM.fragment(svg), xml.window.document]) {
      const paragraph = doc.querySelector("foreignObject div");
      assert.equal(doc.querySelector("script"), null);
      assert.equal(paragraph.namespaceURI, "http://www.w3.org/1999/xhtml");
      assert.equal(paragraph.textContent, value);
    }
  } finally {
    xml.window.close();
  }
});

test("each use of a text precomposition gets a separate copy", () => {
  const model = fixture();
  const layer = model.layers[0];
  model.assets.push({ id: "caption", layers: [layer] });
  model.layers = [1, 2].map((ind) => ({
    ty: 0,
    ind,
    refId: "caption",
    ip: 0,
    op: 10,
    st: 0,
    sr: 1,
    ks: layer.ks,
    w: 256,
    h: 128,
    ln: "__ll_text_0",
  }));
  assert.equal(render(model).querySelectorAll("text").length, 2);
});

test("static text follows its animated layer's timing and position when seeking", () => {
  const model = fixture();
  const layer = model.layers[0];
  layer.ip = 2;
  layer.op = 7;
  layer.ks.p = {
    a: 1,
    k: [
      { t: 2, s: [80, 40], e: [120, 40], o: { x: 0, y: 0 }, i: { x: 1, y: 1 } },
      { t: 7, s: [120, 40] },
    ],
  };
  const { svg, timeline } = compile(JSON.stringify(model));
  const root = JSDOM.fragment(svg).querySelector("svg");
  const group = root.querySelector("text").parentElement;
  const seek = createRenderer(root, timeline);
  assert.equal(group.style.display, "none");
  seek(4);
  assert.equal(group.style.display, "block");
  assert.equal(group.getAttribute("transform"), "matrix(1,0,0,1,96,40)");
  seek(7);
  assert.equal(group.style.display, "none");
  seek(2);
  assert.equal(group.getAttribute("transform"), "matrix(1,0,0,1,80,40)");
});

test("scoped SVG preserves literal IDs and nonbreaking spaces in HTML and XML", () => {
  const value = "R$\u00a0300 <&> __lottie_element_2 __ll_id_2";
  const model = fixture({ t: value });
  model.fonts.list[0].fFamily = "Brand__ll_id_2";
  const { svg } = compile(JSON.stringify(model));
  const scoped = scopeSvg(svg, "instance");
  const text = JSDOM.fragment(scoped).querySelector("text");
  assert.equal(text.textContent, value);
  assert.equal(text.getAttribute("font-family"), "Brand__ll_id_2");
  const dom = new JSDOM(scoped, { contentType: "image/svg+xml" });
  try {
    assert.equal(dom.window.document.querySelector("text").textContent, value);
  } finally {
    dom.window.close();
  }
});

test("rejects animated text and text on a path", () => {
  const model = fixture();
  const text = model.layers[0].t;
  text.d.k.push({ t: 3, s: {} });
  assert.throws(() => compile(JSON.stringify(model)), /static text|animated text/i);
  text.d.k.pop();
  text.a.push({ a: {} });
  assert.throws(() => compile(JSON.stringify(model)), /text animators/i);
  text.a = [];
  text.p = { m: 1 };
  assert.throws(() => compile(JSON.stringify(model)), /text on a path/i);
});

test("rejects untrusted CSS values", () => {
  const unsafe = fixture({ sz: [100, 100] });
  unsafe.fonts.list[0].fFamily = "Inter; background: url(https://example.invalid)";
  assert.throws(() => compile(JSON.stringify(unsafe)), /font family/i);
  const tracking = fixture({ sz: [100, 100], tr: "0; background: red" });
  assert.throws(() => compile(JSON.stringify(tracking)), /tracking/i);
});

test("invalid paragraph metrics fail before producing CSS", () => {
  assert.throws(() => render(fixture({ sz: [100, 0] })), /paragraph bounds/i);
  assert.throws(() => render(fixture({ sz: [100, 100], lh: 0 })), /line height/i);
});
