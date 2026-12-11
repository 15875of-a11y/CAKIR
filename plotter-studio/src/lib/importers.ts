import { useStore, paperSize } from '../store';
import { db } from '../db';
import { assets, ttfFonts, type Obj, type GcodeAsset, type SvgAsset } from './objects';
import { uid } from './geom';
import { preloadImage, sampleGray, defaultImageParams } from './raster';
import { importSvg } from './outline';
import { parseGcode, machineToPaper } from './gcode';
import { pickFile } from '../components/ui';
import * as opentype from 'opentype.js';

const base = () => { const s = useStore.getState(); return { visible: true, locked: false, penId: s.activePenId, rotation: 0, scale: 1 }; };
const readAs = (f: File, how: 'url' | 'text' | 'buf') => new Promise<string | ArrayBuffer>((res, rej) => {
  const r = new FileReader(); r.onload = () => res(r.result!); r.onerror = () => rej(r.error);
  if (how === 'url') r.readAsDataURL(f); else if (how === 'text') r.readAsText(f); else r.readAsArrayBuffer(f);
});
const err = (e: unknown) => useStore.getState().toast((e as Error).message || String(e), 'err');

export function addText(text = 'Merhaba') {
  const s = useStore.getState();
  const [pw, ph] = paperSize(s.project);
  const o: Obj = { ...base(), id: uid(), kind: 'text', name: 'Yazı', text, fontType: 'stroke', fontId: 'hershey_sans_1', size: 10, letterSpacing: 0.4, lineHeight: 1.6, align: 'left', italic: 0, weight: 1, fill: false, fillDensity: 60, fillAngle: 45, outline: true, x: pw * 0.15, y: ph * 0.2 };
  s.addObj(o);
}

/**
 * ÇAKIR (YKS ajandası) bağlantısı: `#cakir=<base64url JSON>` ile gelen metni yeni bir
 * çizimde el yazısı ayarlarıyla açar. JSON: { name, text, size?, jitter? }.
 */
