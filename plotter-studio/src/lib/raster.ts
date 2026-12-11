import type { P, Path } from './geom';
import { simplify, chaikin } from './geom';
import { joinZigzag } from './hatch';

export interface Gray { w: number; h: number; data: Float32Array } // 0 = black, 1 = white

const decoded = new Map<string, Promise<HTMLImageElement>>();
export function loadImage(src: string): Promise<HTMLImageElement> {
  let p = decoded.get(src);
  if (!p) {
    p = new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = () => rej(new Error('Görsel açılamadı')); im.src = src; });
    decoded.set(src, p);
  }
  return p;
}
const ready = new Map<string, HTMLImageElement>();
export const readyImage = (src: string) => ready.get(src);
export async function preloadImage(src: string) { const im = await loadImage(src); ready.set(src, im); return im; }

const grayCache = new Map<string, Gray>();
export function sampleGray(im: HTMLImageElement, key: string, gw: number, gh: number): Gray {
  const k = key + '|' + gw + 'x' + gh;
  const c = grayCache.get(k);
  if (c) return c;
  const cv = document.createElement('canvas');
  cv.width = gw; cv.height = gh;
  const ctx = cv.getContext('2d', { willReadFrequently: true })!;
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, gw, gh);
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(im, 0, 0, gw, gh);
  const id = ctx.getImageData(0, 0, gw, gh).data;
  const data = new Float32Array(gw * gh);
  for (let i = 0; i < gw * gh; i++) {
    const a = id[i * 4 + 3] / 255;
    const l = (0.2126 * id[i * 4] + 0.7152 * id[i * 4 + 1] + 0.0722 * id[i * 4 + 2]) / 255;
    data[i] = l * a + (1 - a);
  }
  const g = { w: gw, h: gh, data };
  if (grayCache.size > 24) grayCache.delete(grayCache.keys().next().value!);
  grayCache.set(k, g);
  return g;
}

export function adjust(g: Gray, brightness: number, contrast: number, gamma: number): Float32Array {
  const out = new Float32Array(g.data.length);
  const c = (contrast + 100) / 100;
  for (let i = 0; i < out.length; i++) {
    let v = g.data[i];
    v = (v - 0.5) * c + 0.5 + brightness / 100;
    v = Math.min(1, Math.max(0, v));
    out[i] = Math.pow(v, gamma);
  }
  return out;
}

/** Chamfer distance (in px) from each inside pixel to the nearest outside pixel. */
export function distanceInside(mask: Uint8Array, w: number, h: number): Float32Array {
  const INF = 1e9, d = new Float32Array(w * h);
  for (let i = 0; i < d.length; i++) d[i] = mask[i] ? INF : 0;
  const a = 1, b = Math.SQRT2;
  const at = (x: number, y: number) => (x < 0 || y < 0 || x >= w || y >= h ? 0 : d[y * w + x]);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const i = y * w + x; if (!d[i]) continue;
    d[i] = Math.min(d[i], at(x - 1, y) + a, at(x, y - 1) + a, at(x - 1, y - 1) + b, at(x + 1, y - 1) + b);
  }
  for (let y = h - 1; y >= 0; y--) for (let x = w - 1; x >= 0; x--) {
    const i = y * w + x; if (!d[i]) continue;
    d[i] = Math.min(d[i], at(x + 1, y) + a, at(x, y + 1) + a, at(x + 1, y + 1) + b, at(x - 1, y + 1) + b);
  }
  return d;
}

