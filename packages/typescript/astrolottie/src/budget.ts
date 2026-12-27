// Estimate raster pixels after xMidYMid meet and device scaling. The caps
// cover sheets and canvas buffers. Browser tile padding and other layers cost extra.
const megapixel = 1024 * 1024;
const maxSheet = 4 * megapixel;
const maxTotal = 6 * megapixel;
let reserved = 0;

export interface SheetSize {
  ratio: number;
  width: number;
  height: number;
  area: number;
}

export interface ContourSize {
  ratio: number;
  cells: readonly (readonly [number, number])[];
}

export function pixels(ratio: number, viewport: DOMRectReadOnly) {
  const width = Math.min(viewport.width, viewport.height * ratio) * window.devicePixelRatio;
  return { width, height: width / ratio };
}

export function sheetPixels(sheet: SheetSize | ContourSize, viewport: DOMRectReadOnly) {
  const { width, height } = pixels(sheet.ratio, viewport);
  if ("cells" in sheet) {
    let area = 0;
    for (const [x, y] of sheet.cells) {
      const w = Math.ceil(width * x);
      const h = Math.ceil(height * y);
      if (w > 4096 || h > 4096) return Infinity;
      area += w * h;
    }
    return area <= maxSheet ? area : Infinity;
  }
  if (width * sheet.width > 4096 || height * sheet.height > 4096) return Infinity;
  const area = Math.ceil(width * height * sheet.area);
  return area <= maxSheet ? area : Infinity;
}

export function availablePixels() {
  return maxTotal - reserved;
}

// Reserve before importing so concurrent players cannot all spend the same
// budget. Observe the actual player once mounted, even when visibility
// follows a larger ancestor. No synchronous layout reads during playback.
export function reserve(sheet: SheetSize | ContourSize, area?: DOMRectReadOnly) {
  if (!area?.width || !area.height) return;
  let cost = sheetPixels(sheet, area);
  if (cost > availablePixels()) return;
  reserved += cost;
  let observer: ResizeObserver | undefined;
  return {
    watch(player: Element, onOverflow: () => void, resize?: (area: DOMRectReadOnly) => void) {
      if (!window.ResizeObserver) return;
      observer = new window.ResizeObserver(([entry]) => {
        if (!observer || !entry) return;
        const next = sheetPixels(sheet, entry.contentRect);
        if (next > availablePixels() + cost) {
          observer.disconnect();
          observer = undefined;
          onOverflow();
          return;
        }
        reserved += next - cost;
        cost = next;
        resize?.(entry.contentRect);
      });
      observer.observe(player);
    },
    release() {
      observer?.disconnect();
      observer = undefined;
      reserved -= cost;
      cost = 0;
    },
  };
}
