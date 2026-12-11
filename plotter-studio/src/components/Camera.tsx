import { useEffect, useRef, useState } from 'react';
import { Card, Btn, download, safeName } from './ui';
import { useStore } from '../store';
import { clockDuration } from '../lib/geom';
import { Camera, Video, Square, SwitchCamera } from 'lucide-react';

/** Records the plotter with the phone/PC camera, burning in a progress overlay. */
export function CameraRecorder() {
  const video = useRef<HTMLVideoElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const [stream, setStream] = useState<MediaStream | null>(null);
  const [facing, setFacing] = useState<'environment' | 'user'>('environment');
  const [rec, setRec] = useState<MediaRecorder | null>(null);
  const [recStart, setRecStart] = useState(0);
  const job = useStore((s) => s.job);
  const status = useStore((s) => s.status);
  const jobRef = useRef(job); jobRef.current = job;
  const stRef = useRef(status); stRef.current = status;

  const start = async (f = facing) => {
    try {
      stream?.getTracks().forEach((t) => t.stop());
      const s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: f, width: { ideal: 1920 }, height: { ideal: 1080 } }, audio: false });
      setStream(s);
    } catch (e) { useStore.getState().toast('Kamera açılamadı: ' + (e as Error).message, 'err'); }
  };
  useEffect(() => () => stream?.getTracks().forEach((t) => t.stop()), [stream]);
  useEffect(() => { if (stream && video.current) { video.current.srcObject = stream; video.current.play().catch(() => {}); } }, [stream]);
  useEffect(() => {
    if (!stream) return;
    let raf = 0;
    const draw = () => {
      const v = video.current, c = canvas.current;
      if (v && c && v.videoWidth) {
        if (c.width !== v.videoWidth) { c.width = v.videoWidth; c.height = v.videoHeight; }
        const ctx = c.getContext('2d')!;
        ctx.drawImage(v, 0, 0);
        const j = jobRef.current, st = stRef.current;
        const s = c.width / 1280;
        ctx.fillStyle = 'rgba(10,12,18,.72)';
        ctx.beginPath(); ctx.roundRect(24 * s, c.height - 110 * s, 560 * s, 86 * s, 18 * s); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.font = `700 ${26 * s}px Inter, system-ui, sans-serif`;
        const pct = j ? (j.mode === 'upload' ? j.acked : (j.acked / Math.max(1, j.total)) * 100) : 0;
        ctx.fillText(j ? `${j.name}  •  %${Math.round(pct)}` : 'Plotter Studio', 44 * s, c.height - 68 * s);
        ctx.font = `500 ${18 * s}px Inter, system-ui, sans-serif`; ctx.fillStyle = 'rgba(255,255,255,.75)';
        const el = j ? (Date.now() - j.startedAt) / 1000 : 0;
        ctx.fillText(`${st?.state ?? '—'}  •  ${clockDuration(el)}  •  X ${(st?.wpos?.[0] ?? 0).toFixed(1)}  Y ${(st?.wpos?.[1] ?? 0).toFixed(1)}`, 44 * s, c.height - 40 * s);
        const g = ctx.createLinearGradient(0, 0, 560 * s, 0); g.addColorStop(0, '#8b7bff'); g.addColorStop(1, '#3dd6f5');
        ctx.fillStyle = g; ctx.fillRect(24 * s, c.height - 28 * s, (560 * s * pct) / 100, 4 * s);
      }
      raf = requestAnimationFrame(draw);
    };
    raf = requestAnimationFrame(draw);
    return () => cancelAnimationFrame(raf);
  }, [stream]);

  const record = () => {
    const c = canvas.current!;
    const types = ['video/mp4;codecs=avc1', 'video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm'];
    const type = types.find((x) => MediaRecorder.isTypeSupported(x)) ?? '';
    const mr = new MediaRecorder(c.captureStream(30), type ? { mimeType: type, videoBitsPerSecond: 8_000_000 } : undefined);
    const chunks: Blob[] = [];
    mr.ondataavailable = (e) => e.data.size && chunks.push(e.data);
    mr.onstop = () => { download(`${safeName(jobRef.current?.name ?? 'plotter')}-kamera.${type.includes('mp4') ? 'mp4' : 'webm'}`, new Blob(chunks, { type: type || 'video/webm' })); setRec(null); };
    mr.start(1000); setRec(mr); setRecStart(Date.now());
  };
  const [, tick] = useState(0);
  useEffect(() => { if (!rec) return; const t = setInterval(() => tick((x) => x + 1), 1000); return () => clearInterval(t); }, [rec]);

  return (
    <Card title="Kamera ile kaydet" icon={<Camera size={15} />} actions={stream ? <Btn size="sm" icon={<SwitchCamera size={14} />} onClick={() => { const f = facing === 'environment' ? 'user' : 'environment'; setFacing(f); start(f); }} title="Kamera değiştir" /> : null}>
      {!stream ? (
        <div className="empty" style={{ padding: 20 }}><Video size={30} /><h4>Çizimi videoya al</h4><p>Telefonu makinenin üstüne koy; ilerleme, süre ve konum videonun üstüne otomatik yazılır. Videoyu sonra paylaşabilir veya inceleyebilirsin.</p><Btn variant="soft" icon={<Camera size={16} />} onClick={() => start()}>Kamerayı aç</Btn></div>
      ) : (
        <>
          <div className="video-wrap"><video ref={video} muted playsInline style={{ position: 'absolute', width: 2, height: 2, opacity: 0, pointerEvents: 'none' }} /><canvas ref={canvas} /></div>
          <div className="row" style={{ marginTop: 10 }}>
            {rec ? <Btn variant="danger" icon={<Square size={15} />} onClick={() => rec.stop()}><span className="rec-dot" /> Kaydı bitir • {clockDuration((Date.now() - recStart) / 1000)}</Btn>
              : <Btn variant="primary" icon={<Video size={15} />} onClick={record}>Kaydı başlat</Btn>}
            <Btn variant="ghost" onClick={() => { rec?.stop(); stream.getTracks().forEach((t) => t.stop()); setStream(null); }}>Kamerayı kapat</Btn>
          </div>
        </>
      )}
    </Card>
  );
}
