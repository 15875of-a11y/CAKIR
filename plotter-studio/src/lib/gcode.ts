import type { P, Path, Bounds } from './geom';
import { simplify, clipPaths, pathLength } from './geom';

// ===================== Profiles =====================
export type Origin = 'bottom-left' | 'top-left' | 'bottom-right' | 'top-right';
export type PenMode = 'z' | 'm3' | 'custom';

export interface MachineProfile {
  id: string; name: string;
  bedW: number; bedH: number;          // max travel (mm)
  paperX: number; paperY: number;      // paper corner offset on machine (mm)
  origin: Origin;                       // which paper corner = machine origin direction
  penMode: PenMode;
  zUp: number; zDown: number; zFeed: number;
  m3Up: string; m3Down: string;          // e.g. "M3 S30" / "M3 S90"
  zMid?: number; m3Mid?: string;          // orta konum (kalem takma / bekleme)
  customUp: string; customDown: string;
  penUpDelay: number; penDownDelay: number; // seconds
  drawFeed: number; travelFeed: number;   // mm/min
  accel: number;                           // mm/s^2
  maxRate: number;                         // mm/min (rapid)
  junctionDev: number;
  stepsPerMm: number;
  kinematics: 'corexy' | 'cartesian';
  header: string; footer: string;
  useG0ForTravel: boolean;
  homeAtStart: boolean;
  returnHome: boolean;
  decimals: number;
  host: string; wsPort: number;          // FluidNC address
  sendMode: 'upload' | 'stream';
  fsTarget: 'localfs' | 'sd';
}

export const defaultMachine: MachineProfile = {
  id: 'default', name: 'CoreXY Pen Plotter (FluidNC)',
  bedW: 230, bedH: 310, paperX: 0, paperY: 0, origin: 'bottom-left',
  penMode: 'm3', zUp: 5, zDown: 0, zFeed: 3000,
  m3Up: 'M3 S2500', m3Mid: 'M3 S1500', m3Down: 'M3 S0', customUp: 'G0 Z5', customDown: 'G1 Z0 F3000',
  penUpDelay: 0.6, penDownDelay: 0.5,
  drawFeed: 3000, travelFeed: 6000, accel: 200, maxRate: 8000, junctionDev: 0.01,
  stepsPerMm: 80, kinematics: 'corexy',
  header: 'G21 ; mm\nG90 ; mutlak koordinat', footer: '',
  useG0ForTravel: true, homeAtStart: false, returnHome: true, decimals: 2,
  host: '192.168.0.1', wsPort: 81, sendMode: 'upload', fsTarget: 'localfs',
};

export interface PenProfile {
  id: string; name: string; color: string; width: number; // mm
  type: 'fineliner' | 'gel' | 'ballpoint' | 'marker' | 'pencil' | 'brush';
  drawFeed?: number; zDown?: number; downDelay?: number;
  lifeMeters: number; usedMeters: number; notes: string;
}

export interface GenOptions {
  optimize: boolean; reverse: boolean; mergeTol: number; simplifyTol: number;
  clipToPaper: boolean; margin: number; penChangePause: boolean; passes: number;
}
export const defaultGen: GenOptions = { optimize: true, reverse: true, mergeTol: 0.3, simplifyTol: 0.02, clipToPaper: true, margin: 0, penChangePause: true, passes: 1 };

// ===================== Toolpath =====================
export interface Group { penId: string; color: string; name: string; paths: Path[] }

export interface Move { x: number; y: number; down: boolean; feed: number } // paper coordinates (mm, y-down)

export interface Stats {
  drawMm: number; travelMm: number; penLifts: number; strokes: number;
  gcodeLines: number; drawMoves: number; travelMoves: number;
  timeSec: number; steps: number; bounds: Bounds | null; pens: number; segments: number;
}

export interface SimSeg { x0: number; y0: number; x1: number; y1: number; t0: number; t1: number; down: boolean; color: string }

export interface GenResult { gcode: string; stats: Stats; sim: SimSeg[]; ordered: { color: string; paths: Path[] }[] }

