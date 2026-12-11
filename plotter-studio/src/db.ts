import Dexie, { type Table } from 'dexie';
import type { Obj } from './lib/objects';
import type { MachineProfile, PenProfile, Stats, GenOptions } from './lib/gcode';

export interface ProjectRec {
  id: string; name: string; createdAt: number; updatedAt: number;
  paper: string; orientation: 'portrait' | 'landscape'; customW?: number; customH?: number;
  objects: Obj[]; gen: GenOptions; machineId: string; thumb?: string; favorite?: boolean;
}
export interface JobRec {
  id: string; projectId?: string; name: string; createdAt: number; gcode: string; stats: Stats;
  thumb?: string; status: 'hazır' | 'gönderildi' | 'tamamlandı' | 'durduruldu' | 'indirildi' | 'kopyalandı' | 'hata';
  method: string; actualSec?: number; penIds: string[]; notes?: string; rating?: number; machineName?: string;
}
export interface AssetRec { id: string; kind: 'image' | 'svg' | 'gcode' | 'font'; name: string; data: unknown; createdAt: number }
export interface KV { key: string; value: unknown }

class PlotterDB extends Dexie {
  projects!: Table<ProjectRec, string>;
  jobs!: Table<JobRec, string>;
  pens!: Table<PenProfile, string>;
  machines!: Table<MachineProfile, string>;
  assets!: Table<AssetRec, string>;
  kv!: Table<KV, string>;
  constructor() {
    super('plotter-studio');
    this.version(1).stores({
      projects: 'id, updatedAt, name',
      jobs: 'id, createdAt, projectId, status',
      pens: 'id, name',
      machines: 'id, name',
      assets: 'id, kind, createdAt',
      kv: 'key',
    });
  }
}
export const db = new PlotterDB();

export async function exportBackup(): Promise<Blob> {
  const data = {
    app: 'plotter-studio', version: 1, exportedAt: new Date().toISOString(),
    projects: await db.projects.toArray(), jobs: await db.jobs.toArray(), pens: await db.pens.toArray(),
    machines: await db.machines.toArray(),
    assets: (await db.assets.toArray()).map((a) => (a.data instanceof ArrayBuffer ? { ...a, data: { __b64: bufToB64(a.data) } } : a)),
    kv: await db.kv.toArray(),
  };
  return new Blob([JSON.stringify(data)], { type: 'application/json' });
}
export async function importBackup(text: string) {
  const d = JSON.parse(text);
  if (d.app !== 'plotter-studio') throw new Error('Bu dosya bir Plotter Studio yedeği değil');
  await db.transaction('rw', [db.projects, db.jobs, db.pens, db.machines, db.assets, db.kv], async () => {
    await db.projects.bulkPut(d.projects ?? []);
    await db.jobs.bulkPut(d.jobs ?? []);
    await db.pens.bulkPut(d.pens ?? []);
    await db.machines.bulkPut(d.machines ?? []);
    await db.assets.bulkPut((d.assets ?? []).map((a: AssetRec) => (a.data && typeof a.data === 'object' && '__b64' in (a.data as object) ? { ...a, data: b64ToBuf((a.data as { __b64: string }).__b64) } : a)));
    await db.kv.bulkPut(d.kv ?? []);
  });
}
function bufToB64(b: ArrayBuffer) { let s = ''; const u = new Uint8Array(b); for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000)); return btoa(s); }
function b64ToBuf(s: string) { const bin = atob(s); const u = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i); return u.buffer; }
