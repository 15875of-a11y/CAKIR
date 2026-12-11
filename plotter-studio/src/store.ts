import { create } from 'zustand';
import { db, type ProjectRec, type JobRec } from './db';
import { defaultMachine, defaultGen, type MachineProfile, type PenProfile, type GenResult } from './lib/gcode';
import type { Obj } from './lib/objects';
import { assets, ttfFonts, worldPaths } from './lib/objects';
import { uid } from './lib/geom';
import { preloadImage } from './lib/raster';
import * as opentype from 'opentype.js';
import type { MachineStatus, Conn, Streamer } from './lib/machine';

export const PAPERS: Record<string, [number, number]> = { A3: [297, 420], A4: [210, 297], A5: [148, 210], A6: [105, 148], Letter: [215.9, 279.4], Kare: [200, 200], Özel: [210, 297] };

export function paperSize(p: Pick<ProjectRec, 'paper' | 'orientation' | 'customW' | 'customH'>): [number, number] {
  let [w, h] = p.paper === 'Özel' ? [p.customW ?? 210, p.customH ?? 297] : PAPERS[p.paper] ?? PAPERS.A4;
  if (p.paper !== 'Özel' && p.orientation === 'landscape') [w, h] = [h, w];
  return [w, h];
}

export type Page = 'studio' | 'gcode' | 'machine' | 'history' | 'pens' | 'settings' | 'guide';

export const defaultPens: PenProfile[] = [
  { id: 'pen-black', name: 'Siyah Fineliner 0.4', color: '#111827', width: 0.4, type: 'fineliner', drawFeed: 3000, lifeMeters: 300, usedMeters: 0, notes: 'Genel amaçlı yazı ve çizim.' },
  { id: 'pen-blue', name: 'Mavi Tükenmez', color: '#1d4ed8', width: 0.5, type: 'ballpoint', drawFeed: 2000, lifeMeters: 1500, usedMeters: 0, notes: 'Tükenmez kalem biraz daha yavaş ve bastırarak daha iyi yazar.' },
  { id: 'pen-red', name: 'Kırmızı Jel 0.7', color: '#dc2626', width: 0.7, type: 'gel', drawFeed: 1500, lifeMeters: 400, usedMeters: 0, notes: 'Jel kalemde hızlı gidince mürekkep atlar.' },
];

export interface Toast { id: string; kind: 'ok' | 'err' | 'info'; text: string }
export interface LogLine { t: number; dir: 'in' | 'out' | 'sys'; text: string }

export interface JobState { name: string; jobId: string; total: number; acked: number; startedAt: number; paused: boolean; mode: 'stream' | 'upload'; estSec: number; done?: boolean }

interface State {
  ready: boolean;
  page: Page; setPage: (p: Page) => void;
  project: ProjectRec;
  selectedId: string | null; select: (id: string | null) => void;
  past: Obj[][]; future: Obj[][];
  pens: PenProfile[]; machines: MachineProfile[]; machineId: string; activePenId: string;
  prefs: { realistic: boolean; showTravel: boolean; showGrid: boolean; showBed: boolean; snap: boolean; theme: 'dark' | 'light' };
  result: GenResult | null; computing: boolean; dirtyGen: number;
  toasts: Toast[];
  conn: Conn | null; connKind: string; status: MachineStatus | null; log: LogLine[]; job: JobState | null; streamer: Streamer | null;
  // actions
  toast: (text: string, kind?: Toast['kind']) => void;
  setProject: (p: Partial<ProjectRec>) => void;
  setObjects: (fn: (o: Obj[]) => Obj[], commit?: boolean) => void;
  updateObj: (id: string, patch: Partial<Obj>, commit?: boolean) => void;
  addObj: (o: Obj) => void;
  removeObj: (id: string) => void;
  commit: () => void;
  undo: () => void; redo: () => void;
  machine: () => MachineProfile;
  saveMachine: (m: MachineProfile) => Promise<void>;
  savePen: (p: PenProfile) => Promise<void>;
  deletePen: (id: string) => Promise<void>;
  setPrefs: (p: Partial<State['prefs']>) => void;
  newProject: () => void;
  openProject: (id: string) => Promise<void>;
  saveProject: (thumb?: string) => Promise<void>;
  addLog: (text: string, dir: LogLine['dir']) => void;
  set: (p: Partial<State>) => void;
}

const blankProject = (): ProjectRec => ({
  id: uid(), name: 'Yeni çizim', createdAt: Date.now(), updatedAt: Date.now(), paper: 'A4', orientation: 'portrait',
  objects: [], gen: { ...defaultGen }, machineId: 'default',
});

let commitBase: Obj[] | null = null;

