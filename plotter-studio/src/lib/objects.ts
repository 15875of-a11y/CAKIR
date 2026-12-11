import type { Path, M, Bounds } from './geom';
import { mul, translate, rotateM, scaleM, transformPaths, apply, uid } from './geom';
import { layoutStrokeText } from './hershey';
import { shapePaths, shapeClosed, parsePathData, type ShapeKind } from './outline';
import { hatchPolygons, closedRings } from './hatch';
import { imageToPaths, readyImage, type ImageParams } from './raster';
import * as opentype from 'opentype.js';

export interface Base {
  id: string; name: string; x: number; y: number; scale: number; rotation: number;
  flipX?: boolean; flipY?: boolean; visible: boolean; locked: boolean; penId: string;
}
export interface TextObj extends Base {
  kind: 'text'; text: string; fontType: 'stroke' | 'ttf'; fontId: string; size: number; letterSpacing: number;
  lineHeight: number; align: 'left' | 'center' | 'right'; italic: number; weight: number; // passes for stroke fonts
  fill: boolean; fillDensity: number; fillAngle: number; outline: boolean;
  jitter?: number; wrap?: number; seed?: number;
}
export interface ImageObj extends Base { kind: 'image'; assetId: string; w: number; h: number; params: ImageParams }
export interface SvgObj extends Base { kind: 'svg'; assetId: string; w: number; h: number; fill: boolean; fillDensity: number; fillAngle: number; outline: boolean }
export interface ShapeObj extends Base { kind: 'shape'; shape: ShapeKind; w: number; h: number; sides: number; turns: number; radius: number; fill: boolean; fillDensity: number; fillAngle: number; outline: boolean }
export interface GcodeObj extends Base { kind: 'gcode'; assetId: string; w: number; h: number; origX: number; origY: number; showTravel?: boolean }
export type Obj = TextObj | ImageObj | SvgObj | ShapeObj | GcodeObj;

export interface Geo { paths: Path[]; w: number; h: number }

// ---------- assets (kept in memory + DB) ----------
export interface SvgAsset { paths: Path[]; closed: Path[]; w: number; h: number }
export interface GcodeAsset { paths: Path[]; w: number; h: number; text: string; mode: string }
export const assets = new Map<string, unknown>(); // id -> dataURL (image) | SvgAsset | GcodeAsset
export const ttfFonts = new Map<string, opentype.Font>();

const geoCache = new Map<string, { key: string; geo: Geo }>();

function contentKey(o: Obj, pen: number): string {
  const { x, y, rotation, flipX, flipY, visible, locked, name, ...rest } = o as Obj & Record<string, unknown>;
  void x; void y; void rotation; void flipX; void flipY; void visible; void locked; void name;
  if (o.kind !== 'image') { const r = { ...rest } as Record<string, unknown>; delete r.scale; return JSON.stringify(r) + '|' + pen; }
  return JSON.stringify(rest) + '|' + pen + '|' + (readyImage(assets.get(o.assetId) as string) ? 1 : 0);
}

const offsets = (n: number, r: number): [number, number][] => {
  if (n <= 1) return [[0, 0]];
  const out: [number, number][] = [[0, 0]];
  for (let k = 0; k < n - 1; k++) { const a = (k / (n - 1)) * Math.PI * 2; out.push([r * Math.cos(a), r * Math.sin(a)]); }
  return out;
};

function fillOutline(polys: Path[], o: { fill: boolean; fillDensity: number; fillAngle: number; outline: boolean }, pen: number, scale: number): Path[] {
  const out: Path[] = [];
  if (o.outline) out.push(...polys);
  if (o.fill) {
    const sp = pen / Math.max(0.05, o.fillDensity / 100) / scale;
    out.push(...hatchPolygons(closedRings(polys), sp, o.fillAngle, (pen * 0.35) / scale));
  }
  return out;
}

export function ttfTextPaths(font: opentype.Font, o: TextObj): { polys: Path[]; w: number; h: number } {
  const capUnits = (font.tables.os2 as { sCapHeight?: number } | undefined)?.sCapHeight || font.unitsPerEm * 0.7;
  const fontSize = (o.size / capUnits) * font.unitsPerEm;
  const lines = o.text.split('\n');
  const lh = o.size * o.lineHeight;
  const polys: Path[] = [];
  const widths = lines.map((l) => font.getAdvanceWidth(l, fontSize, { letterSpacing: o.letterSpacing / fontSize }) );
  const w = Math.max(1, ...widths);
  lines.forEach((line, i) => {
    const dx = o.align === 'center' ? (w - widths[i]) / 2 : o.align === 'right' ? w - widths[i] : 0;
    const p = font.getPath(line, dx, i * lh + o.size * 1.25, fontSize, { letterSpacing: o.letterSpacing / fontSize } as opentype.RenderOptions);
    polys.push(...parsePathData(p.toPathData(3), 0.05));
  });
  const slant = Math.tan((o.italic * Math.PI) / 180);
  const res = slant ? polys.map((p) => p.map(([x, y]) => [x + (o.size * 1.25 - y) * slant, y] as [number, number])) : polys;
  return { polys: res, w, h: Math.max(o.size * 1.6, (lines.length - 1) * lh + o.size * 1.6) };
}

