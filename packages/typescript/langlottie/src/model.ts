/**
 * The portion of the validated Rust model that the SVG generator reads.
 * Keep the authored field names so normalization needs no second object graph.
 */
export interface Handle {
  x: number | number[];
  y: number | number[];
}

export interface Keyframe<T> {
  t: number;
  s?: T;
  e?: T;
  h?: number;
  o?: Handle;
  i?: Handle;
  llMotion?: number[][];
}

export interface Property<T> {
  a?: 0 | 1;
  k: T | Keyframe<T>[];
}

export type Scalar = Property<number | number[]>;
export type Vector = Property<number[]>;
export type SplitPosition = { s: true | 1; x: Scalar; y: Scalar };
export type Position = Vector | SplitPosition;

export interface Transform {
  a?: Vector;
  p?: Position;
  s?: Vector;
  r?: Scalar;
  o?: Scalar;
}

export type Point = readonly [number, number];

export interface PathData {
  v: Point[];
  i: Point[];
  o: Point[];
  c?: boolean;
}

export type PathProperty = Property<PathData | [PathData]>;
export type Primitive = { ty: "rc" | "el"; p?: Position; s?: Vector; d?: number; r?: Scalar };
export type Geometry = Primitive | { ty: "sh"; ks: PathProperty };

export interface Stroke {
  ty: "st";
  c?: Vector;
  o?: Scalar;
  w?: Scalar;
  lc?: number;
  lj?: number;
  ml?: number;
  d?: { n: "d" | "g" | "o"; v: Scalar }[];
}

export interface Gradient {
  ty: "gf";
  g: { p: number; k: Vector };
  t: 1 | 2;
  s: Vector;
  e: Vector;
  o?: Scalar;
  r?: number;
}

export type Paint = Stroke | Gradient | { ty: "fl"; c?: Vector; o?: Scalar; r?: number };
export type Trim = { ty: "tm"; m?: number; s?: Scalar; e?: Scalar; o?: Scalar };
export type Repeater = { ty: "rp"; c?: Scalar; tr?: { p?: Position; so?: Scalar; eo?: Scalar } };

export type Shape =
  | Geometry
  | Paint
  | Trim
  | Repeater
  | ({ ty: "tr" } & Transform)
  | { ty: "gr"; it: Shape[] };

export interface Font {
  fName: string;
  fFamily: string;
  fStyle?: string;
}

interface TextStyle {
  t: string;
  f: string;
  s: number;
  lh?: number;
  tr?: number;
  j?: 0 | 1 | 2;
  fc: [number, number, number, number?];
  sz?: [number, number];
}

export interface Bounds {
  w: number;
  h: number;
}

export type Mask = { pt: PathProperty };
export type Precomposition = { ty: 0; refId: string; tm?: Scalar } & Partial<Bounds>;
export type TextLayer = { ty: 5; t: { d: { k: [{ s: TextStyle }] } } };

interface LayerProperties {
  ind?: number;
  parent?: number;
  ip: number;
  op: number;
  st: number;
  sr: number;
  ks?: Transform;
  masksProperties?: Mask[];
  tt?: 0 | 1 | 2;
}

export type Layer = LayerProperties &
  (Precomposition | { ty: 2; refId: string } | { ty: 3 } | { ty: 4; shapes?: Shape[] } | TextLayer);

export type ImageAsset = Bounds & { id: string; p: string };
export type Asset = ImageAsset | (Partial<Bounds> & { id: string; layers: Layer[] });

export interface Composition extends Bounds {
  fr: number;
  ip: number;
  op: number;
  layers: Layer[];
  assets: Asset[];
  fonts?: { list: Font[] };
}