/** Marching squares iso-contours of `field > thr`, returns polylines in pixel coordinates. */
export function contours(field: Float32Array | Uint8Array, w: number, h: number, thr: number, simplifyTol = 0.6, smooth = true): Path[] {
  const v = (x: number, y: number) => (x < 0 || y < 0 || x >= w || y >= h ? 0 : field[y * w + x]);
  const segs: [number, number, number, number][] = [];
  const interp = (x0: number, y0: number, v0: number, x1: number, y1: number, v1: number): P => {
    const t = v1 === v0 ? 0.5 : (thr - v0) / (v1 - v0);
    return [x0 + (x1 - x0) * t, y0 + (y1 - y0) * t];
  };
  for (let y = -1; y < h; y++) for (let x = -1; x < w; x++) {
    const a = v(x, y), b = v(x + 1, y), c = v(x + 1, y + 1), d = v(x, y + 1);
    const idx = (a > thr ? 8 : 0) | (b > thr ? 4 : 0) | (c > thr ? 2 : 0) | (d > thr ? 1 : 0);
    if (idx === 0 || idx === 15) continue;
    const T = () => interp(x, y, a, x + 1, y, b), R = () => interp(x + 1, y, b, x + 1, y + 1, c);
    const B = () => interp(x, y + 1, d, x + 1, y + 1, c), L = () => interp(x, y, a, x, y + 1, d);
    const add = (p: P, q: P) => segs.push([p[0], p[1], q[0], q[1]]);
    switch (idx) {
      case 1: case 14: add(L(), B()); break;
      case 2: case 13: add(B(), R()); break;
      case 3: case 12: add(L(), R()); break;
      case 4: case 11: add(T(), R()); break;
      case 5: add(L(), T()); add(B(), R()); break;
      case 6: case 9: add(T(), B()); break;
      case 7: case 8: add(L(), T()); break;
      case 10: add(T(), R()); add(L(), B()); break;
    }
  }
  // link segments
  const k = (x: number, y: number) => Math.round(x * 64) + ',' + Math.round(y * 64);
  const map = new Map<string, number[]>();
  segs.forEach((s, i) => { for (const kk of [k(s[0], s[1]), k(s[2], s[3])]) { const l = map.get(kk); if (l) l.push(i); else map.set(kk, [i]); } });
  const used = new Uint8Array(segs.length);
  const out: Path[] = [];
  for (let i = 0; i < segs.length; i++) {
    if (used[i]) continue;
    used[i] = 1;
    const s = segs[i];
    const fwd: P[] = [[s[0], s[1]], [s[2], s[3]]];
    const grow = (path: P[]) => {
      for (;;) {
        const end = path[path.length - 1];
        const cand = map.get(k(end[0], end[1]));
        let found = -1;
        if (cand) for (const j of cand) if (!used[j]) { found = j; break; }
        if (found < 0) return;
        used[found] = 1;
        const t = segs[found];
        if (k(t[0], t[1]) === k(end[0], end[1])) path.push([t[2], t[3]]); else path.push([t[0], t[1]]);
      }
    };
    grow(fwd);
    const back: P[] = [fwd[0]];
    grow(back);
    const full = back.reverse().concat(fwd.slice(1));
    const closed = Math.hypot(full[0][0] - full[full.length - 1][0], full[0][1] - full[full.length - 1][1]) < 1e-3;
    let p = simplify(full, simplifyTol);
    if (smooth && p.length > 3) p = chaikin(p, 1, closed);
    if (p.length > 1) out.push(p);
  }
  return out;
}