export function localGeo(o: Obj, pen: number): Geo {
  const key = contentKey(o, pen) + (o.kind === 'image' || ((o.kind === 'shape' || o.kind === 'svg' || o.kind === 'text') && 'fill' in o && o.fill) ? '|s' + o.scale.toFixed(3) : '');
  const c = geoCache.get(o.id);
  if (c && c.key === key) return c.geo;
  let geo: Geo;
  switch (o.kind) {
    case 'text': {
      if (o.fontType === 'ttf' && ttfFonts.get(o.fontId)) {
        const r = ttfTextPaths(ttfFonts.get(o.fontId)!, o);
        geo = { paths: fillOutline(r.polys, o, pen, o.scale), w: r.w, h: r.h };
      } else {
        const r = layoutStrokeText({ text: o.text, fontId: o.fontType === 'stroke' ? o.fontId : 'hershey_sans_1', size: o.size, letterSpacing: o.letterSpacing, lineHeight: o.lineHeight, align: o.align, italic: o.italic, jitter: o.jitter ?? 0, wrap: o.wrap ?? 0, seed: o.seed ?? 7 });
        const offs = offsets(Math.max(1, Math.round(o.weight)), pen * 0.35);
        const paths: Path[] = [];
        for (const [dx, dy] of offs) for (const p of r.paths) paths.push(dx || dy ? p.map(([x, y]) => [x + dx, y + dy]) : p);
        geo = { paths, w: r.w, h: r.h };
      }
      break;
    }
    case 'shape': {
      const polys = shapePaths(o.shape, o.w, o.h, { sides: o.sides, turns: o.turns, radius: o.radius });
      geo = { paths: shapeClosed(o.shape) ? fillOutline(polys, o, pen, o.scale) : polys, w: o.w, h: o.h };
      break;
    }
    case 'svg': {
      const a = assets.get(o.assetId) as SvgAsset | undefined;
      if (!a) { geo = { paths: [], w: o.w, h: o.h }; break; }
      const paths: Path[] = [];
      if (o.outline) paths.push(...a.paths);
      if (o.fill && a.closed.length) paths.push(...hatchPolygons(closedRings(a.closed), pen / Math.max(0.05, o.fillDensity / 100) / o.scale, o.fillAngle, (pen * 0.35) / o.scale));
      geo = { paths, w: a.w, h: a.h };
      break;
    }
    case 'gcode': {
      const a = assets.get(o.assetId) as GcodeAsset | undefined;
      geo = { paths: a?.paths ?? [], w: o.w, h: o.h };
      break;
    }
    case 'image': {
      const src = assets.get(o.assetId) as string | undefined;
      const im = src ? readyImage(src) : undefined;
      if (!im) { geo = { paths: [], w: o.w, h: o.h }; break; }
      const W = o.w * o.scale, H = o.h * o.scale;
      const ps = imageToPaths(im, o.assetId, W, H, pen, o.params);
      geo = { paths: ps.map((p) => p.map(([x, y]) => [x / o.scale, y / o.scale])), w: o.w, h: o.h };
      break;
    }
  }
  geoCache.set(o.id, { key, geo });
  return geo;
}

export function objMatrix(o: Obj, geo: { w: number; h: number }): M {
  const cx = o.x + (geo.w * o.scale) / 2, cy = o.y + (geo.h * o.scale) / 2;
  let m = translate(cx, cy);
  m = mul(m, rotateM(o.rotation));
  m = mul(m, scaleM(o.scale * (o.flipX ? -1 : 1), o.scale * (o.flipY ? -1 : 1)));
  m = mul(m, translate(-geo.w / 2, -geo.h / 2));
  return m;
}

export function worldPaths(o: Obj, pen: number): Path[] {
  const g = localGeo(o, pen);
  return transformPaths(g.paths, objMatrix(o, g));
}

export function objCorners(o: Obj, pen: number): [number, number][] {
  const g = localGeo(o, pen);
  const m = objMatrix(o, g);
  return [apply(m, [0, 0]), apply(m, [g.w, 0]), apply(m, [g.w, g.h]), apply(m, [0, g.h])];
}

export function objBounds(o: Obj, pen: number): Bounds {
  const c = objCorners(o, pen);
  return { minX: Math.min(...c.map((p) => p[0])), minY: Math.min(...c.map((p) => p[1])), maxX: Math.max(...c.map((p) => p[0])), maxY: Math.max(...c.map((p) => p[1])) };
}

export function pathD(paths: Path[], dec = 2): string {
  let s = '';
  for (const p of paths) {
    if (p.length < 2) continue;
    s += 'M' + p[0][0].toFixed(dec) + ' ' + p[0][1].toFixed(dec);
    for (let i = 1; i < p.length; i++) s += 'L' + p[i][0].toFixed(dec) + ' ' + p[i][1].toFixed(dec);
  }
  return s;
}

export const newId = uid;

export const kindLabel: Record<Obj['kind'], string> = { text: 'Yazı', image: 'Görsel', svg: 'SVG', shape: 'Şekil', gcode: 'G-code' };
