import type { P, Path } from './geom';

// ---------- SVG path data parser -> polylines ----------
export function parsePathData(d: string, tol = 0.25): Path[] {
  const toks = d.match(/[a-zA-Z]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?/g) ?? [];
  const out: Path[] = [];
  let cur: Path | null = null;
  let x = 0, y = 0, sx = 0, sy = 0, cmd = '', lcx = 0, lcy = 0, lqx = 0, lqy = 0, prev = '';
  let i = 0;
  const num = () => parseFloat(toks[i++]);
  const isNum = () => i < toks.length && !/^[a-zA-Z]$/.test(toks[i]);
  const lineTo = (nx: number, ny: number) => { if (!cur) { cur = [[x, y]]; out.push(cur); } cur.push([nx, ny]); x = nx; y = ny; };
  const cubic = (x1: number, y1: number, x2: number, y2: number, x3: number, y3: number) => {
    const x0 = x, y0 = y;
    const L = Math.hypot(x1 - x0, y1 - y0) + Math.hypot(x2 - x1, y2 - y1) + Math.hypot(x3 - x2, y3 - y2);
    const n = Math.max(2, Math.min(64, Math.ceil(Math.sqrt(L / tol) * 1.2)));
    for (let k = 1; k <= n; k++) {
      const t = k / n, u = 1 - t;
      lineTo(u * u * u * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * x3, u * u * u * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * y3);
    }
  };
  const quad = (x1: number, y1: number, x2: number, y2: number) => {
    const x0 = x, y0 = y;
    const L = Math.hypot(x1 - x0, y1 - y0) + Math.hypot(x2 - x1, y2 - y1);
    const n = Math.max(2, Math.min(48, Math.ceil(Math.sqrt(L / tol))));
    for (let k = 1; k <= n; k++) { const t = k / n, u = 1 - t; lineTo(u * u * x0 + 2 * u * t * x1 + t * t * x2, u * u * y0 + 2 * u * t * y1 + t * t * y2); }
  };
  const arc = (rx: number, ry: number, phi: number, fa: number, fs: number, x2: number, y2: number) => {
    const x1 = x, y1 = y;
    if (rx === 0 || ry === 0) { lineTo(x2, y2); return; }
    rx = Math.abs(rx); ry = Math.abs(ry);
    const ph = (phi * Math.PI) / 180, cp = Math.cos(ph), sp = Math.sin(ph);
    const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
    const x1p = cp * dx + sp * dy, y1p = -sp * dx + cp * dy;
    const lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
    if (lam > 1) { rx *= Math.sqrt(lam); ry *= Math.sqrt(lam); }
    const sign = fa === fs ? -1 : 1;
    const num_ = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
    const co = sign * Math.sqrt(Math.max(0, num_ / (rx * rx * y1p * y1p + ry * ry * x1p * x1p)));
    const cxp = (co * rx * y1p) / ry, cyp = (-co * ry * x1p) / rx;
    const cx = cp * cxp - sp * cyp + (x1 + x2) / 2, cy = sp * cxp + cp * cyp + (y1 + y2) / 2;
    const ang = (ux: number, uy: number, vx: number, vy: number) => { const a = Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy); return a; };
    const t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
    let dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
    if (!fs && dt > 0) dt -= 2 * Math.PI; else if (fs && dt < 0) dt += 2 * Math.PI;
    const n = Math.max(4, Math.min(96, Math.ceil((Math.abs(dt) * Math.max(rx, ry)) / Math.max(0.3, tol * 4))));
    for (let k = 1; k <= n; k++) {
      const t = t1 + (dt * k) / n;
      lineTo(cx + rx * Math.cos(t) * cp - ry * Math.sin(t) * sp, cy + rx * Math.cos(t) * sp + ry * Math.sin(t) * cp);
    }
  };
  while (i < toks.length) {
    if (/^[a-zA-Z]$/.test(toks[i])) cmd = toks[i++];
    const rel = cmd === cmd.toLowerCase();
    const C = cmd.toUpperCase();
    const ox = rel ? x : 0, oy = rel ? y : 0;
    switch (C) {
      case 'M': {
        const nx = num() + ox, ny = num() + oy;
        cur = [[nx, ny]]; out.push(cur); x = sx = nx; y = sy = ny;
        cmd = rel ? 'l' : 'L';
        break;
      }
      case 'L': lineTo(num() + ox, num() + oy); break;
      case 'H': lineTo(num() + ox, y); break;
      case 'V': lineTo(x, num() + oy); break;
      case 'C': { const a = num() + ox, b = num() + oy, c = num() + ox, d2 = num() + oy, e = num() + ox, f = num() + oy; cubic(a, b, c, d2, e, f); lcx = c; lcy = d2; break; }
      case 'S': {
        const rx_ = /[CS]/.test(prev.toUpperCase()) ? 2 * x - lcx : x, ry_ = /[CS]/.test(prev.toUpperCase()) ? 2 * y - lcy : y;
        const c = num() + ox, d2 = num() + oy, e = num() + ox, f = num() + oy; cubic(rx_, ry_, c, d2, e, f); lcx = c; lcy = d2; break;
      }
      case 'Q': { const a = num() + ox, b = num() + oy, e = num() + ox, f = num() + oy; quad(a, b, e, f); lqx = a; lqy = b; break; }
      case 'T': {
        const a = /[QT]/.test(prev.toUpperCase()) ? 2 * x - lqx : x, b = /[QT]/.test(prev.toUpperCase()) ? 2 * y - lqy : y;
        const e = num() + ox, f = num() + oy; quad(a, b, e, f); lqx = a; lqy = b; break;
      }
      case 'A': { const rx = num(), ry = num(), ph = num(), fa = num(), fs = num(), e = num() + ox, f = num() + oy; arc(rx, ry, ph, fa, fs, e, f); break; }
      case 'Z': {
        if (cur) { cur.push([sx, sy]); }
        x = sx; y = sy; cur = null; prev = 'Z'; continue;
      }
      default: i++; continue;
    }
    prev = cmd;
    if (!isNum() && i < toks.length && !/^[a-zA-Z]$/.test(toks[i])) i++;
  }
  return out.filter((p) => p.length > 1);
}