// --------- optimization: nearest neighbour with grid index ---------
export function orderPaths(paths: Path[], start: P, allowReverse: boolean): Path[] {
  const n = paths.length;
  if (n < 2) return paths.slice();
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
  for (const p of paths) for (const q of [p[0], p[p.length - 1]]) { minX = Math.min(minX, q[0]); minY = Math.min(minY, q[1]); maxX = Math.max(maxX, q[0]); maxY = Math.max(maxY, q[1]); }
  const cell = Math.max(1, Math.sqrt(((maxX - minX + 1) * (maxY - minY + 1)) / n) * 1.5);
  const gx = Math.ceil((maxX - minX + 1) / cell) + 1, gy = Math.ceil((maxY - minY + 1) / cell) + 1;
  const grid: number[][] = Array.from({ length: gx * gy }, () => []);
  const ci = (x: number, y: number) => Math.min(gx - 1, Math.max(0, Math.floor((x - minX) / cell))) + gx * Math.min(gy - 1, Math.max(0, Math.floor((y - minY) / cell)));
  // endpoints entries: id*2 = start, id*2+1 = end
  for (let i = 0; i < n; i++) {
    const p = paths[i];
    grid[ci(p[0][0], p[0][1])].push(i * 2);
    if (allowReverse) grid[ci(p[p.length - 1][0], p[p.length - 1][1])].push(i * 2 + 1);
  }
  const used = new Uint8Array(n);
  const out: Path[] = [];
  let cur = start;
  for (let k = 0; k < n; k++) {
    const cx = Math.floor((cur[0] - minX) / cell), cy = Math.floor((cur[1] - minY) / cell);
    let best = -1, bestD = Infinity;
    for (let r = 0; r < Math.max(gx, gy) + 2; r++) {
      for (let yy = cy - r; yy <= cy + r; yy++) {
        if (yy < 0 || yy >= gy) continue;
        for (let xx = cx - r; xx <= cx + r; xx++) {
          if (xx < 0 || xx >= gx) continue;
          if (r > 0 && yy !== cy - r && yy !== cy + r && xx !== cx - r && xx !== cx + r) continue;
          const bucket = grid[xx + gx * yy];
          for (let b = bucket.length - 1; b >= 0; b--) {
            const e = bucket[b], id = e >> 1;
            if (used[id]) { bucket[b] = bucket[bucket.length - 1]; bucket.pop(); continue; }
            const p = paths[id], q = e & 1 ? p[p.length - 1] : p[0];
            const d = (q[0] - cur[0]) ** 2 + (q[1] - cur[1]) ** 2;
            if (d < bestD) { bestD = d; best = e; }
          }
        }
      }
      if (best >= 0 && Math.sqrt(bestD) < r * cell) break;
    }
    if (best < 0) break;
    const id = best >> 1;
    used[id] = 1;
    const p = best & 1 ? paths[id].slice().reverse() : paths[id];
    out.push(p);
    cur = p[p.length - 1];
  }
  return out;
}

// --------- time estimation (GRBL-like planner) ---------
interface Seg { dx: number; dy: number; len: number; v: number; stopAfter: boolean; dwell: number }
export function estimateTimes(segs: Seg[], accel: number, jd: number): number[] {
  const n = segs.length;
  const a = Math.max(1, accel);
  const vmaxJ = new Float64Array(n + 1); // junction speed before segment i (entry)
  vmaxJ[0] = 0;
  for (let i = 1; i < n; i++) {
    const p = segs[i - 1], c = segs[i];
    if (p.stopAfter || p.len === 0 || c.len === 0) { vmaxJ[i] = 0; continue; }
    const cos = -((p.dx * c.dx + p.dy * c.dy) / (p.len * c.len));
    if (cos > 0.999999) { vmaxJ[i] = 0; continue; }
    if (cos < -0.999999) { vmaxJ[i] = Math.min(p.v, c.v); continue; }
    const sinH = Math.sqrt((1 - cos) / 2);
    vmaxJ[i] = Math.min(p.v, c.v, Math.sqrt((a * jd * sinH) / (1 - sinH)));
  }
  vmaxJ[n] = 0;
  // backward pass
  const entry = Float64Array.from(vmaxJ);
  for (let i = n - 1; i >= 0; i--) entry[i] = Math.min(entry[i], Math.sqrt(entry[i + 1] ** 2 + 2 * a * segs[i].len));
  // forward pass
  for (let i = 0; i < n; i++) entry[i + 1] = Math.min(entry[i + 1], Math.sqrt(entry[i] ** 2 + 2 * a * segs[i].len));
  const times: number[] = new Array(n);
  for (let i = 0; i < n; i++) {
    const s = segs[i], v0 = entry[i], v1 = entry[i + 1], vm = s.v, L = s.len;
    let t: number;
    if (L <= 0) t = 0;
    else {
      const da = (vm * vm - v0 * v0) / (2 * a), dd = (vm * vm - v1 * v1) / (2 * a);
      if (da + dd <= L) t = (vm - v0) / a + (vm - v1) / a + (L - da - dd) / vm;
      else {
        const vp = Math.sqrt(Math.max(0, (2 * a * L + v0 * v0 + v1 * v1) / 2));
        t = Math.max(0, (vp - v0) / a) + Math.max(0, (vp - v1) / a);
      }
    }
    times[i] = t + s.dwell;
  }
  return times;
}

