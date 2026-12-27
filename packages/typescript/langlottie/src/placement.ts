import type { Layer } from "./model.js";
import { type Matrix, matrixString, multiply, transform, transformMoves } from "./sample.js";

export type Placement = Matrix | ((time: number) => Matrix);

export function matrix({ ks }: Layer): Placement {
  return transformMoves(ks) ? (time: number) => transform(ks, time) : transform(ks, 0);
}

// Keep a moving parent's transform on the group, with each child's own
// motion relative to it. A matte or an unrelated layer ends the run.
export function sharedMotion(layers: Layer[], back: number, indexed: Map<number, Layer>) {
  const last = layers[back];
  if (!last || last.tt) return;
  const parent = last.parent == null ? undefined : indexed.get(last.parent);
  const owner = parent && transformMoves(parent.ks) ? parent : last;
  if (owner.ind == null || !transformMoves(owner.ks)) return;
  let front = back;
  while (front > 0) {
    const next = layers[front - 1];
    if (!next || next.tt || (next !== owner && next.parent !== owner.ind)) break;
    front--;
  }
  if (front < back) return { owner, front };
}

export function hierarchy(layer: Layer, indexed: Map<number, Layer>): Placement {
  const local = matrix(layer);
  const parents: Placement[] = [];
  let ancestor = layer.parent;
  while (ancestor != null) {
    const parent = indexed.get(ancestor);
    if (!parent) throw new Error(`Missing parent layer ${ancestor}`);
    parents.push(matrix(parent));
    ancestor = parent.parent;
  }
  // A static parent still affects its moving descendants. Compute each fixed
  // matrix once, preserving the order and rounding of every multiplication.
  function sample(time: number) {
    let result = typeof local === "function" ? local(time) : local;
    for (const parent of parents) {
      result = multiply(typeof parent === "function" ? parent(time) : parent, result);
    }
    return result;
  }
  const moving = typeof local === "function" || parents.some((item) => typeof item === "function");
  return moving ? sample : sample(0);
}

export function placement(value: Placement) {
  return typeof value === "function"
    ? (time: number) => matrixString(value(time))
    : matrixString(value);
}