export function importFromCakirHash(): boolean {
  const m = /[#&]cakir=([^&]+)/.exec(location.hash);
  if (!m) return false;
  try {
    const b64 = m[1].replace(/-/g, '+').replace(/_/g, '/');
    const bytes = Uint8Array.from(atob(b64 + '='.repeat((4 - (b64.length % 4)) % 4)), (c) => c.charCodeAt(0));
    const job = JSON.parse(new TextDecoder().decode(bytes)) as { name?: string; text?: string; size?: number; jitter?: number };
    const text = (job.text ?? '').slice(0, 20000);
    if (!text.trim()) return false;
    const s = useStore.getState();
    s.newProject();
    useStore.setState((st) => ({ project: { ...st.project, name: job.name || 'ÇAKIR ödevi' }, page: 'studio' }));
    const [pw, ph] = paperSize(useStore.getState().project);
    const o: Obj = {
      ...base(), id: uid(), kind: 'text', name: job.name || 'ÇAKIR', text, fontType: 'stroke', fontId: 'hershey_script_1',
      size: job.size ?? 6, letterSpacing: 0.3, lineHeight: 1.7, align: 'left', italic: 0, weight: 1, fill: false,
      fillDensity: 60, fillAngle: 45, outline: true, jitter: job.jitter ?? 30, wrap: Math.round(pw * 0.76), seed: 7,
      x: pw * 0.12, y: ph * 0.08,
    };
    useStore.getState().addObj(o);
    s.toast('ÇAKIR\'dan metin geldi: yazı tipini ve boyutu kontrol et, sonra çiz', 'ok');
    return true;
  } catch (e) {
    err(e);
    return false;
  } finally {
    history.replaceState(null, '', location.pathname + location.search);
  }
}

export function addShape(shape: Extract<Obj, { kind: 'shape' }>['shape']) {
  const s = useStore.getState();
  const [pw, ph] = paperSize(s.project);
  const w = shape === 'line' || shape === 'wave' ? 100 : 60, h = shape === 'line' ? 4 : shape === 'wave' ? 20 : 60;
  const names: Record<string, string> = { rect: 'Dikdörtgen', ellipse: 'Elips', polygon: 'Çokgen', star: 'Yıldız', heart: 'Kalp', spiral: 'Spiral', line: 'Çizgi', grid: 'Izgara', wave: 'Dalga', flower: 'Çiçek' };
  s.addObj({ ...base(), id: uid(), kind: 'shape', name: names[shape], shape, w, h, sides: shape === 'star' ? 5 : shape === 'grid' ? 8 : 6, turns: 6, radius: 0, fill: false, fillDensity: 40, fillAngle: 45, outline: true, x: (pw - w) / 2, y: (ph - h) / 2 });
}

export async function addImageFile(f?: File | null) {
  try {
    f = f ?? (await pickFile('image/png,image/jpeg,image/webp,image/gif,image/bmp'));
    if (!f) return;
    if (f.type === 'image/svg+xml' || f.name.toLowerCase().endsWith('.svg')) return addSvgFile(f);
    const url = await shrink((await readAs(f, 'url')) as string);
    const id = uid();
    await db.assets.put({ id, kind: 'image', name: f.name, data: url, createdAt: Date.now() });
    assets.set(id, url);
    const im = await preloadImage(url);
    const s = useStore.getState();
    const [pw, ph] = paperSize(s.project);
    const k = Math.min((pw - 30) / im.naturalWidth, (ph - 40) / im.naturalHeight, 140 / Math.max(im.naturalWidth, im.naturalHeight));
    const w = im.naturalWidth * k, h = im.naturalHeight * k;
    // photo detection: many mid tones -> shading mode
    const g = sampleGray(im, id, 64, 64);
    let mid = 0; for (const v of g.data) if (v > 0.18 && v < 0.82) mid++;
    const photo = mid / g.data.length > 0.35;
    s.addObj({ ...base(), id: uid(), kind: 'image', name: f.name.replace(/\.[^.]+$/, ''), assetId: id, w, h, x: (pw - w) / 2, y: (ph - h) / 2, params: { ...defaultImageParams, mode: photo ? 'shade' : 'hatch', walls: photo ? 0 : 1, density: photo ? 45 : 40 } });
    s.toast(photo ? 'Fotoğraf algılandı → “Gölgeleme” modu seçildi' : 'Görsel eklendi', 'ok');
  } catch (e) { err(e); }
}

/** Downscale very large photos so the database stays small. */
async function shrink(url: string): Promise<string> {
  const im = await preloadImage(url);
  const max = 1600;
  if (Math.max(im.naturalWidth, im.naturalHeight) <= max) return url;
  const k = max / Math.max(im.naturalWidth, im.naturalHeight);
  const c = document.createElement('canvas'); c.width = Math.round(im.naturalWidth * k); c.height = Math.round(im.naturalHeight * k);
  const ctx = c.getContext('2d')!; ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, c.width, c.height); ctx.drawImage(im, 0, 0, c.width, c.height);
  return c.toDataURL('image/jpeg', 0.9);
}

export async function addSvgFile(f?: File | null) {
  try {
    f = f ?? (await pickFile('.svg,image/svg+xml'));
    if (!f) return;
    const text = (await readAs(f, 'text')) as string;
    const r = importSvg(text);
    const id = uid();
    const a: SvgAsset = { paths: r.paths, closed: r.closedPaths, w: r.w, h: r.h };
    await db.assets.put({ id, kind: 'svg', name: f.name, data: a, createdAt: Date.now() });
    assets.set(id, a);
    const s = useStore.getState();
    const [pw, ph] = paperSize(s.project);
    const sc = Math.min(1, (pw - 30) / r.w, (ph - 40) / r.h);
    s.addObj({ ...base(), id: uid(), kind: 'svg', name: f.name.replace(/\.[^.]+$/, ''), assetId: id, w: r.w, h: r.h, scale: sc, fill: false, fillDensity: 50, fillAngle: 45, outline: true, x: (pw - r.w * sc) / 2, y: (ph - r.h * sc) / 2 });
    s.toast(`SVG eklendi • ${r.paths.length} yol`, 'ok');
  } catch (e) { err(e); }
}