// --------- coordinate mapping ---------
export function paperToMachine(m: MachineProfile, paperW: number, paperH: number) {
  const fx = m.origin.endsWith('right'), fy = m.origin.startsWith('bottom');
  return (x: number, y: number): P => [m.paperX + (fx ? paperW - x : x), m.paperY + (fy ? paperH - y : y)];
}
export function machineToPaper(m: MachineProfile, paperW: number, paperH: number) {
  const fx = m.origin.endsWith('right'), fy = m.origin.startsWith('bottom');
  return (X: number, Y: number): P => { const x = X - m.paperX, y = Y - m.paperY; return [fx ? paperW - x : x, fy ? paperH - y : y]; };
}

export function generate(groups: Group[], m: MachineProfile, pens: Map<string, PenProfile>, paperW: number, paperH: number, opt: GenOptions, title = 'çizim'): GenResult {
  const toM = paperToMachine(m, paperW, paperH);
  const d = Math.max(0, Math.min(4, m.decimals));
  const f = (v: number) => { const s = v.toFixed(d); return s.includes('.') ? s.replace(/\.?0+$/, '') || '0' : s; };
  const lines: string[] = [];
  const clipRect: Bounds = { minX: opt.margin, minY: opt.margin, maxX: paperW - opt.margin, maxY: paperH - opt.margin };
  // machine bounds expressed in paper coordinates
  const toP = machineToPaper(m, paperW, paperH);
  const a = toP(0, 0), b = toP(m.bedW, m.bedH);
  const machRect: Bounds = { minX: Math.min(a[0], b[0]), minY: Math.min(a[1], b[1]), maxX: Math.max(a[0], b[0]), maxY: Math.max(a[1], b[1]) };

  const now = new Date();
  lines.push(`; ${title}`, `; Plotter Studio • ${now.toLocaleString('tr-TR')}`);
  lines.push(...m.header.split('\n').filter((l) => l.trim()));
  if (m.homeAtStart) lines.push('$H');

  const penUp = (): string[] => {
    const out: string[] = [];
    if (m.penMode === 'z') out.push(`G0 Z${f(m.zUp)}`);
    else if (m.penMode === 'm3') out.push(m.m3Up);
    else out.push(...m.customUp.split('\n'));
    if (m.penUpDelay > 0) out.push(`G4 P${f(m.penUpDelay)}`);
    return out;
  };
  const penDown = (pen?: PenProfile): string[] => {
    const out: string[] = [];
    const z = pen?.zDown ?? m.zDown;
    if (m.penMode === 'z') out.push(`G1 Z${f(z)} F${Math.round(m.zFeed)}`);
    else if (m.penMode === 'm3') out.push(m.m3Down);
    else out.push(...m.customDown.split('\n'));
    // servoda makinenin bekleme süresinin altına inme (kalem tam inmeden çizim başlamasın)
    const dl = m.penMode === 'm3' ? Math.max(pen?.downDelay ?? 0, m.penDownDelay) : pen?.downDelay ?? m.penDownDelay;
    if (dl > 0) out.push(`G4 P${f(dl)}`);
    return out;
  };

  const sim: SimSeg[] = [];
  const segs: Seg[] = [];
  const segMeta: { x0: number; y0: number; x1: number; y1: number; down: boolean; color: string }[] = [];
  const pushSeg = (x0: number, y0: number, x1: number, y1: number, down: boolean, feed: number, color: string, stopAfter = false, dwell = 0) => {
    const dx = x1 - x0, dy = y1 - y0, len = Math.hypot(dx, dy);
    segs.push({ dx, dy, len, v: feed / 60, stopAfter, dwell });
    segMeta.push({ x0, y0, x1, y1, down, color });
  };

  let cur: P = [0, 0];
  // start at machine origin expressed in paper coords
  cur = toP(0, 0);
  const stats: Stats = { drawMm: 0, travelMm: 0, penLifts: 0, strokes: 0, gcodeLines: 0, drawMoves: 0, travelMoves: 0, timeSec: 0, steps: 0, bounds: null, pens: 0, segments: 0 };
  const bb: Bounds = { minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity };
  lines.push(...penUp());
  pushSeg(cur[0], cur[1], cur[0], cur[1], false, m.maxRate, '#000', true, m.penUpDelay);
  let steps = 0;
  const addSteps = (dx: number, dy: number) => { steps += m.kinematics === 'corexy' ? (Math.abs(dx + dy) + Math.abs(dx - dy)) * m.stepsPerMm : (Math.abs(dx) + Math.abs(dy)) * m.stepsPerMm; };
  const ordered: { color: string; paths: Path[] }[] = [];

  let first = true;
  for (const g of groups) {
    const pen = pens.get(g.penId);
    const feed = pen?.drawFeed ?? m.drawFeed;
    let paths = g.paths.map((p) => simplify(p, opt.simplifyTol)).filter((p) => p.length > 1 && pathLength(p) > 0.01);
    if (opt.clipToPaper) paths = clipPaths(paths, clipRect);
    paths = clipPaths(paths, machRect);
    if (!paths.length) continue;
    if (opt.optimize) paths = orderPaths(paths, cur, opt.reverse);
    if (opt.passes > 1) paths = paths.flatMap((p) => Array.from({ length: opt.passes }, (_, k) => (k % 2 ? p.slice().reverse() : p)));
    ordered.push({ color: g.color, paths });
    stats.pens++;
    if (!first && opt.penChangePause) {
      lines.push(`; ---- Kalem değişimi: ${pen?.name ?? g.name} ----`);
      const park = toP(0, 0);
      lines.push('G0 X0 Y0', 'M0 ; kalemi değiştirip devam (~) gönderin');
      stats.travelMm += Math.hypot(park[0] - cur[0], park[1] - cur[1]);
      pushSeg(cur[0], cur[1], park[0], park[1], false, m.maxRate, g.color, true, 0);
      cur = park;
    } else lines.push(`; ---- ${pen?.name ?? g.name} ----`);
    first = false;
    let penIsDown = false;
    for (const p of paths) {
      const s = p[0];
      const gap = Math.hypot(s[0] - cur[0], s[1] - cur[1]);
      if (penIsDown && gap <= opt.mergeTol) {
        // connect without lifting
      } else {
        if (penIsDown) {
          lines.push(...penUp()); stats.penLifts++;
          pushSeg(cur[0], cur[1], cur[0], cur[1], false, m.maxRate, g.color, true, m.penUpDelay + Math.abs(m.zUp - m.zDown) / (m.zFeed / 60));
          penIsDown = false;
        }
        const ms = toM(s[0], s[1]);
        lines.push(`${m.useG0ForTravel ? 'G0' : 'G1'} X${f(ms[0])} Y${f(ms[1])}${m.useG0ForTravel ? '' : ' F' + Math.round(m.travelFeed)}`);
        stats.travelMm += gap; stats.travelMoves++;
        addSteps(s[0] - cur[0], s[1] - cur[1]);
        pushSeg(cur[0], cur[1], s[0], s[1], false, m.useG0ForTravel ? m.maxRate : m.travelFeed, g.color, true, 0);
        cur = s;
        lines.push(...penDown(pen));
        pushSeg(cur[0], cur[1], cur[0], cur[1], false, m.maxRate, g.color, true, (pen?.downDelay ?? m.penDownDelay) + Math.abs(m.zUp - m.zDown) / (m.zFeed / 60));
        penIsDown = true;
        stats.strokes++;
      }
      let firstFeed = true;
      for (let i = penIsDown && gap <= opt.mergeTol && cur !== s ? 0 : 1; i < p.length; i++) {
        const q = p[i];
        const len = Math.hypot(q[0] - cur[0], q[1] - cur[1]);
        if (len < 1e-4) continue;
        const mq = toM(q[0], q[1]);
        lines.push(`G1 X${f(mq[0])} Y${f(mq[1])}${firstFeed ? ' F' + Math.round(feed) : ''}`);
        firstFeed = false;
        stats.drawMm += len; stats.drawMoves++;
        addSteps(q[0] - cur[0], q[1] - cur[1]);
        pushSeg(cur[0], cur[1], q[0], q[1], true, feed, g.color);
        if (q[0] < bb.minX) bb.minX = q[0]; if (q[1] < bb.minY) bb.minY = q[1]; if (q[0] > bb.maxX) bb.maxX = q[0]; if (q[1] > bb.maxY) bb.maxY = q[1];
        cur = q;
      }
    }
    if (penIsDown) {
      lines.push(...penUp()); stats.penLifts++;
      pushSeg(cur[0], cur[1], cur[0], cur[1], false, m.maxRate, g.color, true, m.penUpDelay);
    }
  }
  if (m.returnHome) {
    const home = toP(0, 0);
    lines.push('G0 X0 Y0');
    stats.travelMm += Math.hypot(home[0] - cur[0], home[1] - cur[1]);
    addSteps(home[0] - cur[0], home[1] - cur[1]);
    pushSeg(cur[0], cur[1], home[0], home[1], false, m.maxRate, '#000', true);
  }
  lines.push(...m.footer.split('\n').filter((l) => l.trim()));
  lines.push('M2 ; bitti');

  const times = estimateTimes(segs, m.accel, m.junctionDev);
  let t = 0;
  for (let i = 0; i < segs.length; i++) {
    const s = segMeta[i], dt = times[i];
    sim.push({ ...s, t0: t, t1: t + dt });
    t += dt;
  }
  stats.timeSec = t;
  stats.steps = steps;
  stats.gcodeLines = lines.length;
  stats.segments = stats.drawMoves + stats.travelMoves;
  stats.bounds = isFinite(bb.minX) ? bb : null;
  return { gcode: lines.join('\n') + '\n', stats, sim, ordered };
}

