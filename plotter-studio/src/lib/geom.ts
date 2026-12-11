export type P = [number, number];
export type Path = P[];

export interface Bounds { minX: number; minY: number; maxX: number; maxY: number }

export const emptyBounds = (): Bounds => ({ minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity });

export function boundsOf(paths: Path[], b: Bounds = emptyBounds()): Bounds {
  for (const p of paths) for (const [x, y] of p) {
    if (x < b.minX) b.minX = x; if (y < b.minY) b.minY = y;
    if (x > b.maxX) b.maxX = x; if (y > b.maxY) b.maxY = y;
  }
  return b;
}
export const validBounds = (b: Bounds) => isFinite(b.minX) && isFinite(b.maxX);

export function pathLength(p: Path): number {
  let l = 0;
  for (let i = 1; i < p.length; i++) l += Math.hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1]);
  return l;
}

// 2D affine matrix [a b c d e f] => x' = a x + c y + e ; y' = b x + d y + f
export type M = [number, number, number, number, number, number];
export const I: M = [1, 0, 0, 1, 0, 0];
export const mul = (m: M, n: M): M => [
  m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
  m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
  m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5],
];
export const translate = (x: number, y: number): M => [1, 0, 0, 1, x, y];
export const scaleM = (sx: number, sy: number = sx): M => [sx, 0, 0, sy, 0, 0];
export const rotateM = (deg: number): M => { const r = (deg * Math.PI) / 180, c = Math.cos(r), s = Math.sin(r); return [c, s, -s, c, 0, 0]; };
export const apply = (m: M, p: P): P => [m[0] * p[0] + m[2] * p[1] + m[4], m[1] * p[0] + m[3] * p[1] + m[5]];
export const transformPaths = (paths: Path[], m: M): Path[] => paths.map((p) => p.map((q) => apply(m, q)));
export function invert(m: M): M {
  const det = m[0] * m[3] - m[1] * m[2];
  return [m[3] / det, -m[1] / det, -m[2] / det, m[0] / det, (m[2] * m[5] - m[3] * m[4]) / det, (m[1] * m[4] - m[0] * m[5]) / det];
}

// Ramer–Douglas–Peucker
export function simplify(p: Path, tol: number): Path {
  if (p.length <= 2 || tol <= 0) return p;
  const keep = new Uint8Array(p.length);
  keep[0] = keep[p.length - 1] = 1;
  const stack: [number, number][] = [[0, p.length - 1]];
  const t2 = tol * tol;
  while (stack.length) {
    const [a, b] = stack.pop()!;
    const [ax, ay] = p[a], [bx, by] = p[b];
    const dx = bx - ax, dy = by - ay, L2 = dx * dx + dy * dy;
    let maxD = -1, idx = -1;
    for (let i = a + 1; i < b; i++) {
      const [px, py] = p[i];
      let d2: number;
      if (L2 === 0) d2 = (px - ax) ** 2 + (py - ay) ** 2;
      else {
        let t = ((px - ax) * dx + (py - ay) * dy) / L2; t = Math.max(0, Math.min(1, t));
        d2 = (px - ax - t * dx) ** 2 + (py - ay - t * dy) ** 2;
      }
      if (d2 > maxD) { maxD = d2; idx = i; }
    }
    if (maxD > t2 && idx > 0) { keep[idx] = 1; stack.push([a, idx], [idx, b]); }
  }
  const out: Path = [];
  for (let i = 0; i < p.length; i++) if (keep[i]) out.push(p[i]);
  return out;
}

// Chaikin smoothing (keeps endpoints for open paths)
export function chaikin(p: Path, iterations = 1, closed = false): Path {
  let cur = p;
  for (let it = 0; it < iterations; it++) {
    if (cur.length < 3) return cur;
    const out: Path = closed ? [] : [cur[0]];
    const n = cur.length;
    const lim = closed ? n - 1 : n - 1;
    for (let i = 0; i < lim; i++) {
      const [x0, y0] = cur[i], [x1, y1] = cur[i + 1];
      out.push([0.75 * x0 + 0.25 * x1, 0.75 * y0 + 0.25 * y1], [0.25 * x0 + 0.75 * x1, 0.25 * y0 + 0.75 * y1]);
    }
    if (closed) out.push(out[0]); else out.push(cur[n - 1]);
    cur = out;
  }
  return cur;
}

// Clip polylines to a rectangle (Liang–Barsky per segment)
export function clipPaths(paths: Path[], r: Bounds): Path[] {
  const out: Path[] = [];
  for (const p of paths) {
    let cur: Path | null = null;
    for (let i = 1; i < p.length; i++) {
      const seg = clipSeg(p[i - 1], p[i], r);
      if (!seg) { if (cur) { out.push(cur); cur = null; } continue; }
      const [a, b, aIn, bIn] = seg;
      if (!cur || !aIn) { if (cur) out.push(cur); cur = [a]; }
      cur.push(b);
      if (!bIn) { out.push(cur); cur = null; }
    }
    if (cur && cur.length > 1) out.push(cur);
  }
  return out;
}
function clipSeg(a: P, b: P, r: Bounds): [P, P, boolean, boolean] | null {
  let t0 = 0, t1 = 1;
  const dx = b[0] - a[0], dy = b[1] - a[1];
  const ps = [-dx, dx, -dy, dy];
  const qs = [a[0] - r.minX, r.maxX - a[0], a[1] - r.minY, r.maxY - a[1]];
  for (let i = 0; i < 4; i++) {
    if (ps[i] === 0) { if (qs[i] < 0) return null; continue; }
    const t = qs[i] / ps[i];
    if (ps[i] < 0) { if (t > t1) return null; if (t > t0) t0 = t; }
    else { if (t < t0) return null; if (t < t1) t1 = t; }
  }
  return [[a[0] + t0 * dx, a[1] + t0 * dy], [a[0] + t1 * dx, a[1] + t1 * dy], t0 === 0, t1 === 1];
}

export const fmt = (n: number, d = 1) => n.toLocaleString('tr-TR', { minimumFractionDigits: d, maximumFractionDigits: d });

export function formatDuration(sec: number): string {
  if (!isFinite(sec)) return '—';
  sec = Math.round(sec);
  const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
  if (h) return `${h} sa ${m} dk`;
  if (m) return `${m} dk ${s.toString().padStart(2, '0')} sn`;
  return `${s} sn`;
}
export function clockDuration(sec: number): string {
  sec = Math.max(0, Math.round(sec));
  const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
  return (h ? h + ':' + String(m).padStart(2, '0') : String(m)) + ':' + String(s).padStart(2, '0');
}
export function compact(n: number): string {
  if (n >= 1e6) return fmt(n / 1e6, 2) + ' M';
  if (n >= 1e4) return fmt(n / 1e3, 1) + ' B';
  return Math.round(n).toLocaleString('tr-TR');
}
export const uid = () => Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
