import { useStore, recordJob, paperSize } from '../store';
import { db } from '../db';
import { WifiConn, SerialConn, DemoConn, Streamer, type ConnKind } from './machine';
import type { GenResult, MachineProfile } from './gcode';
import { paperToMachine } from './gcode';
import { pathLength } from './geom';

const S = () => useStore.getState();

export async function connect(kind: ConnKind) {
  const st = S();
  if (st.conn) await disconnect();
  const m = st.machine();
  const ev = {
    line: (text: string, dir: 'in' | 'out' | 'sys') => S().addLog(text, dir),
    status: (s: import('./machine').MachineStatus) => useStore.setState({ status: s }),
    close: (reason?: string) => { useStore.setState({ conn: null, status: null }); S().toast(reason ?? 'Bağlantı kapandı', 'info'); },
  };
  const c = kind === 'wifi' ? new WifiConn(ev, m.host, m.wsPort, ((await db.kv.get('cmdVia'))?.value as 'http' | 'ws') ?? 'http') : kind === 'serial' ? new SerialConn(ev, ((await db.kv.get('baud'))?.value as number) ?? 115200) : new DemoConn(ev);
  try {
    await c.open();
    useStore.setState({ conn: c, connKind: kind });
    db.kv.put({ key: 'connKind', value: kind });
    S().toast(kind === 'demo' ? 'Demo makineye bağlanıldı' : 'Makineye bağlanıldı', 'ok');
  } catch (e) {
    S().addLog((e as Error).message, 'sys');
    S().toast((e as Error).message, 'err');
    throw e;
  }
}

export async function disconnect() {
  const c = S().conn;
  if (!c) return;
  await c.close();
  useStore.setState({ conn: null, status: null });
}

export async function cmd(line: string) {
  const c = S().conn;
  if (!c) { S().toast('Önce makineye bağlan', 'err'); return; }
  if (S().streamer?.running && !/^[?!~\x18]$/.test(line)) { S().toast('Çizim sürerken komut gönderilemez', 'err'); return; }
  if (/^[?!~\x18]$/.test(line)) await c.realtime(line);
  else await c.send(line);
}

/** Jog cancel (GRBL 1.1 / FluidNC realtime 0x85): stops a held jog at once. */
export async function jogCancel() { const c = S().conn; if (c) await c.realtime('\x85').catch(() => {}); }
export async function jogStep(dx: number, dy: number, feed: number) {
  const c = S().conn; if (!c || S().streamer?.running) return;
  await c.send(`$J=G91 G21 X${dx.toFixed(3)} Y${dy.toFixed(3)} F${Math.round(feed)}`);
}

export function penUpCmd(m: MachineProfile) { return m.penMode === 'z' ? `G0 Z${m.zUp}` : m.penMode === 'm3' ? m.m3Up : m.customUp.split('\n')[0]; }
const sOf = (c: string, d: number) => { const r = /S\s*(-?[\d.]+)/i.exec(c); return r ? parseFloat(r[1]) : d; };
export function penMidZ(m: MachineProfile) { return m.zMid ?? Math.round(((m.zUp + m.zDown) / 2) * 100) / 100; }
export function penMidS(m: MachineProfile) { return m.m3Mid ? sOf(m.m3Mid, 0) : Math.round((sOf(m.m3Up, 0) + sOf(m.m3Down, 1000)) / 2); }
/** Orta konum: kalem kâğıda değmez ama tam yukarıda da değil (kalem takma, bekleme). */
export function penMidCmd(m: MachineProfile) { return m.penMode === 'm3' ? `M3 S${penMidS(m)}` : `G0 Z${penMidZ(m)}`; }
export function penDownCmd(m: MachineProfile) { return m.penMode === 'z' ? `G1 Z${m.zDown} F${m.zFeed}` : m.penMode === 'm3' ? m.m3Down : m.customDown.split('\n')[0]; }

/** Frame tour around the design bounding box (pen up). */
export function frameGcode(minX: number, minY: number, maxX: number, maxY: number): string {
  const s = S(); const m = s.machine(); const [pw, ph] = paperSize(s.project);
  const toM = paperToMachine(m, pw, ph);
  const pts = [[minX, minY], [maxX, minY], [maxX, maxY], [minX, maxY], [minX, minY]].map(([x, y]) => toM(x, y));
  return ['G21 G90', penUpCmd(m), ...pts.map(([x, y]) => `G1 X${x.toFixed(2)} Y${y.toFixed(2)} F${m.travelFeed}`), 'G0 X0 Y0'].join('\n');
}

export async function runSmall(gcode: string) {
  const c = S().conn;
  if (!c) { S().toast('Önce makineye bağlan', 'err'); return; }
  for (const l of gcode.split('\n')) if (l.trim()) await c.send(l.trim());
}

let finishWatch: number | null = null;