// ---------- shapes ----------
export type ShapeKind = 'rect' | 'ellipse' | 'polygon' | 'star' | 'heart' | 'spiral' | 'line' | 'grid' | 'wave' | 'flower';
export function shapePaths(kind: ShapeKind, w: number, h: number, opt: { sides?: number; turns?: number; radius?: number }): Path[] {
  const cx = w / 2, cy = h / 2;
  const ring = (fn: (t: number) => P, n = 120): Path => { const p: Path = []; for (let k = 0; k <= n; k++) p.push(fn(k / n)); return p; };
  switch (kind) {
    case 'rect': {
      const r = Math.min(opt.radius ?? 0, w / 2, h / 2);
      if (r <= 0) return [[[0, 0], [w, 0], [w, h], [0, h], [0, 0]]];
      const p: Path = [];
      const corner = (x0: number, y0: number, a0: number) => { for (let k = 0; k <= 8; k++) { const a = a0 + (k / 8) * (Math.PI / 2); p.push([x0 + r * Math.cos(a), y0 + r * Math.sin(a)]); } };
      corner(w - r, r, -Math.PI / 2); corner(w - r, h - r, 0); corner(r, h - r, Math.PI / 2); corner(r, r, Math.PI);
      p.push(p[0]);
      return [p];
    }
    case 'ellipse': return [ring((t) => [cx + (w / 2) * Math.cos(t * 2 * Math.PI), cy + (h / 2) * Math.sin(t * 2 * Math.PI)], 144)];
    case 'polygon': {
      const n = Math.max(3, opt.sides ?? 6);
      return [ring((t) => { const a = -Math.PI / 2 + t * 2 * Math.PI; return [cx + (w / 2) * Math.cos(a), cy + (h / 2) * Math.sin(a)]; }, n)];
    }
    case 'star': {
      const n = Math.max(3, opt.sides ?? 5), p: Path = [];
      for (let k = 0; k <= n * 2; k++) {
        const a = -Math.PI / 2 + (k / (n * 2)) * 2 * Math.PI, r = k % 2 ? 0.45 : 1;
        p.push([cx + (w / 2) * r * Math.cos(a), cy + (h / 2) * r * Math.sin(a)]);
      }
      return [p];
    }
    case 'heart': return [ring((t) => {
      const a = t * 2 * Math.PI;
      const x = 16 * Math.sin(a) ** 3, y = 13 * Math.cos(a) - 5 * Math.cos(2 * a) - 2 * Math.cos(3 * a) - Math.cos(4 * a);
      return [cx + (x / 34) * w, cy - ((y + 2) / 32) * h];
    }, 160)];
    case 'spiral': {
      const turns = opt.turns ?? 6;
      return [ring((t) => { const a = t * turns * 2 * Math.PI; return [cx + (w / 2) * t * Math.cos(a), cy + (h / 2) * t * Math.sin(a)]; }, Math.ceil(turns * 72))];
    }
    case 'flower': {
      const n = opt.sides ?? 6;
      return [ring((t) => { const a = t * 2 * Math.PI, r = 0.55 + 0.45 * Math.cos(n * a); return [cx + (w / 2) * r * Math.cos(a), cy + (h / 2) * r * Math.sin(a)]; }, 360)];
    }
    case 'wave': {
      const turns = opt.turns ?? 6;
      return [ring((t) => [t * w, cy + (h / 2) * Math.sin(t * turns * 2 * Math.PI)], Math.ceil(turns * 36))];
    }
    case 'grid': {
      const n = Math.max(1, opt.sides ?? 8), out: Path[] = [];
      for (let k = 0; k <= n; k++) { const x = (k / n) * w; out.push(k % 2 ? [[x, h], [x, 0]] : [[x, 0], [x, h]]); }
      for (let k = 0; k <= n; k++) { const y = (k / n) * h; out.push(k % 2 ? [[0, y], [w, y]] : [[w, y], [0, y]]); }
      return out;
    }
    case 'line': return [[[0, cy], [w, cy]]];
  }
}
export const shapeClosed = (k: ShapeKind) => !['spiral', 'line', 'grid', 'wave'].includes(k);