// ===================== G-code parsing (import) =====================
export interface ParsedGcode { paths: Path[]; travel: Path[]; bounds: Bounds; lines: number; mode: string }

export function parseGcode(text: string): ParsedGcode {
  const rows = text.split(/\r?\n/);
  type Mv = { x: number; y: number; z: number; g: number; spindle: number; i?: number; j?: number; r?: number; hasXY: boolean };
  const mv: Mv[] = [];
  let x = 0, y = 0, z = 0, g = 0, abs = true, scale = 1, spindle = 0;
  const zs = new Set<number>();
  let hasM3 = false, hasZ = false;
  for (let raw of rows) {
    raw = raw.replace(/\(.*?\)/g, '').replace(/;.*/, '').trim().toUpperCase();
    if (!raw || raw.startsWith('$') || raw.startsWith('%')) continue;
    const words = raw.match(/[A-Z][-+]?[\d.]+/g);
    if (!words) continue;
    let nx: number | null = null, ny: number | null = null, nz: number | null = null, I: number | undefined, J: number | undefined, R: number | undefined;
    let motion = false;
    for (const w of words) {
      const L = w[0], v = parseFloat(w.slice(1));
      if (L === 'G') {
        if ([0, 1, 2, 3].includes(v)) { g = v; motion = true; }
        else if (v === 90) abs = true; else if (v === 91) abs = false;
        else if (v === 20) scale = 25.4; else if (v === 21) scale = 1;
      } else if (L === 'X') nx = v * scale; else if (L === 'Y') ny = v * scale; else if (L === 'Z') nz = v * scale;
      else if (L === 'I') I = v * scale; else if (L === 'J') J = v * scale; else if (L === 'R') R = v * scale;
      else if (L === 'M') { if (v === 3 || v === 4) { hasM3 = true; spindle = 1; } if (v === 5) spindle = 0; }
      else if (L === 'S') { if (v === 0 && hasM3) spindle = 0; else if (hasM3 && spindle !== 0) spindle = v || 1; }
    }
    if (nx === null && ny === null && nz === null) continue;
    void motion;
    const tx = nx === null ? x : abs ? nx : x + nx, ty = ny === null ? y : abs ? ny : y + ny, tz = nz === null ? z : abs ? nz : z + nz;
    if (nz !== null) { hasZ = true; zs.add(tz); }
    mv.push({ x: tx, y: ty, z: tz, g, spindle, i: I, j: J, r: R, hasXY: nx !== null || ny !== null });
    x = tx; y = ty; z = tz;
  }
  // pen detection
  let mode: string;
  let isDown: (m: Mv) => boolean;
  if (hasZ && zs.size > 1) {
    const zArr = [...zs]; const mid = (Math.min(...zArr) + Math.max(...zArr)) / 2;
    isDown = (m) => m.z < mid; mode = 'Z ekseni (kalem Z ile)';
  } else if (hasM3) { isDown = (m) => m.spindle > 0; mode = 'M3/M5 (servo)'; }
  else { isDown = (m) => m.g !== 0; mode = 'G0 = kalem yukarı, G1 = kalem aşağı'; }
  const paths: Path[] = [], travel: Path[] = [];
  let cur: Path | null = null;
  let px = 0, py = 0;
  const b: Bounds = { minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity };
  const ext = (q: P) => { if (q[0] < b.minX) b.minX = q[0]; if (q[1] < b.minY) b.minY = q[1]; if (q[0] > b.maxX) b.maxX = q[0]; if (q[1] > b.maxY) b.maxY = q[1]; };
  for (const m of mv) {
    const down = isDown(m) && m.g !== 0;
    if (!m.hasXY) { if (!isDown(m)) cur = null; continue; }
    if (!down) { travel.push([[px, py], [m.x, m.y]]); cur = null; px = m.x; py = m.y; continue; }
    if (!cur) { cur = [[px, py]]; paths.push(cur); ext([px, py]); }
    if ((m.g === 2 || m.g === 3) && (m.i !== undefined || m.j !== undefined || m.r !== undefined)) {
      let cx: number, cy: number;
      if (m.r !== undefined && m.i === undefined && m.j === undefined) {
        const dx = m.x - px, dy = m.y - py, dd = Math.hypot(dx, dy);
        const h = Math.sqrt(Math.max(0, m.r * m.r - (dd / 2) ** 2)) * (m.g === 2 ? -1 : 1) * (m.r < 0 ? -1 : 1);
        cx = px + dx / 2 - (h * dy) / dd; cy = py + dy / 2 + (h * dx) / dd;
      } else { cx = px + (m.i ?? 0); cy = py + (m.j ?? 0); }
      const r = Math.hypot(px - cx, py - cy);
      let a0 = Math.atan2(py - cy, px - cx), a1 = Math.atan2(m.y - cy, m.x - cx);
      if (m.g === 2) { if (a1 >= a0) a1 -= 2 * Math.PI; } else if (a1 <= a0) a1 += 2 * Math.PI;
      const n = Math.max(4, Math.ceil((Math.abs(a1 - a0) * r) / 0.5));
      for (let k = 1; k <= n; k++) { const a = a0 + ((a1 - a0) * k) / n; const q: P = [cx + r * Math.cos(a), cy + r * Math.sin(a)]; cur.push(q); ext(q); }
    } else { cur.push([m.x, m.y]); ext([m.x, m.y]); }
    px = m.x; py = m.y;
  }
  return { paths: paths.filter((p) => p.length > 1), travel, bounds: b, lines: rows.length, mode };
}