export async function startJob(res: GenResult, name: string, mode: 'stream' | 'upload') {
  const st = S();
  const c = st.conn;
  if (!c) throw new Error('Makine bağlı değil');
  const penIds = [...new Set(st.project.objects.filter((o) => o.visible).map((o) => o.penId))];
  const jobId = await recordJob({ projectId: st.project.id, name, gcode: res.gcode, stats: res.stats, thumb: st.project.thumb, status: 'gönderildi', method: mode === 'upload' ? 'Wi-Fi: yükle & çalıştır' : c.kind === 'serial' ? 'USB akış' : c.kind === 'demo' ? 'Demo' : 'Wi-Fi akış', penIds, machineName: st.machine().name });
  const started = Date.now();
  const finish = async (ok: boolean) => {
    const sec = (Date.now() - started) / 1000;
    await db.jobs.update(jobId, { status: ok ? 'tamamlandı' : 'durduruldu', actualSec: sec });
    if (ok) await addPenUsage(res);
    useStore.setState((s) => ({ job: s.job ? { ...s.job, done: true } : null, streamer: null }));
    S().toast(ok ? `Çizim tamamlandı • ${Math.round(sec / 60)} dk` : 'Çizim durduruldu', ok ? 'ok' : 'info');
    if (ok && 'Notification' in window && Notification.permission === 'granted') new Notification('Plotter Studio', { body: `“${name}” çizimi tamamlandı.` });
  };
  if (mode === 'upload' && c instanceof WifiConn) {
    const m = st.machine();
    const fname = name.replace(/[^a-zA-Z0-9_-]+/g, '_').slice(0, 24) + '.gcode';
    S().addLog(`Dosya yükleniyor: /${fname} (${(res.gcode.length / 1024).toFixed(1)} KB)`, 'sys');
    await c.upload(fname, res.gcode, m.fsTarget);
    await new Promise((r) => setTimeout(r, 600));
    await c.send(`${m.fsTarget === 'sd' ? '$SD/Run' : '$LocalFS/Run'}=/${fname}`);
    useStore.setState({ job: { name, jobId, total: 100, acked: 0, startedAt: Date.now(), paused: false, mode: 'upload', estSec: res.stats.timeSec } });
    let seenRun = false;
    if (finishWatch) clearInterval(finishWatch);
    finishWatch = window.setInterval(() => {
      const s = S().status; const j = S().job;
      if (!j || j.done) { clearInterval(finishWatch!); return; }
      if (s?.sd) useStore.setState({ job: { ...j, acked: s.sd.pct } });
      if (s && /Run|Hold/.test(s.state)) seenRun = true;
      if (seenRun && s && s.state === 'Idle' && !s.sd) { clearInterval(finishWatch!); finish(true); }
      if (!seenRun && Date.now() - j.startedAt > 20000) { clearInterval(finishWatch!); S().toast('Makine dosyayı çalıştırmadı gibi görünüyor. Konsolu kontrol et veya “Canlı akış” yöntemini dene.', 'err'); useStore.setState({ job: { ...j, done: true } }); db.jobs.update(jobId, { status: 'hata' }); }
    }, 700);
    return;
  }
  const sm = new Streamer(c, res.gcode, c.kind === 'serial' ? 120 : c.kind === 'demo' ? 400 : 200);
  sm.onProgress = (a, t) => { const j = S().job; if (j) useStore.setState({ job: { ...j, acked: a, total: t } }); };
  sm.onDone = (ok) => finish(ok);
  useStore.setState({ streamer: sm, job: { name, jobId, total: sm.lines.length, acked: 0, startedAt: Date.now(), paused: false, mode: 'stream', estSec: res.stats.timeSec } });
  sm.start();
}

export async function pauseJob() {
  const j = S().job; const sm = S().streamer;
  if (!j) return;
  if (sm) sm.pause(); else await S().conn?.realtime('!');
  useStore.setState({ job: { ...j, paused: true } });
}
export async function resumeJob() {
  const j = S().job; const sm = S().streamer;
  if (!j) return;
  if (sm) sm.resume(); else await S().conn?.realtime('~');
  useStore.setState({ job: { ...j, paused: false } });
}
export async function stopJob() {
  const sm = S().streamer; const c = S().conn; const j = S().job;
  if (sm) await sm.stop();
  else if (c) { await c.realtime('!'); await new Promise((r) => setTimeout(r, 250)); await c.realtime('\x18'); if (j) { await db.jobs.update(j.jobId, { status: 'durduruldu' }); useStore.setState({ job: { ...j, done: true } }); } }
  if (c) { await new Promise((r) => setTimeout(r, 600)); try { await c.send('$X'); await c.send(penUpCmd(S().machine())); } catch { /* */ } }
}

async function addPenUsage(res: GenResult) {
  const st = S();
  const per = new Map<string, number>();
  const groups = st.project.objects.filter((o) => o.visible);
  // distribute by colour groups in ordered output
  for (const g of res.ordered) {
    const pen = st.pens.find((p) => p.color === g.color && groups.some((o) => o.penId === p.id));
    if (!pen) continue;
    per.set(pen.id, (per.get(pen.id) ?? 0) + g.paths.reduce((a, p) => a + pathLength(p), 0) / 1000);
  }
  for (const [id, m] of per) { const p = st.pens.find((x) => x.id === id); if (p) await st.savePen({ ...p, usedMeters: +(p.usedMeters + m).toFixed(3) }); }
}
