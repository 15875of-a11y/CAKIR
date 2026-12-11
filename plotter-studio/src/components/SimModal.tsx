import { useEffect, useRef, useState } from 'react';
import { Modal, Btn, Seg } from './ui';
import { useStore, paperSize } from '../store';
import { clockDuration, formatDuration } from '../lib/geom';
import { Play, Pause, RotateCcw, Video, Square as StopIcon, Route } from 'lucide-react';
import { download, safeName } from './ui';

export function SimModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const result = useStore((s) => s.result);
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const [pw, ph] = paperSize(project);
  const cv = useRef<HTMLCanvasElement>(null);
  const ink = useRef<HTMLCanvasElement | null>(null);
  const [t, setT] = useState(0);
  const [playing, setPlaying] = useState(false);
  const [speed, setSpeed] = useState('20');
  const [travel, setTravel] = useState(true);
  const [rec, setRec] = useState<MediaRecorder | null>(null);
  const drawnIdx = useRef(0);
  const tRef = useRef(0);
  const total = result?.stats.timeSec ?? 0;
  const sim = result?.sim ?? [];
  const W = 1000, H = Math.round((W * ph) / pw);
  const k = W / pw;
  const penW = Math.max(1, (pens[0]?.width ?? 0.4) * k);

  const reset = () => {
    const c = ink.current!; const ctx = c.getContext('2d')!;
    ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, c.width, c.height);
    drawnIdx.current = 0;
  };
  const drawUpTo = (time: number) => {
    const c = ink.current!; const ctx = c.getContext('2d')!;
    if (time < tRef.current) reset();
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    let i = drawnIdx.current;
    while (i < sim.length && sim[i].t1 <= time) { seg(ctx, i, 1); i++; }
    drawnIdx.current = i;
    tRef.current = time;
    // compose
    const out = cv.current!; const o = out.getContext('2d')!;
    o.drawImage(c, 0, 0);
    o.lineCap = 'round';
    // partial current segment
    let hx = 0, hy = 0, down = false;
    if (i < sim.length) {
      const s = sim[i];
      const f = s.t1 > s.t0 ? Math.max(0, Math.min(1, (time - s.t0) / (s.t1 - s.t0))) : 1;
      hx = s.x0 + (s.x1 - s.x0) * f; hy = s.y0 + (s.y1 - s.y0) * f; down = s.down;
      if (s.down) { o.strokeStyle = s.color; o.lineWidth = penW; o.beginPath(); o.moveTo(s.x0 * k, s.y0 * k); o.lineTo(hx * k, hy * k); o.stroke(); }
      else if (travel) { o.strokeStyle = 'rgba(244,63,94,.6)'; o.lineWidth = 1.2; o.setLineDash([5, 5]); o.beginPath(); o.moveTo(s.x0 * k, s.y0 * k); o.lineTo(hx * k, hy * k); o.stroke(); o.setLineDash([]); }
    } else if (sim.length) { hx = sim[sim.length - 1].x1; hy = sim[sim.length - 1].y1; }
    // head
    o.fillStyle = down ? 'rgba(244,63,94,.9)' : 'rgba(61,214,245,.9)';
    o.strokeStyle = 'rgba(15,23,42,.6)'; o.lineWidth = 2;
    o.beginPath(); o.arc(hx * k, hy * k, down ? 6 : 9, 0, Math.PI * 2); o.fill(); o.stroke();
    // HUD
    o.fillStyle = 'rgba(15,23,42,.78)'; o.beginPath(); o.roundRect(16, H - 58, 330, 42, 12); o.fill();
    o.fillStyle = '#fff'; o.font = '600 18px Inter, system-ui, sans-serif';
    o.fillText(`${clockDuration(time)} / ${clockDuration(total)}  •  %${Math.round((time / Math.max(1e-6, total)) * 100)}`, 30, H - 30);
    o.fillStyle = 'rgba(15,23,42,.55)'; o.font = '600 14px Inter, system-ui, sans-serif'; o.fillText(project.name, 18, 30);
  };
  const seg = (ctx: CanvasRenderingContext2D, i: number, f: number) => {
    const s = sim[i];
    if (s.down) { ctx.strokeStyle = s.color; ctx.lineWidth = penW; }
    else { if (!travel || (s.x0 === s.x1 && s.y0 === s.y1)) return; ctx.strokeStyle = 'rgba(244,63,94,.18)'; ctx.lineWidth = 1; }
    ctx.beginPath(); ctx.moveTo(s.x0 * k, s.y0 * k); ctx.lineTo((s.x0 + (s.x1 - s.x0) * f) * k, (s.y0 + (s.y1 - s.y0) * f) * k); ctx.stroke();
  };

  useEffect(() => {
    if (!open) return;
    ink.current = document.createElement('canvas'); ink.current.width = W; ink.current.height = H;
    reset(); tRef.current = 0; setT(0); setPlaying(true);
    requestAnimationFrame(() => drawUpTo(0));
  }, [open, result]); // eslint-disable-line
  useEffect(() => { if (open && ink.current) { reset(); tRef.current = 0; drawUpTo(t); } }, [travel]); // eslint-disable-line

  useEffect(() => {
    if (!playing || !open) return;
    let raf = 0, last = performance.now();
    const loop = (now: number) => {
      const dt = (now - last) / 1000; last = now;
      const nt = Math.min(total, tRef.current + dt * parseFloat(speed));
      drawUpTo(nt); setT(nt);
      if (nt >= total) { setPlaying(false); if (rec && rec.state === 'recording') setTimeout(() => rec.stop(), 800); return; }
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [playing, speed, open, total, rec]); // eslint-disable-line

  const record = (fit?: number) => {
    const c = cv.current!;
    const stream = c.captureStream(30);
    const types = ['video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm', 'video/mp4'];
    const type = types.find((x) => MediaRecorder.isTypeSupported(x)) ?? '';
    const mr = new MediaRecorder(stream, type ? { mimeType: type, videoBitsPerSecond: 6_000_000 } : undefined);
    const chunks: Blob[] = [];
    mr.ondataavailable = (e) => e.data.size && chunks.push(e.data);
    mr.onstop = () => { download(`${safeName(project.name)}-simulasyon.${type.includes('mp4') ? 'mp4' : 'webm'}`, new Blob(chunks, { type: type || 'video/webm' })); setRec(null); useStore.getState().toast('Video indirildi', 'ok'); };
    if (fit) setSpeed(String(Math.max(1, total / fit)));
    reset(); tRef.current = 0; setT(0); drawUpTo(0);
    mr.start(250); setRec(mr); setPlaying(true);
  };

  return (
    <Modal open={open} onClose={() => { rec?.stop(); setPlaying(false); onClose(); }} wide title={<><Play size={18} /> Çizim simülasyonu</>}
      footer={<>
        <span className="dim small" style={{ marginRight: 'auto' }}>Gerçek süre ≈ {formatDuration(total)} • ivme ve köşe yavaşlamaları dahil</span>
        {rec ? <Btn variant="danger" icon={<StopIcon size={16} />} onClick={() => rec.stop()}><span className="rec-dot" /> Kaydı bitir</Btn> : <>
          <Btn variant="soft" icon={<Video size={16} />} onClick={() => record(30)}>30 sn time-lapse video</Btn>
          <Btn variant="soft" icon={<Video size={16} />} onClick={() => record()}>Bu hızda video kaydet</Btn>
        </>}
      </>}>
      <div style={{ display: 'grid', gap: 12 }}>
        <canvas ref={cv} width={W} height={H} className="sim-canvas" style={{ maxHeight: '60vh', objectFit: 'contain', background: '#fff' }} />
        <input type="range" min={0} max={total || 1} step={total / 1000 || 0.01} value={t} onChange={(e) => { const v = parseFloat(e.target.value); setPlaying(false); drawUpTo(v); setT(v); }} style={{ width: '100%' }} />
        <div className="row wrap" style={{ justifyContent: 'space-between' }}>
          <div className="row">
            <Btn variant="primary" icon={playing ? <Pause size={16} /> : <Play size={16} />} onClick={() => { if (t >= total) { reset(); tRef.current = 0; setT(0); } setPlaying(!playing); }}>{playing ? 'Duraklat' : 'Oynat'}</Btn>
            <Btn variant="soft" icon={<RotateCcw size={16} />} onClick={() => { reset(); tRef.current = 0; setT(0); drawUpTo(0); }} />
            <Btn variant="soft" className={travel ? 'active' : ''} icon={<Route size={16} />} onClick={() => setTravel(!travel)} title="Boşta gidişler" />
          </div>
          <Seg small value={['1', '5', '20', '60', '200'].includes(speed) ? speed : 'x'} onChange={(v) => v !== 'x' && setSpeed(v)} options={[{ value: '1', label: '1×' }, { value: '5', label: '5×' }, { value: '20', label: '20×' }, { value: '60', label: '60×' }, { value: '200', label: '200×' }, ...(['1', '5', '20', '60', '200'].includes(speed) ? [] : [{ value: 'x' as const, label: `${Math.round(parseFloat(speed))}×` }])]} />
          <b style={{ fontVariantNumeric: 'tabular-nums' }}>{clockDuration(t)} / {clockDuration(total)}</b>
        </div>
      </div>
    </Modal>
  );
}
