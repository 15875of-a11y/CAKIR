import { useEffect, useRef, useState } from 'react';
import { useStore } from '../store';
import { Card, Btn, Seg, Field, Num, ask } from '../components/ui';
import { connect, disconnect, cmd, runSmall, frameGcode, pauseJob, resumeJob, stopJob, penUpCmd, penDownCmd, penMidCmd, jogStep, jogCancel } from '../lib/jobs';
import { PenCalib } from '../components/PenCalib';
import { TapMap } from '../components/TapMap';
import { BorderJog } from '../components/BorderJog';
import { SerialConn } from '../lib/machine';
import { paperSize } from '../store';
import { clockDuration, formatDuration } from '../lib/geom';
import { CameraRecorder } from '../components/Camera';
import { Wifi, Usb, MonitorPlay, Power, Home, Unlock, ArrowUp, ArrowDown, ArrowLeft, ArrowRight, Crosshair, PenLine, CircleDot, Frame, CornerDownLeft, Terminal, Pause, Play, Square, RotateCcw, Gauge, Send, Trash2, MoveDiagonal } from 'lucide-react';

export function MachinePage() {
  const conn = useStore((s) => s.conn);
  const status = useStore((s) => s.status);
  const log = useStore((s) => s.log);
  const job = useStore((s) => s.job);
  const m = useStore((s) => s.machine());
  const project = useStore((s) => s.project);
  const connKind = useStore((s) => s.connKind);
  const [step, setStep] = useState('10');
  const [feed, setFeed] = useState(3000);
  const [line, setLine] = useState('');
  const [hist, setHist] = useState<string[]>([]);
  const [hi, setHi] = useState(-1);
  const [busy, setBusy] = useState(false);
  const logRef = useRef<HTMLDivElement>(null);
  useEffect(() => { logRef.current?.scrollTo(0, 1e9); }, [log]);
  const [pw, ph] = paperSize(project);
  const state = status?.state.split(':')[0] ?? (conn ? '…' : 'Bağlı değil');
  const pct = job ? (job.mode === 'upload' ? job.acked : (job.acked / Math.max(1, job.total)) * 100) : 0;
  const elapsed = job ? (Date.now() - job.startedAt) / 1000 : 0;
  const [, force] = useState(0);
  useEffect(() => { if (!job || job.done) return; const t = setInterval(() => force((x) => x + 1), 1000); return () => clearInterval(t); }, [job]);
  const eta = job && pct > 2 ? (elapsed / pct) * (100 - pct) : job ? job.estSec - elapsed : 0;
  const doConnect = async (k: 'wifi' | 'serial' | 'demo') => { setBusy(true); try { await connect(k); } catch { /* toast shown */ } setBusy(false); };
  const send = () => { if (!line.trim()) return; cmd(line.trim()); setHist([line.trim(), ...hist.slice(0, 50)]); setHi(-1); setLine(''); };
  const pos = status?.wpos ?? status?.mpos;

  return (
    <div className="page">
      <div className="page-head">
        <div><h1>Makine</h1><p>Bağlan, home al, kalemi ayarla, çizimi canlı takip et.</p></div>
        {conn && <Btn variant="danger" icon={<Power size={16} />} onClick={disconnect}>Bağlantıyı kes</Btn>}
      </div>
      {!conn && (
        <Card className="" title="Bağlantı" icon={<Wifi size={15} />}>
          <div className="grid g3" style={{ gap: 12 }}>
            <ConnTile icon={<Wifi size={22} />} title="Wi‑Fi (FluidNC)" text={`Makinenin ağına bağlan (FluidNC) ve ${m.host} adresine bağlan.`} onClick={() => doConnect('wifi')} active={connKind === 'wifi'} disabled={busy} />
            <ConnTile icon={<Usb size={22} />} title="USB kablo" text={SerialConn.supported() ? 'Chrome/Edge ile doğrudan USB üzerinden. En güvenilir akış.' : 'Bu tarayıcı desteklemiyor (bilgisayarda Chrome/Edge gerekir).'} onClick={() => doConnect('serial')} disabled={busy || !SerialConn.supported()} active={connKind === 'serial'} />
            <ConnTile icon={<MonitorPlay size={22} />} title="Demo makine" text="Makine olmadan her şeyi dene: sanal plotter ×25 hızda çizer." onClick={() => doConnect('demo')} disabled={busy} active={connKind === 'demo'} />
          </div>
          <div className="row" style={{ marginTop: 14 }}>
            <Field label="Makine adresi (IP)"><input className="input" value={m.host} onChange={(e) => useStore.getState().saveMachine({ ...m, host: e.target.value })} style={{ maxWidth: 220 }} /></Field>
            <Field label="WebSocket portu"><Num value={m.wsPort} onChange={(v) => useStore.getState().saveMachine({ ...m, wsPort: v })} width={110} /></Field>
          </div>
          {location.protocol === 'https:' && <div className="callout warn"><div><b>Wi‑Fi bağlantısı için not</b><br /><span className="small muted">Bu sayfa güvenli (https) adresten açık. Tarayıcılar güvenli sayfadan yerel http cihazlara bağlantıyı engeller. Çözüm: bilgisayarda Ayarlar → “Uygulamayı indir (.html)” ile indirip dosyadan aç; telefonda Ayarlar → “FluidNC için indir (.gz)” dosyasını makinenin Flash’ına yükleyip http://192.168.0.1/plotter.html adresinden aç.</span></div></div>}
        </Card>
      )}
      {!conn && <div style={{ marginTop: 14, maxWidth: 560 }}><PenCalib /></div>}

      {conn && <div className="grid g2" style={{ alignItems: 'start' }}>
        <div className="grid">
          <Card title="Durum" icon={<Gauge size={15} />} actions={<span className={`state-badge state-${state}`}>{state === 'Idle' ? 'Hazır' : state === 'Run' ? 'Çiziyor' : state === 'Alarm' ? 'Alarm' : state === 'Hold' ? 'Beklemede' : state === 'Home' ? 'Home alıyor' : state}</span>}>
            <div className="dro">
              <div><small>X</small><b>{pos ? pos[0].toFixed(2) : '—'}</b></div>
              <div><small>Y</small><b>{pos ? pos[1].toFixed(2) : '—'}</b></div>
              <div><small>Z (kalem)</small><b>{pos ? pos[2].toFixed(2) : '—'}</b></div>
            </div>
            {state === 'Alarm' && <div className="callout warn" style={{ marginTop: 12 }}><div><b>Alarm</b> — makine home noktasını bilmiyor. “Home al” de; switch’e çarpıp duruyorsa config’te <code>pulloff_mm</code> değerini artır.</div></div>}
            <div className="row wrap" style={{ marginTop: 12 }}>
              <Btn variant="primary" icon={<Home size={16} />} onClick={() => cmd('$H')}>Home al</Btn>
              <Btn variant="soft" icon={<Unlock size={16} />} onClick={() => cmd('$X')}>Kilidi aç</Btn>
              <Btn variant="soft" icon={<RotateCcw size={16} />} onClick={() => cmd('\x18')}>Reset</Btn>
              {conn instanceof SerialConn && <Btn variant="soft" icon={<Power size={16} />} onClick={() => (conn as SerialConn).hardReset()} title="ESP32 kartını USB üzerinden yeniden başlatır">Kartı yeniden başlat</Btn>}
              <Btn variant="soft" icon={<Crosshair size={16} />} onClick={() => cmd('G10 L20 P1 X0 Y0')}>Burayı 0,0 yap</Btn>
            </div>
          </Card>

          {job && (
            <Card title={job.done ? 'Son iş' : 'Çiziliyor'} icon={<PenLine size={15} />}>
              <div className="job-hero">
                <div className="ring">
                  <svg viewBox="0 0 100 100" width="96" height="96"><circle cx="50" cy="50" r="42" fill="none" stroke="var(--raised2)" strokeWidth="9" />
                    <circle cx="50" cy="50" r="42" fill="none" stroke="url(#rg)" strokeWidth="9" strokeLinecap="round" strokeDasharray={`${(pct / 100) * 264} 264`} transform="rotate(-90 50 50)" />
                    <defs><linearGradient id="rg"><stop offset="0" stopColor="#8b7bff" /><stop offset="1" stopColor="#3dd6f5" /></linearGradient></defs></svg>
                  <b>{Math.round(pct)}%</b>
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <b style={{ fontSize: 16 }}>{job.name}</b>
                  <div className="muted small">Geçen {clockDuration(elapsed)} • Kalan ≈ {job.done ? '—' : formatDuration(Math.max(0, eta))}</div>
                  <div className="muted small">{job.mode === 'upload' ? 'Makine dosyadan çalıştırıyor' : `${job.acked.toLocaleString('tr-TR')} / ${job.total.toLocaleString('tr-TR')} satır`}</div>
                  <div className="progress" style={{ marginTop: 10 }}><i style={{ width: pct + '%' }} /></div>
                </div>
              </div>
              {!job.done && <div className="row" style={{ marginTop: 14 }}>
                {job.paused || state === 'Hold' ? <Btn variant="primary" icon={<Play size={16} />} onClick={resumeJob}>Devam</Btn> : <Btn variant="soft" icon={<Pause size={16} />} onClick={pauseJob}>Duraklat</Btn>}
                <Btn variant="danger" icon={<Square size={16} />} onClick={async () => { if (await ask('Çizim durdurulsun mu? Makine hemen durur ve kalem kalkar.', 'Durdur')) stopJob(); }}>Durdur</Btn>
                {state === 'Hold' && !job.paused && <span className="small" style={{ color: 'var(--warn)' }}>Kalem değişimi bekleniyor → kalemi tak ve Devam’a bas</span>}
              </div>}
            </Card>
          )}

          <Card title="Kalem ve konum" icon={<MoveDiagonal size={15} />}>
            <div className="row" style={{ alignItems: 'flex-start', gap: 20, flexWrap: 'wrap' }}>
              <div className="jog">
                <span />
                <JogBtn dx={0} dy={1} step={parseFloat(step)} feed={feed}><ArrowUp size={20} /></JogBtn>
                <span />
                <JogBtn dx={-1} dy={0} step={parseFloat(step)} feed={feed}><ArrowLeft size={20} /></JogBtn>
                <button className="center" onClick={() => runSmall('G90\nG0 X0 Y0')} title="0,0 noktasına git"><Home size={18} /></button>
                <JogBtn dx={1} dy={0} step={parseFloat(step)} feed={feed}><ArrowRight size={20} /></JogBtn>
                <span />
                <JogBtn dx={0} dy={-1} step={parseFloat(step)} feed={feed}><ArrowDown size={20} /></JogBtn>
                <span />
              </div>
              <div style={{ flex: 1, minWidth: 200 }}>
                <p className="small dim" style={{ margin: '0 0 8px' }}>Dokun: seçili adım kadar gider. <b>Basılı tut:</b> bırakana kadar gider.</p>
                <Field label="Adım"><Seg small value={step} onChange={setStep} options={['0.1', '1', '10', '50'].map((v) => ({ value: v, label: v + ' mm' }))} /></Field>
                <Field label="Hız"><Num value={feed} onChange={setFeed} suffix="mm/dk" step={500} min={100} /></Field>
                <div className="row wrap">
                  <Btn variant="soft" icon={<ArrowUp size={15} />} onClick={() => cmd(penUpCmd(m))}>Kalem yukarı</Btn>
                  <Btn variant="soft" icon={<CircleDot size={15} />} onClick={() => cmd(penMidCmd(m))}>Orta</Btn>
                  <Btn variant="soft" icon={<ArrowDown size={15} />} onClick={() => cmd(penDownCmd(m))}>Kalem aşağı</Btn>
                </div>
              </div>
            </div>
            <hr className="sep" />
            <div className="field-label" style={{ marginBottom: 8 }}>Makrolar (videodaki gibi)</div>
            <div className="row wrap">
              <Btn size="sm" variant="soft" icon={<Frame size={14} />} onClick={() => runSmall(frameGcode(0, 0, pw, ph))} title="Kalem yukarıda kâğıdın 4 köşesini dolaşır">Makro 0 · Kâğıt turu</Btn>
              <Btn size="sm" variant="soft" icon={<CornerDownLeft size={14} />} onClick={() => runSmall(`G90\n${penUpCmd(m)}\nG0 X0 Y0`)} title="Kalem yukarıda köşeye gider (kâğıdı yerleştirmek için)">Makro 1 · Köşe (kalem yukarı)</Btn>
              <Btn size="sm" variant="soft" icon={<PenLine size={14} />} onClick={() => runSmall(`G90\n${penUpCmd(m)}\nG0 X0 Y0\n${penDownCmd(m)}`)} title="Köşeye gider ve kalemi indirir (kalemi takmak için)">Makro 2 · Köşe + kalem indir</Btn>
            </div>
            <hr className="sep" />
            <BorderJog />
          </Card>
          <TapMap />
          <PenCalib />
        </div>

        <div className="grid">
          <Card title="Terminal" icon={<Terminal size={15} />} actions={<Btn size="sm" icon={<Trash2 size={14} />} onClick={() => useStore.setState({ log: [] })} title="Temizle" />}>
            <div className="console" ref={logRef}>
              {log.map((l, i) => <div key={i} className={l.dir}>{l.text}</div>)}
              {!log.length && <div className="dim">Komut yaz: <b>$$</b> ayarları listeler, <b>$H</b> home, <b>$X</b> kilidi açar, <b>?</b> durum.</div>}
            </div>
            <div className="row" style={{ marginTop: 10 }}>
              <input className="input" style={{ fontFamily: 'var(--mono)' }} placeholder="G-code veya $ komutu…" value={line} onChange={(e) => setLine(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') send();
                  if (e.key === 'ArrowUp') { const n = Math.min(hist.length - 1, hi + 1); if (hist[n]) { setHi(n); setLine(hist[n]); } }
                  if (e.key === 'ArrowDown') { const n = hi - 1; setHi(Math.max(-1, n)); setLine(n >= 0 ? hist[n] : ''); }
                }} />
              <Btn variant="primary" icon={<Send size={15} />} onClick={send} />
            </div>
            <div className="row wrap" style={{ marginTop: 8 }}>
              {['$$', '$I', '$Alarms/List', '$LocalFS/List', '$SD/List', '?'].map((c) => <Btn key={c} size="sm" variant="ghost" onClick={() => cmd(c)}>{c}</Btn>)}
            </div>
          </Card>
          <CameraRecorder />
        </div>
      </div>}
    </div>
  );
}

function ConnTile({ icon, title, text, onClick, disabled, active }: { icon: React.ReactNode; title: string; text: string; onClick: () => void; disabled?: boolean; active?: boolean }) {
  return (
    <button className="add-tile" style={{ padding: 16, opacity: disabled ? 0.5 : 1, borderColor: active ? 'rgba(139,123,255,.45)' : undefined }} onClick={onClick} disabled={disabled}>
      <span className="ic" style={{ width: 42, height: 42 }}>{icon}</span>
      <b style={{ fontSize: 15 }}>{title}</b>
      <span style={{ marginTop: -4, fontSize: 12, lineHeight: 1.4 }}>{text}</span>
    </button>
  );
}

/** Jog button: tap = one step, hold = keep moving until released (then jog-cancel). */
function JogBtn({ dx, dy, step, feed, children }: { dx: number; dy: number; step: number; feed: number; children: React.ReactNode }) {
  const t = useRef<{ hold?: number; iv?: number; moving?: boolean; down?: boolean }>({});
  const [holding, setHolding] = useState(false);
  const stop = () => {
    const r = t.current; if (!r.down) return;
    r.down = false; clearTimeout(r.hold); clearInterval(r.iv); setHolding(false);
    if (r.moving) { r.moving = false; jogCancel(); }
  };
  useEffect(() => stop, []); // eslint-disable-line react-hooks/exhaustive-deps
  const start = (e: React.PointerEvent<HTMLButtonElement>) => {
    e.preventDefault();
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch { /* */ }
    const r = t.current; r.down = true;
    r.hold = window.setTimeout(() => {
      if (!r.down) return;
      r.moving = true; setHolding(true);
      jogCancel(); // drop the single step, switch to continuous
      const tick = 0.15; // s of motion per command
      const d = Math.max(0.2, (feed / 60) * tick);
      const go = () => { if (r.down) jogStep(dx * d, dy * d, feed); };
      go(); go();
      r.iv = window.setInterval(go, tick * 1000);
    }, 350);
    jogStep(dx * step, dy * step, feed);
  };
  return <button className={holding ? 'holding' : ''} onPointerDown={start} onPointerUp={stop} onPointerCancel={stop} onLostPointerCapture={stop} onContextMenu={(e) => e.preventDefault()}>{children}</button>;
}