export const useStore = create<State>((set, get) => ({
  ready: false,
  page: 'studio', setPage: (page) => set({ page }),
  project: blankProject(),
  selectedId: null, select: (id) => set({ selectedId: id }),
  past: [], future: [],
  pens: defaultPens, machines: [defaultMachine], machineId: 'default', activePenId: 'pen-black',
  prefs: { realistic: true, showTravel: false, showGrid: true, showBed: true, snap: true, theme: 'dark' },
  result: null, computing: false, dirtyGen: 0,
  toasts: [],
  conn: null, connKind: 'wifi', status: null, log: [], job: null, streamer: null,
  toast: (text, kind = 'info') => {
    const id = uid();
    set((s) => ({ toasts: [...s.toasts, { id, kind, text }] }));
    setTimeout(() => set((s) => ({ toasts: s.toasts.filter((t) => t.id !== id) })), kind === 'err' ? 6000 : 3200);
  },
  setProject: (p) => set((s) => ({ project: { ...s.project, ...p, updatedAt: Date.now() } })),
  setObjects: (fn, commit = true) => {
    const s = get();
    if (commit) set({ past: [...s.past.slice(-80), s.project.objects], future: [] });
    else if (!commitBase) commitBase = s.project.objects;
    set({ project: { ...s.project, objects: fn(s.project.objects), updatedAt: Date.now() } });
  },
  updateObj: (id, patch, commit = true) => get().setObjects((os) => os.map((o) => (o.id === id ? ({ ...o, ...patch } as Obj) : o)), commit),
  addObj: (o) => { get().setObjects((os) => [...os, o]); set({ selectedId: o.id }); },
  removeObj: (id) => { get().setObjects((os) => os.filter((o) => o.id !== id)); if (get().selectedId === id) set({ selectedId: null }); },
  commit: () => { if (commitBase) { const b = commitBase; commitBase = null; set((s) => ({ past: [...s.past.slice(-80), b], future: [] })); } },
  undo: () => { const s = get(); if (!s.past.length) return; const prev = s.past[s.past.length - 1]; set({ past: s.past.slice(0, -1), future: [s.project.objects, ...s.future], project: { ...s.project, objects: prev } }); },
  redo: () => { const s = get(); if (!s.future.length) return; const nx = s.future[0]; set({ future: s.future.slice(1), past: [...s.past, s.project.objects], project: { ...s.project, objects: nx } }); },
  machine: () => { const s = get(); return s.machines.find((m) => m.id === s.machineId) ?? s.machines[0] ?? defaultMachine; },
  saveMachine: async (m) => { await db.machines.put(m); set((s) => ({ machines: s.machines.some((x) => x.id === m.id) ? s.machines.map((x) => (x.id === m.id ? m : x)) : [...s.machines, m] })); },
  savePen: async (p) => { await db.pens.put(p); set((s) => ({ pens: s.pens.some((x) => x.id === p.id) ? s.pens.map((x) => (x.id === p.id ? p : x)) : [...s.pens, p] })); },
  deletePen: async (id) => { await db.pens.delete(id); set((s) => ({ pens: s.pens.filter((p) => p.id !== id) })); },
  setPrefs: (p) => { const prefs = { ...get().prefs, ...p }; set({ prefs }); db.kv.put({ key: 'prefs', value: prefs }); },
  newProject: () => { const p = blankProject(); p.machineId = get().machineId; set({ project: p, selectedId: null, past: [], future: [], result: null }); },
  openProject: async (id) => {
    const p = await db.projects.get(id);
    if (!p) return;
    await loadAssetsFor(p.objects);
    set({ project: p, selectedId: null, past: [], future: [], page: 'studio', machineId: get().machines.some((m) => m.id === p.machineId) ? p.machineId : get().machineId });
    db.kv.put({ key: 'lastProject', value: id });
  },
  saveProject: async (thumb) => {
    const p = { ...get().project, updatedAt: Date.now(), machineId: get().machineId, ...(thumb ? { thumb } : {}) };
    await db.projects.put(p);
    set({ project: p });
    db.kv.put({ key: 'lastProject', value: p.id });
  },
  addLog: (text, dir) => set((s) => ({ log: [...s.log.slice(-600), { t: Date.now(), dir, text }] })),
  set: (p) => set(p),
}));

export async function loadAssetsFor(objs: Obj[]) {
  for (const o of objs) {
    if ('assetId' in o && !assets.has(o.assetId)) {
      const a = await db.assets.get(o.assetId);
      if (a) assets.set(a.id, a.data);
    }
    if (o.kind === 'image') { const src = assets.get(o.assetId) as string | undefined; if (src) await preloadImage(src).catch(() => {}); }
    if (o.kind === 'text' && o.fontType === 'ttf' && !ttfFonts.has(o.fontId)) await loadFont(o.fontId);
  }
}

