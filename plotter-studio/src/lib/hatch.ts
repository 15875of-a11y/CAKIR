import type { P, Path } from './geom';

/** Even-odd scanline hatch of closed polygons. Returns zig-zag ordered segments. */
export function hatchPolygons(polys: Path[], spacing: number, angleDeg: number, inset = 0): Path[] {
  if (spacing <= 0 || !polys.length) return [];
  const a = (angleDeg * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
  // rotate by -angle so hatch lines become horizontal
  const rp = polys.map((p) => p.map(([x, y]) => [x * c + y * s, -x * s + y * c] as P));
  let minY = Infinity, maxY = -Infinity;
  for (const p of rp) for (const q of p) { if (q[1] < minY) minY = q[1]; if (q[1] > maxY) maxY = q[1]; }
  const edges: [number, number, number, number][] = [];
  for (const p of rp) {
    const n = p.length;
    for (let i = 0; i < n; i++) {
      const p0 = p[i], p1 = p[(i + 1) % n];
      if (p0[1] === p1[1]) continue;
      edges.push([p0[0], p0[1], p1[0], p1[1]]);
    }
  }
  const out: Path[] = [];
  let flip = false;
  const start = minY + ((maxY - minY) % spacing) / 2;
  for (let y = start; y <= maxY; y += spacing) {
    const xs: number[] = [];
    for (const [x0, y0, x1, y1] of edges) {
      if ((y0 <= y && y1 > y) || (y1 <= y && y0 > y)) xs.push(x0 + ((y - y0) / (y1 - y0)) * (x1 - x0));
    }
    if (xs.length < 2) continue;
    xs.sort((m, n) => m - n);
    const segs: [number, number][] = [];
    for (let i = 0; i + 1 < xs.length; i += 2) {
      const xa = xs[i] + inset, xb = xs[i + 1] - inset;
      if (xb - xa > 1e-6) segs.push([xa, xb]);
    }
    if (flip) segs.reverse();
    for (const [xa, xb] of segs) {
      const p0: P = flip ? [xb, y] : [xa, y];
      const p1: P = flip ? [xa, y] : [xb, y];
      out.push([[p0[0] * c - p0[1] * s, p0[0] * s + p0[1] * c], [p1[0] * c - p1[1] * s, p1[0] * s + p1[1] * c]]);
    }
    flip = !flip;
  }
  return joinZigzag(out, spacing, (x, y) => pointInPolys(polys, x, y));
}

/** Closes open subpaths and returns only closed rings usable for fill. */
export function closedRings(paths: Path[], tol = 0.5): Path[] {
  return paths.filter((p) => p.length > 2).map((p) => {
    const a = p[0], b = p[p.length - 1];
    if (Math.hypot(a[0] - b[0], a[1] - b[1]) <= tol) return p;
    return [...p, a];
  });
}

/** Joins consecutive zig-zag hatch segments into continuous strokes when the connector stays inside the shape. */
export function joinZigzag(segs: Path[], spacing: number, inside: (x: number, y: number) => boolean): Path[] {
  const out: Path[] = [];
  let cur: Path | null = null;
  const maxGap = spacing * 2.2;
  for (const s of segs) {
    if (cur) {
      const a = cur[cur.length - 1], b = s[0];
      const d = Math.hypot(b[0] - a[0], b[1] - a[1]);
      let ok = d <= maxGap;
      if (ok) for (const t of [0.25, 0.5, 0.75]) if (!inside(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)) { ok = false; break; }
      if (ok) { for (const q of s) cur.push(q); continue; }
      out.push(cur);
    }
    cur = s.slice();
  }
  if (cur) out.push(cur);
  return out;
}

export function pointInPolys(polys: Path[], x: number, y: number): boolean {
  let inside = false;
  for (const p of polys) {
    for (let i = 0, j = p.length - 1; i < p.length; j = i++) {
      const [xi, yi] = p[i], [xj, yj] = p[j];
      if ((yi > y) !== (yj > y) && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
    }
  }
  return inside;
}