export async function addGcodeText(text: string, name = 'G-code') {
  try {
    const parsed = parseGcode(text);
    if (!parsed.paths.length) throw new Error('G-code içinde çizim hareketi bulunamadı');
    const s = useStore.getState();
    const [pw, ph] = paperSize(s.project);
    const toP = machineToPaper(s.machine(), pw, ph);
    const pp = parsed.paths.map((p) => p.map(([x, y]) => toP(x, y)));
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (const p of pp) for (const [x, y] of p) { minX = Math.min(minX, x); minY = Math.min(minY, y); maxX = Math.max(maxX, x); maxY = Math.max(maxY, y); }
    const w = Math.max(0.1, maxX - minX), h = Math.max(0.1, maxY - minY);
    const a: GcodeAsset = { paths: pp.map((p) => p.map(([x, y]) => [x - minX, y - minY] as [number, number])), w, h, text, mode: parsed.mode };
    const id = uid();
    await db.assets.put({ id, kind: 'gcode', name, data: a, createdAt: Date.now() });
    assets.set(id, a);
    s.addObj({ ...base(), id: uid(), kind: 'gcode', name, assetId: id, w, h, x: minX, y: minY, origX: minX, origY: minY });
    s.setPage('studio');
    const out = minX < 0 || minY < 0 || maxX > pw || maxY > ph;
    s.toast(`G-code yerleştirildi • ${parsed.paths.length} çizgi • ${parsed.mode}${out ? ' • Kâğıt dışına taşıyor, sürükleyerek taşıyabilirsin' : ''}`, out ? 'info' : 'ok');
  } catch (e) { err(e); }
}

export async function addGcodeFile() {
  const f = await pickFile('.gcode,.nc,.gc,.ngc,.txt,.tap');
  if (!f) return;
  await addGcodeText((await readAs(f, 'text')) as string, f.name.replace(/\.[^.]+$/, ''));
}

export async function uploadFont(): Promise<string | null> {
  try {
    const f = await pickFile('.ttf,.otf,.woff');
    if (!f) return null;
    const buf = (await readAs(f, 'buf')) as ArrayBuffer;
    const font = opentype.parse(buf);
    const id = 'ttf-' + uid();
    await db.assets.put({ id, kind: 'font', name: font.names.fullName?.en || f.name, data: buf, createdAt: Date.now() });
    ttfFonts.set(id, font);
    useStore.getState().toast('Font eklendi: ' + (font.names.fullName?.en || f.name), 'ok');
    return id;
  } catch (e) { err(new Error('Font okunamadı: ' + (e as Error).message)); return null; }
}

export async function fontNames(): Promise<{ id: string; name: string }[]> {
  return (await db.assets.where('kind').equals('font').toArray()).map((a) => ({ id: a.id, name: a.name }));
}

/** Handle drag & drop or paste of files / text. */
export async function handleDrop(files: FileList | File[]) {
  for (const f of Array.from(files)) {
    const n = f.name.toLowerCase();
    if (n.endsWith('.svg')) await addSvgFile(f);
    else if (/\.(gcode|nc|gc|ngc|tap)$/.test(n)) await addGcodeText((await readAs(f, 'text')) as string, f.name.replace(/\.[^.]+$/, ''));
    else if (f.type.startsWith('image/')) await addImageFile(f);
  }
}

export function makeThumb(objs: Obj[], pw: number, ph: number, size = 360): string {
  const s = useStore.getState();
  const k = size / Math.max(pw, ph);
  const c = document.createElement('canvas'); c.width = Math.round(pw * k); c.height = Math.round(ph * k);
  const ctx = c.getContext('2d')!;
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, c.width, c.height);
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  for (const o of objs) {
    if (!o.visible) continue;
    const pen = s.pens.find((p) => p.id === o.penId) ?? s.pens[0];
    ctx.strokeStyle = pen?.color ?? '#111'; ctx.lineWidth = Math.max(0.6, (pen?.width ?? 0.4) * k);
    ctx.beginPath();
    for (const p of worldPathsCached(o, pen?.width ?? 0.5)) { ctx.moveTo(p[0][0] * k, p[0][1] * k); for (let i = 1; i < p.length; i++) ctx.lineTo(p[i][0] * k, p[i][1] * k); }
    ctx.stroke();
  }
  return c.toDataURL('image/png');
}
import { worldPaths as worldPathsCached } from './objects';
