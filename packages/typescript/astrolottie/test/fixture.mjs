function bounce(layer, { width = 32, assets = [] } = {}) {
  return JSON.stringify({
    v: "5.12.2",
    w: width,
    h: 32,
    ip: 0,
    op: 12,
    fr: 24,
    assets,
    layers: [
      {
        ...layer,
        ind: 1,
        ip: 0,
        op: 12,
        st: 0,
        sr: 1,
        ks: {
          a: { a: 0, k: [0, 0, 0] },
          s: { a: 0, k: [100, 100, 100] },
          p: {
            a: 1,
            k: [
              {
                t: 0,
                s: [16, 8, 0],
                e: [16, 24, 0],
                o: { x: 0.4, y: 0 },
                i: { x: 0.6, y: 1 },
              },
              { t: 11, s: [16, 24, 0] },
            ],
          },
          r: { a: 0, k: 0 },
          o: { a: 0, k: 100 },
        },
      },
    ],
  });
}

export function bouncingDot(width) {
  return bounce(
    {
      ty: 4,
      shapes: [
        { ty: "el", p: { a: 0, k: [0, 0] }, s: { a: 0, k: [12, 12] } },
        { ty: "fl", c: { a: 0, k: [0, 0, 1, 1] }, o: { a: 0, k: 100 } },
      ],
    },
    { width },
  );
}

// A 1×1 lossless WebP with an XMP chunk padded to exercise the 4 KiB boundary.
// RIFF chunks are word-aligned, so the first valid size above 4096 is 4098.
export function pixelWebP(bytes) {
  const pixel = Buffer.from(
    "UklGRvgPAABXRUJQVlA4WAoAAAAUAAAAAAAAAAAAVlA4TA0AAAAvAAAAEAcQERGIiP4HAFhNUCA=",
    "base64",
  );
  pixel.writeUInt32LE(bytes - 8, 4);
  const metadata = Buffer.alloc(bytes - pixel.length, " ");
  metadata.writeUInt32LE(metadata.length - 4);
  metadata.write('<x:xmpmeta xmlns:x="adobe:ns:meta/"/>', 4);
  return Buffer.concat([pixel, metadata]);
}

export function bouncingImage(webp) {
  const pixel = {
    id: "pixel",
    w: 1,
    h: 1,
    e: 1,
    p: `data:image/webp;base64,${webp.toString("base64")}`,
  };
  return bounce({ ty: 2, refId: pixel.id }, { assets: [pixel] });
}