/** Hatch a pixel mask with lines at an angle. spacing in px. Returns zig-zag ordered segments (px). */
export function hatchMask(mask: (x: number, y: number) => boolean, w: number, h: number, spacing: number, angleDeg: number, minLen = 1): Path[] {
  const a = (angleDeg * Math.PI) / 180, dx = Math.cos(a), dy = Math.sin(a), nx = -dy, ny = dx;
  const corners: P[] = [[0, 0], [w, 0], [0, h], [w, h]];
  const ns = corners.map(([x, y]) => x * nx + y * ny), ts = corners.map(([x, y]) => x * dx + y * dy);
  const nmin = Math.min(...ns), nmax = Math.max(...ns), tmin = Math.min(...ts), tmax = Math.max(...ts);
  const out: Path[] = [];
  const step = 0.5;
  let flip = false;
  for (let c = nmin + spacing / 2; c < nmax; c += spacing) {
    const runs: [number, number][] = [];
    let start: number | null = null;
    for (let t = tmin; t <= tmax + step; t += step) {
      const x = nx * c + dx * t, y = ny * c + dy * t;
      const inside = x >= 0 && y >= 0 && x < w && y < h && mask(x | 0, y | 0);
      if (inside && start === null) start = t;
      else if (!inside && start !== null) { if (t - step - start >= minLen) runs.push([start, t - step]); start = null; }
    }
    if (!runs.length) continue;
    if (flip) runs.reverse();
    for (const [t0, t1] of runs) {
      const p0: P = [nx * c + dx * t0, ny * c + dy * t0], p1: P = [nx * c + dx * t1, ny * c + dy * t1];
      out.push(flip ? [p1, p0] : [p0, p1]);
    }
    flip = !flip;
  }
  const inside = (x: number, y: number) => x >= 0 && y >= 0 && x < w && y < h && mask(x | 0, y | 0);
  return joinZigzag(out, spacing, inside);
}

export type ImageMode = 'hatch' | 'crosshatch' | 'shade' | 'outline' | 'wave' | 'stipple' | 'spiral';

export interface ImageParams {
  mode: ImageMode;
  threshold: number; // 0..1
  invert: boolean;   // draw light parts instead of dark
  brightness: number; contrast: number; gamma: number;
  density: number;   // fill percent 5..100
  walls: number;     // number of outlines
  angle: number;
  levels: number;    // for shade mode
  detail: number;    // 0.5..2 resolution multiplier
}

export const defaultImageParams: ImageParams = { mode: 'hatch', threshold: 0.5, invert: false, brightness: 0, contrast: 0, gamma: 1, density: 35, walls: 1, angle: 45, levels: 4, detail: 1 };

/**
 * Converts an image into pen paths.
 * frameW/H: displayed size in mm (scale applied). Returns local paths in the *unscaled* frame (divide by scale) handled by caller.
 */
