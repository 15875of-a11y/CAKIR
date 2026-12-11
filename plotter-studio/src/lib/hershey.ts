import raw from '../fonts/hershey.json';
import type { Path } from './geom';

type Stroke = number[]; // flat x,y pairs, font units, y-up, baseline 0
type Glyph = { adv: number; strokes: Stroke[] };
export interface StrokeFont { id: string; name: string; license: string; glyphs: Map<string, Glyph>; cap: number; xh: number }

const fonts = new Map<string, StrokeFont>();

const ys = (s: Stroke[]) => s.flatMap((st) => st.filter((_, i) => i % 2 === 1));
const xsOf = (s: Stroke[]) => s.flatMap((st) => st.filter((_, i) => i % 2 === 0));
const shift = (s: Stroke[], dx: number, dy: number): Stroke[] => s.map((st) => st.map((v, i) => (i % 2 ? v + dy : v + dx)));
const minOf = (a: number[]) => a.reduce((m, v) => Math.min(m, v), Infinity);
const maxOf = (a: number[]) => a.reduce((m, v) => Math.max(m, v), -Infinity);
const key = (s: Stroke) => s.join(',');

/** Extra strokes in `withMark` that are not in `base` (e.g. dots of ö vs o). */
function diff(withMark?: Glyph, base?: Glyph): Stroke[] | null {
  if (!withMark || !base) return null;
  const set = new Set(base.strokes.map(key));
  const baseIsSubset = base.strokes.every((s) => withMark.strokes.some((w) => key(w) === key(s)));
  if (!baseIsSubset) return null;
  const extra = withMark.strokes.filter((s) => !set.has(key(s)));
  return extra.length ? extra : null;
}

function addTurkish(g: Map<string, Glyph>, cap: number, xh: number) {
  const unit = cap / 21; // Hershey-ish unit
  const centerX = (gl: Glyph) => { const xs = xsOf(gl.strokes); return xs.length ? (minOf(xs) + maxOf(xs)) / 2 : gl.adv / 2; };
  const i = g.get('i'), I = g.get('I');
  // dot strokes of i
  let dot: Stroke[] | null = null;
  if (i) {
    const d = i.strokes.filter((s) => minOf(s.filter((_, k) => k % 2)) > xh * 1.05);
    const body = i.strokes.filter((s) => !d.includes(s));
    if (d.length && body.length) { dot = d; if (!g.has('ı')) g.set('ı', { adv: i.adv, strokes: body }); }
  }
  if (!dot) {
    const r = unit * 0.8, cy = xh + unit * 3;
    dot = [circle(0, cy, r)];
  }
  if (I && !g.has('İ')) {
    const dx = centerX(I) - (minOf(xsOf(dot)) + maxOf(xsOf(dot))) / 2;
    const gap = minOf(ys(dot)) - xh;
    g.set('İ', { adv: I.adv, strokes: [...I.strokes, ...shift(dot, dx, cap + gap - minOf(ys(dot)))] });
  }
  if (!g.has('ı') && i) g.set('ı', i);
  // cedilla
  const ced = diff(g.get('ç'), g.get('c')) ?? diff(g.get('Ç'), g.get('C'));
  const cedFallback = (): Stroke[] => [[0, 0, 0, -unit * 2, unit * 2, -unit * 3, unit * 1.2, -unit * 5, -unit * 1.5, -unit * 5.5]];
  const cedilla = ced ?? cedFallback();
  const cedX = (() => { const top = cedilla.flat().length ? cedilla.reduce((best, s) => { for (let k = 0; k < s.length; k += 2) if (s[k + 1] > best[1]) best = [s[k], s[k + 1]]; return best; }, [0, -Infinity]) : [0, 0]; return top[0]; })();
  const addCed = (target: string, baseCh: string) => {
    const b = g.get(baseCh); if (!b || g.has(target)) return;
    const bs = b.strokes;
    // anchor at bottom-center of the base glyph
    const pts: [number, number][] = [];
    for (const s of bs) for (let k = 0; k < s.length; k += 2) pts.push([s[k], s[k + 1]]);
    const low = pts.filter((p) => p[1] < unit * 2);
    const ax = low.length ? (minOf(low.map((p) => p[0])) + maxOf(low.map((p) => p[0]))) / 2 : centerX(b);
    g.set(target, { adv: b.adv, strokes: [...bs, ...shift(cedilla, ax - cedX, 0)] });
  };
  addCed('ş', 's'); addCed('Ş', 'S');
  // breve
  const breve = (w: number, h: number): Stroke => {
    const out: number[] = [];
    for (let k = 0; k <= 8; k++) { const t = k / 8; out.push(-w / 2 + w * t, h - h * Math.sin(Math.PI * t)); }
    return out;
  };
  const addBreve = (target: string, baseCh: string, top: number) => {
    const b = g.get(baseCh); if (!b || g.has(target)) return;
    const w = unit * 6, h = unit * 2.5;
    g.set(target, { adv: b.adv, strokes: [...b.strokes, ...shift([breve(w, h)], centerX(b), top + unit * 2)] });
  };
  addBreve('ğ', 'g', xh); addBreve('Ğ', 'G', cap);
}

