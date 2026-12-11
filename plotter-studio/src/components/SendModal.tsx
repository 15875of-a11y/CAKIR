import { useState } from 'react';
import { Modal, Btn, Toggle, Seg, download, safeName } from './ui';
import { useStore, paperSize, recordJob } from '../store';
import { connect, startJob, frameGcode, runSmall, cmd } from '../lib/jobs';
import { formatDuration, fmt } from '../lib/geom';
import { checklist } from '../lib/advisor';
import { Send, Wifi, Usb, MonitorPlay, Home, Frame, Download, Copy, CheckCircle2, AlertTriangle } from 'lucide-react';
import { SerialConn } from '../lib/machine';

export function SendModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const result = useStore((s) => s.result);
  const conn = useStore((s) => s.conn);
  const status = useStore((s) => s.status);
  const project = useStore((s) => s.project);
  const m = useStore((s) => s.machine());
  const [checks, setChecks] = useState({ home: false, paper: false, pen: false });
  const [mode, setMode] = useState<'upload' | 'stream'>(m.sendMode);
  const [busy, setBusy] = useState(false);
  const st = result?.stats;
  const [pw, ph] = paperSize(project);
  const allOk = checks.home && checks.paper && checks.pen;
  const name = project.name;
  const go = async () => {
    if (!result) return;
    setBusy(true);
    try {
      if ('Notification' in window && Notification.permission === 'default') Notification.requestPermission();
      await startJob(result, name, conn?.kind === 'wifi' ? mode : 'stream');
      useStore.getState().setPage('machine');
      onClose();
    } catch (e) { useStore.getState().toast((e as Error).message, 'err'); }
    setBusy(false);
  };
  const alarm = status?.state.startsWith('Alarm');
  return (
    <Modal open={open} onClose={onClose} title={<><Send size={18} /> Makineye gönder</>}
      footer={conn ? <>
        <Btn variant="ghost" onClick={onClose}>Vazgeç</Btn>
        <Btn variant="primary" size="lg" icon={<Send size={18} />} disabled={!allOk || busy || !result} onClick={go}>{allOk ? 'Evet, kâğıt hazır — Çiz!' : 'Önce kontrol listesini onayla'}</Btn>
      </> : undefined}>
      {st && <div className="hero-time" style={{ marginBottom: 14 }}>
        <div><small>Tahmini süre</small><b>{formatDuration(st.timeSec)}</b></div>
        <div style={{ textAlign: 'right' }}><small>{fmt(st.drawMm / 1000, 2)} m çizgi • {st.penLifts} kalem kaldırma</small><small>{st.gcodeLines.toLocaleString('tr-TR')} satır G-code</small></div>
      </div>}
      {!conn ? (
        <>
          <p className="muted" style={{ marginTop: 0 }}>Makine bağlı değil. Bir bağlantı seç:</p>
          <div className="grid g3" style={{ gap: 8, marginBottom: 14 }}>
            <Btn variant="soft" size="lg" icon={<Wifi size={18} />} onClick={() => connect('wifi').catch(() => {})}>Wi‑Fi</Btn>
            <Btn variant="soft" size="lg" icon={<Usb size={18} />} disabled={!SerialConn.supported()} onClick={() => connect('serial').catch(() => {})}>USB</Btn>
            <Btn variant="soft" size="lg" icon={<MonitorPlay size={18} />} onClick={() => connect('demo').catch(() => {})}>Demo</Btn>
          </div>
          <div className="callout"><div><b>Bağlanmadan da çizebilirsin</b><br /><span className="muted small">Videodaki gibi: G-code’u indir ve FluidNC arayüzünde “Upload File” ile yükle, ya da kopyalayıp terminale yapıştır.</span>
            <div className="row" style={{ marginTop: 10 }}>
              <Btn size="sm" variant="soft" icon={<Download size={14} />} onClick={async () => { if (!result) return; download(safeName(name) + '.gcode', result.gcode); await recordJob({ projectId: project.id, name, gcode: result.gcode, stats: result.stats, thumb: project.thumb, status: 'indirildi', method: 'Dosya', penIds: [], machineName: m.name }); }}>.gcode indir</Btn>
              <Btn size="sm" variant="soft" icon={<Copy size={14} />} onClick={async () => { if (!result) return; await navigator.clipboard.writeText(result.gcode); useStore.getState().toast('G-code panoya kopyalandı', 'ok'); await recordJob({ projectId: project.id, name, gcode: result.gcode, stats: result.stats, thumb: project.thumb, status: 'kopyalandı', method: 'Pano', penIds: [], machineName: m.name }); }}>Kopyala</Btn>
            </div></div></div>
        </>
      ) : (
        <>
          {alarm && <div className="callout warn" style={{ marginBottom: 12 }}><AlertTriangle size={18} /><div><b>Makine alarm durumunda</b><br /><span className="small muted">Home noktasını bilmediği için alarm veriyor. Önce Home al.</span></div></div>}
          <div className="row wrap" style={{ marginBottom: 14 }}>
            <Btn variant="soft" icon={<Home size={16} />} onClick={() => { cmd('$H'); setChecks((c) => ({ ...c, home: true })); }}>Home al ($H)</Btn>
            <Btn variant="soft" icon={<Frame size={16} />} onClick={() => { const b = st?.bounds; if (b) runSmall(frameGcode(b.minX, b.minY, b.maxX, b.maxY)); }}>Çizim alanı turu</Btn>
            <Btn variant="soft" icon={<Frame size={16} />} onClick={() => runSmall(frameGcode(0, 0, pw, ph))}>Kâğıt turu</Btn>
          </div>
          <Toggle label="Home alındı" hint="Home almadan makine çizime başlamaz" checked={checks.home} onChange={(v) => setChecks({ ...checks, home: v })} />
          <Toggle label="Kalem takıldı" hint="kâğıda hafif bastırarak sıkıldı" checked={checks.pen} onChange={(v) => setChecks({ ...checks, pen: v })} />
          <Toggle label="Kâğıt yerleştirildi" hint="kâğıt turu ile kontrol edildi" checked={checks.paper} onChange={(v) => setChecks({ ...checks, paper: v })} />
          {conn.kind === 'wifi' && <><hr className="sep" />
            <div className="field-label" style={{ marginBottom: 8 }}>Gönderim yöntemi</div>
            <Seg value={mode} onChange={setMode} options={[{ value: 'upload', label: 'Dosyayı yükle & çalıştır' }, { value: 'stream', label: 'Canlı akış' }]} />
            <p className="small dim">{mode === 'upload' ? 'Önerilen: dosya makinenin hafızasına yüklenir ve makine kendisi çalıştırır. Telefon kapansa bile çizim devam eder.' : 'Satır satır gönderilir. Bağlantı koparsa çizim durur.'}</p></>}
          <details style={{ marginTop: 8 }}><summary className="small muted" style={{ cursor: 'pointer' }}>Başlamadan önce kontrol listesi</summary>
            <ol className="steps-list" style={{ marginTop: 8 }}>{checklist.map((c, i) => <li key={i}>{c}</li>)}</ol></details>
          {allOk && <p className="small" style={{ color: 'var(--ok)', display: 'flex', gap: 6, alignItems: 'center' }}><CheckCircle2 size={14} /> Hazırsın.</p>}
        </>
      )}
    </Modal>
  );
}
