import { useEffect, useState } from 'react';
import { useStore } from '../store';
import { db, exportBackup, importBackup } from '../db';
import { Card, Btn, Field, Num, Select, Seg, Toggle, download, pickFile, ask } from '../components/ui';
import type { MachineProfile } from '../lib/gcode';
import { defaultMachine } from '../lib/gcode';
import { uid } from '../lib/geom';
import { WifiConn } from '../lib/machine';
import { Cpu, PenLine, Gauge, FileCode2, Wifi, Wand2, Palette, Database, Download, Upload, Trash2, Copy, Plus, Package, BookOpen, Archive, HardDriveUpload } from 'lucide-react';

export function SettingsPage() {
  const machines = useStore((s) => s.machines);
  const machineId = useStore((s) => s.machineId);
  const project = useStore((s) => s.project);
  const prefs = useStore((s) => s.prefs);
  const m = machines.find((x) => x.id === machineId) ?? machines[0];
  const conn = useStore((s) => s.conn);
  const { saveMachine, setProject, setPrefs, set, toast } = useStore.getState();
  const up = (p: Partial<MachineProfile>) => saveMachine({ ...m, ...p });
  const g = project.gen;
  const upG = (p: Partial<typeof g>) => setProject({ gen: { ...g, ...p } });
  const [cmdVia, setCmdVia] = useState<'http' | 'ws'>('http');
  const [baud, setBaud] = useState(115200);
  useEffect(() => { db.kv.get('cmdVia').then((r) => r && setCmdVia(r.value as 'http' | 'ws')); db.kv.get('baud').then((r) => r && setBaud(r.value as number)); }, []);
  return (
    <div className="page">
      <div className="page-head">
        <div><h1>Ayarlar</h1><p>Makine profili, kalem kontrolü, hız/ivme ve G-code çıktısı. Her şey otomatik kaydedilir.</p></div>
        <div className="row wrap">
          <Btn variant="soft" className="mobile-only" icon={<BookOpen size={15} />} onClick={() => useStore.getState().setPage('guide')}>Rehber</Btn>
          <Select value={machineId} onChange={(v) => { set({ machineId: v }); db.kv.put({ key: 'machineId', value: v }); }} options={machines.map((x) => ({ value: x.id, label: x.name }))} />
          <Btn variant="soft" icon={<Copy size={15} />} onClick={async () => { const n = { ...m, id: uid(), name: m.name + ' (kopya)' }; await saveMachine(n); set({ machineId: n.id }); }} title="Profili çoğalt" />
          <Btn variant="soft" icon={<Plus size={15} />} onClick={async () => { const n = { ...defaultMachine, id: uid(), name: 'Yeni makine' }; await saveMachine(n); set({ machineId: n.id }); }} title="Yeni profil" />
          <Btn variant="ghost" icon={<Trash2 size={15} />} disabled={machines.length < 2} onClick={async () => { if (!(await ask('Bu makine profili silinsin mi?', 'Sil'))) return; await db.machines.delete(m.id); const rest = machines.filter((x) => x.id !== m.id); set({ machines: rest, machineId: rest[0].id }); }} />
        </div>
      </div>
      <div className="grid g2" style={{ alignItems: 'start' }}>
        <div className="grid">
          <Card title="Makine ve çalışma alanı" icon={<Cpu size={15} />}>
            <Field label="Profil adı"><input className="input" value={m.name} onChange={(e) => up({ name: e.target.value })} /></Field>
            <div className="cols2">
              <Field label="X gidebileceği mesafe" hint="max_travel"><Num value={m.bedW} onChange={(v) => up({ bedW: v })} suffix="mm" /></Field>
              <Field label="Y gidebileceği mesafe"><Num value={m.bedH} onChange={(v) => up({ bedH: v })} suffix="mm" /></Field>
              <Field label="Kâğıt köşesi X ofset"><Num value={m.paperX} onChange={(v) => up({ paperX: v })} suffix="mm" /></Field>
              <Field label="Kâğıt köşesi Y ofset"><Num value={m.paperY} onChange={(v) => up({ paperY: v })} suffix="mm" /></Field>
            </div>
            <Field label="Makine 0,0 noktası kâğıdın hangi köşesinde?">
              <Select value={m.origin} onChange={(v) => up({ origin: v })} options={[{ value: 'bottom-left', label: 'Sol alt (Y yukarı doğru artar) — standart' }, { value: 'top-left', label: 'Sol üst (Y aşağı doğru artar)' }, { value: 'bottom-right', label: 'Sağ alt' }, { value: 'top-right', label: 'Sağ üst' }]} />
            </Field>
            <div className="cols2">
              <Field label="Kinematik"><Seg small value={m.kinematics} onChange={(v) => up({ kinematics: v })} options={[{ value: 'corexy', label: 'CoreXY' }, { value: 'cartesian', label: 'Kartezyen' }]} /></Field>
              <Field label="Adım / mm" hint="motor adımı hesabı için"><Num value={m.stepsPerMm} onChange={(v) => up({ stepsPerMm: v })} /></Field>
            </div>
          </Card>
          <Card title="Kalem kaldırma / indirme" icon={<PenLine size={15} />}>
            <Field label="Kalem kontrol yöntemi"><Seg value={m.penMode} onChange={(v) => up({ penMode: v })} options={[{ value: 'z', label: 'Z ekseni (servo)' }, { value: 'm3', label: 'M3 / S değeri' }, { value: 'custom', label: 'Özel komut' }]} /></Field>
            {m.penMode === 'z' && <div className="cols3">
              <Field label="Yukarı Z"><Num value={m.zUp} step={0.5} onChange={(v) => up({ zUp: v })} suffix="mm" /></Field>
              <Field label="Aşağı Z"><Num value={m.zDown} step={0.5} onChange={(v) => up({ zDown: v })} suffix="mm" /></Field>
              <Field label="Z hızı"><Num value={m.zFeed} step={100} onChange={(v) => up({ zFeed: v })} /></Field>
            </div>}
            {m.penMode === 'm3' && <div className="cols2">
              <Field label="Yukarı komutu"><input className="input" value={m.m3Up} onChange={(e) => up({ m3Up: e.target.value })} /></Field>
              <Field label="Aşağı komutu"><input className="input" value={m.m3Down} onChange={(e) => up({ m3Down: e.target.value })} /></Field>
            </div>}
            {m.penMode === 'custom' && <div className="cols2">
              <Field label="Yukarı (çok satır olabilir)"><textarea className="input" rows={2} value={m.customUp} onChange={(e) => up({ customUp: e.target.value })} /></Field>
              <Field label="Aşağı"><textarea className="input" rows={2} value={m.customDown} onChange={(e) => up({ customDown: e.target.value })} /></Field>
            </div>}
            <div className="cols2">
              <Field label="Kalkış sonrası bekleme"><Num value={m.penUpDelay} step={0.05} min={0} onChange={(v) => up({ penUpDelay: v })} suffix="sn" /></Field>
              <Field label="İniş sonrası bekleme"><Num value={m.penDownDelay} step={0.05} min={0} onChange={(v) => up({ penDownDelay: v })} suffix="sn" /></Field>
            </div>
          </Card>
          <Card title="Hız ve ivme" icon={<Gauge size={15} />}>
            <div className="cols2">
              <Field label="Çizim hızı" hint="kalem ayarı yoksa"><Num value={m.drawFeed} step={100} onChange={(v) => up({ drawFeed: v })} suffix="mm/dk" /></Field>
              <Field label="Boşta gidiş hızı"><Num value={m.travelFeed} step={100} onChange={(v) => up({ travelFeed: v })} suffix="mm/dk" /></Field>
              <Field label="Maksimum hız (G0)" hint="max_rate_mm_per_min"><Num value={m.maxRate} step={100} onChange={(v) => up({ maxRate: v })} suffix="mm/dk" /></Field>
              <Field label="İvme" hint="acceleration_mm_per_sec2"><Num value={m.accel} step={10} onChange={(v) => up({ accel: v })} suffix="mm/s²" /></Field>
            </div>
            <p className="small dim" style={{ margin: 0 }}>Süre tahmini bu değerlerle, gerçek planlayıcı gibi (ivmelenme + köşe yavaşlaması) hesaplanır. Makinendeki config.yaml ile aynı yaparsan tahmin çok yakın çıkar.</p>
          </Card>
        </div>
        <div className="grid">
          <Card title="Yol optimizasyonu" icon={<Wand2 size={15} />}>
            <Toggle label="Yol optimizasyonu" hint="çizgileri en kısa boşta gidişle sıralar" checked={g.optimize} onChange={(v) => upG({ optimize: v })} />
            <Toggle label="Ters yönde çizime izin ver" hint="boşta gidişi daha da azaltır" checked={g.reverse} onChange={(v) => upG({ reverse: v })} />
            <Toggle label="Kâğıt dışını kırp" checked={g.clipToPaper} onChange={(v) => upG({ clipToPaper: v })} />
            <Toggle label="Kalem değişiminde bekle (M0)" hint="çok renkli çizimlerde" checked={g.penChangePause} onChange={(v) => upG({ penChangePause: v })} />
            <div className="cols3">
              <Field label="Birleştirme" hint="kalem kalkmaz"><Num value={g.mergeTol} step={0.1} min={0} onChange={(v) => upG({ mergeTol: v })} suffix="mm" /></Field>
              <Field label="Sadeleştirme"><Num value={g.simplifyTol} step={0.01} min={0} onChange={(v) => upG({ simplifyTol: v })} suffix="mm" /></Field>
              <Field label="Geçiş sayısı" hint="koyu çizgi"><Num value={g.passes} step={1} min={1} max={5} onChange={(v) => upG({ passes: Math.round(v) })} /></Field>
            </div>
          </Card>
          <Card title="G-code çıktısı" icon={<FileCode2 size={15} />}>
            <div className="cols2">
              <Field label="Başlangıç kodu"><textarea className="input" rows={3} style={{ fontFamily: 'var(--mono)', fontSize: 12 }} value={m.header} onChange={(e) => up({ header: e.target.value })} /></Field>
              <Field label="Bitiş kodu"><textarea className="input" rows={3} style={{ fontFamily: 'var(--mono)', fontSize: 12 }} value={m.footer} onChange={(e) => up({ footer: e.target.value })} /></Field>
            </div>
            <Toggle label="Boşta gidişte G0 kullan" hint="kapalıysa G1 + boşta gidiş hızı" checked={m.useG0ForTravel} onChange={(v) => up({ useG0ForTravel: v })} />
            <Toggle label="Başta Home al ($H)" checked={m.homeAtStart} onChange={(v) => up({ homeAtStart: v })} />
            <Toggle label="Sonda 0,0’a dön" checked={m.returnHome} onChange={(v) => up({ returnHome: v })} />
            <Field label="Ondalık basamak"><Seg small value={String(m.decimals)} onChange={(v) => up({ decimals: +v })} options={['1', '2', '3'].map((v) => ({ value: v, label: v }))} /></Field>
          </Card>
          <Card title="Bağlantı" icon={<Wifi size={15} />}>
            <div className="cols2">
              <Field label="FluidNC adresi" hint="IP veya fluidnc.local"><input className="input" value={m.host} onChange={(e) => up({ host: e.target.value })} /></Field>
              <Field label="WebSocket portu"><Num value={m.wsPort} onChange={(v) => up({ wsPort: v })} /></Field>
              <Field label="Komut kanalı"><Seg small value={cmdVia} onChange={(v) => { setCmdVia(v); db.kv.put({ key: 'cmdVia', value: v }); }} options={[{ value: 'http', label: 'HTTP' }, { value: 'ws', label: 'WebSocket' }]} /></Field>
              <Field label="USB baud"><Select value={String(baud)} onChange={(v) => { setBaud(+v); db.kv.put({ key: 'baud', value: +v }); }} options={['115200', '250000', '57600', '921600'].map((v) => ({ value: v, label: v }))} /></Field>
              <Field label="Wi‑Fi gönderim"><Seg small value={m.sendMode} onChange={(v) => up({ sendMode: v })} options={[{ value: 'upload', label: 'Yükle & çalıştır' }, { value: 'stream', label: 'Canlı akış' }]} /></Field>
              <Field label="Dosya hedefi"><Seg small value={m.fsTarget} onChange={(v) => up({ fsTarget: v })} options={[{ value: 'localfs', label: 'Flash' }, { value: 'sd', label: 'SD kart' }]} /></Field>
            </div>
          </Card>
          <Card title="Görünüm" icon={<Palette size={15} />}>
            <Field label="Tema"><Seg value={prefs.theme} onChange={(v) => setPrefs({ theme: v })} options={[{ value: 'dark', label: 'Koyu' }, { value: 'light', label: 'Açık' }]} /></Field>
            <Toggle label="Mıknatıs (ortaya/kenara yapış)" checked={prefs.snap} onChange={(v) => setPrefs({ snap: v })} />
            <Toggle label="Makine alanını göster" checked={prefs.showBed} onChange={(v) => setPrefs({ showBed: v })} />
          </Card>
          <Card title="Veri ve uygulama" icon={<Database size={15} />}>
            <p className="small muted" style={{ marginTop: 0 }}>Tüm çizimler, işler, kalemler ve ayarlar bu cihazdaki veritabanında (IndexedDB) saklanır. Başka cihaza taşımak için yedek al.</p>
            <div className="row wrap">
              <Btn variant="soft" icon={<Download size={15} />} onClick={async () => download(`plotter-studio-yedek-${new Date().toISOString().slice(0, 10)}.json`, await exportBackup())}>Yedek indir</Btn>
              <Btn variant="soft" icon={<Upload size={15} />} onClick={async () => { const f = await pickFile('.json'); if (!f) return; try { await importBackup(await f.text()); toast('Yedek yüklendi, yeniden başlatılıyor…', 'ok'); setTimeout(() => location.reload(), 900); } catch (e) { toast((e as Error).message, 'err'); } }}>Yedekten yükle</Btn>
              <Btn variant="soft" icon={<Package size={15} />} onClick={async () => { try { download('plotter-studio.html', await appHtml(), 'text/html'); } catch { toast('İndirilemedi', 'err'); } }}>Uygulamayı indir (.html)</Btn>
              <Btn variant="soft" icon={<Archive size={15} />} onClick={async () => { try { download('plotter.html.gz', await appGz(), 'application/gzip'); } catch (e) { toast('İndirilemedi: ' + (e as Error).message, 'err'); } }}>FluidNC için indir (.gz)</Btn>
              {conn instanceof WifiConn && <Btn variant="primary" icon={<HardDriveUpload size={15} />} onClick={async () => { try { toast('Makineye yükleniyor…'); await conn.upload('plotter.html.gz', await appGz(), 'localfs'); toast(`Yüklendi. Telefonda aç: http://${m.host}/plotter.html`, 'ok'); } catch (e) { toast('Yüklenemedi: ' + (e as Error).message, 'err'); } }}>Makineye kur (Flash)</Btn>}
              <Btn variant="danger" icon={<Trash2 size={15} />} onClick={async () => { if (!(await ask('TÜM çizimler, işler, kalemler ve ayarlar silinecek. Bu geri alınamaz.', 'Her şeyi sil'))) return; await db.delete(); location.reload(); }}>Her şeyi sil</Btn>
            </div>
            <div className="small dim" style={{ marginTop: 10, lineHeight: 1.6 }}>
              <b>.html</b> — bilgisayarda çift tıkla, Chrome/Edge’de aç: internetsiz çalışır, Wi‑Fi ve USB ile makineye bağlanır.<br />
              <b>.gz</b> — iPhone/Android için: FluidNC arayüzünde (192.168.0.1) <b>Flash</b> bölümüne yükle, sonra telefonda <b>http://192.168.0.1/plotter.html</b> aç ve “Ana Ekrana Ekle”. Dosya “.gz.txt” inerse sondaki “.txt”yi sil.<br />
              {conn instanceof WifiConn ? <>Makineye Wi‑Fi ile bağlısın: <b>Makineye kur</b> ile tek tuşla yükleyebilirsin.</> : <>Makineye Wi‑Fi ile bağlıyken burada <b>Makineye kur</b> düğmesi de çıkar.</>}
            </div>
          </Card>
        </div>
      </div>
    </div>
  );
}

async function appHtml(): Promise<string> {
  return (await fetch(location.href.split('#')[0], { cache: 'no-store' })).text();
}
async function appGz(): Promise<Blob> {
  const CS = (window as unknown as { CompressionStream?: new (f: string) => GenericTransformStream }).CompressionStream;
  if (!CS) throw new Error('Bu tarayıcı sıkıştırmayı desteklemiyor, bilgisayarda Chrome kullan.');
  const stream = new Blob([await appHtml()], { type: 'text/html' }).stream().pipeThrough(new CS('gzip') as unknown as ReadableWritablePair<Uint8Array, Uint8Array>);
  return new Blob([await new Response(stream).arrayBuffer()], { type: 'application/gzip' });
}