export async function loadFont(id: string) {
  const a = await db.assets.get(id);
  if (a && a.kind === 'font') { try { ttfFonts.set(id, opentype.parse(a.data as ArrayBuffer)); } catch { /* */ } }
}

export async function initStore() {
  const st = useStore.getState();
  try {
    let pens = await db.pens.toArray();
    if (!pens.length) { await db.pens.bulkPut(defaultPens); pens = defaultPens; }
    let machines = await db.machines.toArray();
    if (!machines.length) {
      // served from the plotter itself (e.g. http://192.168.0.1/plotter.html)? use that address
      const servedFromDevice = location.protocol === 'http:' && !/^(localhost|127\.)/.test(location.hostname) && location.hostname !== '';
      const m0 = servedFromDevice ? { ...defaultMachine, host: location.host } : defaultMachine;
      await db.machines.put(m0); machines = [m0];
    }
    // Kalem ayarı (GRBL-Plotter ile aynı): servo yukarı 2500, orta 1500, aşağı 0; bekleme 0.6 / 0.5 sn.
    // Kayıtlı profillere bir kez uygulanır.
    if (!(await db.kv.get('penPreset2500'))) {
      machines = machines.map((x) => ({ ...x, penMode: 'm3' as const, m3Up: 'M3 S2500', m3Mid: 'M3 S1500', m3Down: 'M3 S0', penUpDelay: 0.6, penDownDelay: 0.5 }));
      await db.machines.bulkPut(machines);
      await db.kv.put({ key: 'penPreset2500', value: true });
    }
    const prefs = (await db.kv.get('prefs'))?.value as State['prefs'] | undefined;
    const mid = ((await db.kv.get('machineId'))?.value as string) ?? machines[0].id;
    const penId = ((await db.kv.get('activePenId'))?.value as string) ?? pens[0].id;
    const connKind = ((await db.kv.get('connKind'))?.value as string) ?? 'wifi';
    // fonts list
    const fonts = await db.assets.where('kind').equals('font').toArray();
    for (const f of fonts) { try { ttfFonts.set(f.id, opentype.parse(f.data as ArrayBuffer)); } catch { /* */ } }
    useStore.setState({ pens, machines, machineId: machines.some((m) => m.id === mid) ? mid : machines[0].id, activePenId: pens.some((p) => p.id === penId) ? penId : pens[0].id, connKind, ...(prefs ? { prefs: { ...st.prefs, ...prefs } } : {}) });
    const last = (await db.kv.get('lastProject'))?.value as string | undefined;
    if (last) await useStore.getState().openProject(last);
    else if (!(await db.projects.count())) seedDemo();
  } catch (e) {
    console.error(e);
    st.toast('Veritabanı açılamadı: ' + (e as Error).message, 'err');
  }
  useStore.setState({ ready: true, page: 'studio' });
}

function seedDemo() {
  const s = useStore.getState();
  const id = uid();
  s.setObjects(() => [
    { id, kind: 'text', name: 'Başlık', x: 30, y: 40, scale: 1, rotation: 0, visible: true, locked: false, penId: s.activePenId,
      text: 'Merhaba Dünya!\nÇizim makinem hazır.', fontType: 'stroke', fontId: 'hershey_script_1', size: 12, letterSpacing: 0.3, lineHeight: 1.7, align: 'center', italic: 0, weight: 1, fill: false, fillDensity: 40, fillAngle: 45, outline: true } as Obj,
    { id: uid(), kind: 'shape', name: 'Yıldız', shape: 'star', x: 70, y: 120, w: 70, h: 70, sides: 5, turns: 6, radius: 0, scale: 1, rotation: 0, visible: true, locked: false, penId: s.activePenId, fill: true, fillDensity: 30, fillAngle: 45, outline: true } as Obj,
  ], false);
  useStore.setState({ past: [], future: [] });
}

export function buildGroups(objs: Obj[], pens: PenProfile[]) {
  const map = new Map<string, { penId: string; color: string; name: string; paths: ReturnType<typeof worldPaths> }>();
  for (const o of objs) {
    if (!o.visible) continue;
    const pen = pens.find((p) => p.id === o.penId) ?? pens[0];
    const key = pen?.id ?? 'none';
    if (!map.has(key)) map.set(key, { penId: key, color: pen?.color ?? '#111', name: pen?.name ?? 'Kalem', paths: [] });
    map.get(key)!.paths.push(...worldPaths(o, pen?.width ?? 0.5));
  }
  return [...map.values()];
}

export async function recordJob(j: Omit<JobRec, 'id' | 'createdAt'>): Promise<string> {
  const id = uid();
  await db.jobs.put({ ...j, id, createdAt: Date.now() });
  return id;
}