function circle(cx: number, cy: number, r: number): Stroke {
  const out: number[] = [];
  for (let k = 0; k <= 10; k++) { const a = (k / 10) * Math.PI * 2; out.push(cx + r * Math.cos(a), cy + r * Math.sin(a)); }
  return out;
}

function load() {
  if (fonts.size) return;
  for (const f of raw as unknown as { id: string; name: string; license: string; glyphs: Record<string, [number, Stroke[]]> }[]) {
    const glyphs = new Map<string, Glyph>();
    for (const [ch, [adv, strokes]] of Object.entries(f.glyphs)) glyphs.set(ch, { adv, strokes });
    const H = glyphs.get('H'), x = glyphs.get('x');
    const cap = H ? maxOf(ys(H.strokes)) : 660;
    const xh = x ? maxOf(ys(x.strokes)) : cap * 0.66;
    addTurkish(glyphs, cap, xh);
    fonts.set(f.id, { id: f.id, name: f.name.replace('EMS ', '').replace('Hershey ', 'Hershey '), license: f.license || 'Public domain (Hershey)', glyphs, cap, xh });
  }
}

export function strokeFonts(): StrokeFont[] { load(); return [...fonts.values()]; }
export function getStrokeFont(id: string): StrokeFont { load(); return fonts.get(id) ?? fonts.values().next().value!; }

export interface TextLayoutOpts {
  text: string; fontId: string; size: number; // cap height in mm
  letterSpacing: number; // in mm
  lineHeight: number; // multiple of size
  align: 'left' | 'center' | 'right';
  italic?: number; // slant degrees
  jitter?: number; // 0..100 handwriting naturalness
  wrap?: number;   // max line width in mm (0 = off)
  seed?: number;
}

/** Returns paths in mm (y down) and the frame size. */
export function layoutStrokeText(o: TextLayoutOpts): { paths: Path[]; w: number; h: number } {
  const f = getStrokeFont(o.fontId);
  const k = o.size / f.cap;
  const lh = o.size * o.lineHeight;
  const slant = Math.tan(((o.italic ?? 0) * Math.PI) / 180);
  const glyphOf = (ch: string) => f.glyphs.get(ch) ?? f.glyphs.get(ch.normalize('NFD')[0]) ?? f.glyphs.get('?');
  const adv = (ch: string) => { const g = glyphOf(ch); return (g ? g.adv * k : o.size * 0.5) + o.letterSpacing; };
  // word wrap
  let lines: string[] = [];
  for (const para of o.text.split('\n')) {
    if (!o.wrap || o.wrap <= 0) { lines.push(para); continue; }
    let cur = '', cw = 0;
    for (const word of para.split(/(\s+)/)) {
      const ww = [...word].reduce((a, c) => a + adv(c), 0);
      if (cur && cw + ww > o.wrap && word.trim()) { lines.push(cur.trimEnd()); cur = word.trimStart(); cw = [...cur].reduce((a, c) => a + adv(c), 0); }
      else { cur += word; cw += ww; }
    }
    lines.push(cur);
  }
  if (!lines.length) lines = [''];
  const J = (o.jitter ?? 0) / 100;
  let seed = (o.seed ?? 7) * 9301 + 49297;
  const rnd = () => { seed = (seed * 9301 + 49297) % 233280; return seed / 233280 - 0.5; };
  const lineData = lines.map((line, li) => {
    let x = 0;
    const strokes: Path[] = [];
    const wob = J ? rnd() * J * o.size * 0.08 : 0;
    for (const ch of line) {
      const g = glyphOf(ch);
      if (!g) { x += o.size * 0.5 + o.letterSpacing; continue; }
      const dy = J ? rnd() * J * o.size * 0.12 + wob : 0;
      const sc = J ? 1 + rnd() * J * 0.12 : 1;
      const rot = J ? rnd() * J * 0.12 : 0;
      const cr = Math.cos(rot), sr = Math.sin(rot);
      const cx = (g.adv * k) / 2;
      for (const st of g.strokes) {
        const p: Path = [];
        for (let i = 0; i < st.length; i += 2) {
          let gx = st[i] * k * sc - cx, gy = -st[i + 1] * k * sc;
          if (rot) { const tx = gx * cr - gy * sr; gy = gx * sr + gy * cr; gx = tx; }
          p.push([x + cx + gx - gy * slant, gy + dy]);
        }
        strokes.push(p);
      }
      x += g.adv * k + o.letterSpacing + (J ? rnd() * J * o.size * 0.1 : 0);
    }
    void li;
    return { strokes, width: Math.max(0, x - o.letterSpacing) };
  });
  const w = Math.max(1, ...lineData.map((l) => l.width));
  const paths: Path[] = [];
  lineData.forEach((l, i) => {
    const dx = o.align === 'center' ? (w - l.width) / 2 : o.align === 'right' ? w - l.width : 0;
    const baseY = i * lh + o.size * 1.25;
    for (const p of l.strokes) paths.push(p.map(([x, y]) => [x + dx, y + baseY]));
  });
  const h = Math.max(o.size * 1.6, (lines.length - 1) * lh + o.size * 1.6);
  return { paths, w, h };
}