export function imageToPaths(im: HTMLImageElement, key: string, wMm: number, hMm: number, pen: number, p: ImageParams): Path[] {
  const px = Math.max(0.12, pen / (2 * p.detail)); // mm per sample pixel
  let gw = Math.round(wMm / px), gh = Math.round(hMm / px);
  const maxPix = 1_400_000;
  if (gw * gh > maxPix) { const f = Math.sqrt(maxPix / (gw * gh)); gw = Math.round(gw * f); gh = Math.round(gh * f); }
  gw = Math.max(8, gw); gh = Math.max(8, gh);
  const mmx = wMm / gw, mmy = hMm / gh;
  const g = sampleGray(im, key, gw, gh);
  const L = adjust(g, p.brightness, p.contrast, p.gamma);
  const dark = (i: number) => (p.invert ? 1 - L[i] : L[i]);
  const toMm = (ps: Path[]) => ps.map((q) => q.map(([x, y]) => [x * mmx, y * mmy] as P));
  const spacingMm = pen / Math.max(0.02, p.density / 100);
  const spPx = spacingMm / mmx;
  const out: Path[] = [];

  if (p.mode === 'shade') {
    const angles = [p.angle, p.angle + 90, p.angle - 45, p.angle + 45, p.angle + 22.5];
    for (let lv = 0; lv < p.levels; lv++) {
      const thr = ((lv + 1) / (p.levels + 1)) * (p.threshold * 2);
      const sp = spPx * (1 + (p.levels - 1 - lv) * 0.35);
      out.push(...hatchMask((x, y) => dark(y * gw + x) < Math.min(0.98, thr), gw, gh, sp, angles[lv % angles.length], 1.5));
    }
    return toMm(out);
  }
  if (p.mode === 'wave') {
    const rows = Math.max(4, Math.round(gh / spPx));
    const rowH = gh / rows;
    for (let r = 0; r < rows; r++) {
      const yc = (r + 0.5) * rowH;
      const pts: P[] = [];
      let phase = 0;
      for (let x = 0; x <= gw; x += 0.5) {
        const v = 1 - dark(Math.min(gh - 1, yc | 0) * gw + Math.min(gw - 1, x | 0));
        const amp = v * rowH * 0.48;
        phase += 0.5 * (0.35 + v * 1.1) * (p.density / 35);
        pts.push([x, yc + amp * Math.sin(phase)]);
      }
      if (r % 2) pts.reverse();
      out.push(simplify(pts, 0.15));
    }
    return toMm(out);
  }
  if (p.mode === 'spiral') {
    const cx = gw / 2, cy = gh / 2, R = Math.hypot(cx, cy);
    const turns = R / spPx;
    const pts: P[] = [];
    let cur: P[] = [];
    const steps = Math.ceil(turns * 400);
    for (let k = 0; k <= steps; k++) {
      const t = k / steps, a = t * turns * 2 * Math.PI, r = t * R;
      const x = cx + r * Math.cos(a), y = cy + r * Math.sin(a);
      const inside = x >= 0 && y >= 0 && x < gw && y < gh;
      if (!inside) { if (cur.length > 1) out.push(simplify(cur, 0.1)); cur = []; continue; }
      const v = 1 - dark((y | 0) * gw + (x | 0));
      const off = v * spPx * 0.45 * Math.sin(k * 1.7);
      cur.push([x + off * Math.cos(a), y + off * Math.sin(a)]);
    }
    if (cur.length > 1) out.push(simplify(cur, 0.1));
    void pts;
    return toMm(out);
  }
  if (p.mode === 'stipple') {
    // ordered random dots, density weighted by darkness
    const cell = Math.max(2, spPx);
    let seed = 1234567;
    const rnd = () => ((seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
    const dot = pen / mmx * 0.25;
    for (let y = 0; y < gh; y += cell) {
      const row: Path[] = [];
      for (let x = 0; x < gw; x += cell) {
        const jx = x + rnd() * cell, jy = y + rnd() * cell;
        if (jx >= gw || jy >= gh) continue;
        const v = 1 - dark((jy | 0) * gw + (jx | 0));
        if (rnd() < Math.pow(v, 1.4)) row.push([[jx, jy], [jx + dot, jy + dot * 0.3]]);
      }
      if (((y / cell) | 0) % 2) row.reverse();
      out.push(...row);
    }
    return toMm(out);
  }

  // mask based modes
  const mask = new Uint8Array(gw * gh);
  for (let i = 0; i < mask.length; i++) mask[i] = dark(i) < p.threshold ? 1 : 0;
  const walls = p.mode === 'outline' ? Math.max(1, p.walls) : p.walls;
  const penPx = pen / mmx;
  const dist = walls > 0 || p.mode !== 'outline' ? distanceInside(mask, gw, gh) : null;
  if (dist) {
    for (let k = 0; k < walls; k++) {
      const off = k === 0 ? Math.min(penPx / 2, 0.75) : penPx / 2 + k * Math.max(penPx, spPx * 0.85);
      out.push(...contours(dist, gw, gh, off, 0.5, true));
    }
    if (p.mode === 'hatch' || p.mode === 'crosshatch') {
      const inner = walls > 0 ? penPx / 2 + walls * Math.max(penPx, spPx * 0.85) - penPx * 0.3 : 0;
      const m = (x: number, y: number) => dist[y * gw + x] > inner;
      out.push(...hatchMask(m, gw, gh, spPx, p.angle, 1));
      if (p.mode === 'crosshatch') out.push(...hatchMask(m, gw, gh, spPx, p.angle + 90, 1));
    }
  }
  return toMm(out);
}