// ---------- SVG import ----------
export interface SvgImport { paths: Path[]; w: number; h: number; closedPaths: Path[] }

export function importSvg(text: string): SvgImport {
  const doc = new DOMParser().parseFromString(text, 'image/svg+xml');
  const root = doc.documentElement as unknown as SVGSVGElement;
  if (!root || root.nodeName.toLowerCase() !== 'svg') throw new Error('Geçerli bir SVG değil');
  const host = document.createElement('div');
  host.style.cssText = 'position:fixed;left:0;top:0;opacity:0;pointer-events:none;z-index:-1';
  document.body.appendChild(host);
  const svg = document.importNode(root, true) as unknown as SVGSVGElement;
  host.appendChild(svg);
  try {
    const vb = svg.viewBox?.baseVal;
    const unit = (v: string | null): number | null => {
      if (!v) return null;
      const m = /^([\d.]+)\s*(mm|cm|in|pt|px)?$/.exec(v.trim());
      if (!m) return null;
      const n = parseFloat(m[1]);
      return { mm: 1, cm: 10, in: 25.4, pt: 25.4 / 72, px: 25.4 / 96 }[m[2] ?? 'px']! * n;
    };
    let vw = vb && vb.width ? vb.width : parseFloat(svg.getAttribute('width') || '0') || 0;
    let vh = vb && vb.height ? vb.height : parseFloat(svg.getAttribute('height') || '0') || 0;
    const wmm = unit(svg.getAttribute('width'));
    // make 1 viewport px == 1 user unit
    svg.removeAttribute('transform');
    if (vw && vh) { svg.setAttribute('width', String(vw)); svg.setAttribute('height', String(vh)); }
    const mmPerUnit = wmm && vw ? wmm / vw : 25.4 / 96;
    const rootM = svg.getScreenCTM();
    const inv = rootM ? rootM.inverse() : null;
    const paths: Path[] = [], closedPaths: Path[] = [];
    const els = svg.querySelectorAll('path,line,polyline,polygon,rect,circle,ellipse');
    els.forEach((el) => {
      if (el.closest('defs,clipPath,mask,symbol,marker,pattern')) return;
      const cs = getComputedStyle(el);
      if (cs.display === 'none') return;
      const g = el as SVGGraphicsElement;
      let d = '';
      const a = (n: string) => parseFloat(el.getAttribute(n) || '0');
      switch (el.nodeName.toLowerCase()) {
        case 'path': d = el.getAttribute('d') || ''; break;
        case 'line': d = `M${a('x1')} ${a('y1')}L${a('x2')} ${a('y2')}`; break;
        case 'polyline': case 'polygon': {
          const pts = (el.getAttribute('points') || '').trim().split(/[\s,]+/).map(Number);
          if (pts.length < 4) return;
          d = 'M' + pts.join(' ') + (el.nodeName.toLowerCase() === 'polygon' ? 'Z' : '');
          break;
        }
        case 'rect': { const x = a('x'), y = a('y'), w = a('width'), h = a('height'); d = `M${x} ${y}H${x + w}V${y + h}H${x}Z`; break; }
        case 'circle': { const cx = a('cx'), cy = a('cy'), r = a('r'); d = `M${cx - r} ${cy}A${r} ${r} 0 1 0 ${cx + r} ${cy}A${r} ${r} 0 1 0 ${cx - r} ${cy}Z`; break; }
        case 'ellipse': { const cx = a('cx'), cy = a('cy'), rx = a('rx'), ry = a('ry'); d = `M${cx - rx} ${cy}A${rx} ${ry} 0 1 0 ${cx + rx} ${cy}A${rx} ${ry} 0 1 0 ${cx - rx} ${cy}Z`; break; }
      }
      const sc = g.getScreenCTM(); const m = sc && inv ? inv.multiply(sc) : null;
      const filled = cs.fill !== 'none' && cs.fill !== 'transparent';
      const ps = parsePathData(d, 0.15 / mmPerUnit);
      for (const p of ps) {
        const t: Path = m ? p.map(([x, y]) => [(m.a * x + m.c * y + m.e) * mmPerUnit, (m.b * x + m.d * y + m.f) * mmPerUnit]) : p.map(([x, y]) => [x * mmPerUnit, y * mmPerUnit]);
        paths.push(t);
        if (filled) closedPaths.push(t);
      }
    });
    if (!vw || !vh) { vw = 0; vh = 0; }
    // normalize
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (const p of paths) for (const [x, y] of p) { minX = Math.min(minX, x); minY = Math.min(minY, y); maxX = Math.max(maxX, x); maxY = Math.max(maxY, y); }
    if (!paths.length) throw new Error('SVG içinde çizilebilir yol bulunamadı');
    const norm = (ps: Path[]) => ps.map((p) => p.map(([x, y]) => [x - minX, y - minY] as P));
    return { paths: norm(paths), closedPaths: norm(closedPaths), w: Math.max(0.1, maxX - minX), h: Math.max(0.1, maxY - minY) };
  } finally {
    host.remove();
  }
}
