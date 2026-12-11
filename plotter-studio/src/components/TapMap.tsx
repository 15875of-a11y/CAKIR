import { useMemo, useRef, useState } from 'react';
import { useStore, paperSize, buildGroups } from '../store';
import { Card, Toggle } from './ui';
import { runSmall, penUpCmd, penDownCmd } from '../lib/jobs';
import { paperToMachine, machineToPaper } from '../lib/gcode';
import { MousePointerClick } from 'lucide-react';

/** Kâğıt haritası: dokunulan yere kalem kalkık gider. Çizim ve kafanın anlık konumu görünür. */
export function TapMap() {
  const conn = useStore((s) => s.conn);
  const status = useStore((s) => s.status);
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const m = useStore((s) => s.machine());
  const [pw, ph] = paperSize(project);
  const [target, setTarget] = useState<[number, number] | null>(null);
  const [lower, setLower] = useState(false);
  const [feed, setFeed] = useState(0);
  const svg = useRef<SVGSVGElement>(null);
  const groups = useMemo(() => buildGroups(project.objects, pens), [project.objects, pens]);
  const toM = paperToMachine(m, pw, ph);
  const toP = machineToPaper(m, pw, ph);
  const pos = status?.wpos ?? status?.mpos;
  const head = pos ? toP(pos[0], pos[1]) : null;
  const pad = 8;

  const go = async (e: React.PointerEvent<SVGSVGElement>) => {
    const el = svg.current;
    if (!el || !conn) { useStore.getState().toast('Önce makineye bağlan', 'err'); return; }
    const pt = el.createSVGPoint();
    pt.x = e.clientX; pt.y = e.clientY;
    const p = pt.matrixTransform(el.getScreenCTM()!.inverse());
    const x = Math.min(pw, Math.max(0, p.x)), y = Math.min(ph, Math.max(0, p.y));
    setTarget([x, y]);
    setFeed((n) => n + 1);
    let [X, Y] = toM(x, y);
    X = Math.min(m.bedW, Math.max(0, X)); Y = Math.min(m.bedH, Math.max(0, Y));
    await runSmall(`G90\n${penUpCmd(m)}\nG0 X${X.toFixed(2)} Y${Y.toFixed(2)}${lower ? '\n' + penDownCmd(m) : ''}`);
  };

  const pathD = (pts: [number, number][]) => pts.map((q, i) => `${i ? 'L' : 'M'}${q[0].toFixed(1)} ${q[1].toFixed(1)}`).join('');
  const tm = target ? toM(target[0], target[1]) : null;

  return (
    <Card title="Dokun, oraya gitsin" icon={<MousePointerClick size={15} />}>
      <p className="small dim" style={{ margin: '0 0 10px' }}>
        Kâğıtta bir yere dokun: kalem kalkar ve kafa oraya gider. Çizimin soluk görünür; mavi nokta kafanın şu anki yeri.
      </p>
      <div className="tapmap">
        <svg ref={svg} viewBox={`${-pad} ${-pad} ${pw + pad * 2} ${ph + pad * 2}`} onPointerDown={go} style={{ touchAction: 'none' }}>
          <rect x={0} y={0} width={pw} height={ph} rx={2} className="tm-paper" />
          {Array.from({ length: Math.floor(pw / 10) }, (_, i) => <line key={'v' + i} x1={(i + 1) * 10} y1={0} x2={(i + 1) * 10} y2={ph} className="tm-grid" />)}
          {Array.from({ length: Math.floor(ph / 10) }, (_, i) => <line key={'h' + i} x1={0} y1={(i + 1) * 10} x2={pw} y2={(i + 1) * 10} className="tm-grid" />)}
          {groups.map((g) => g.paths.map((pth, i) => <path key={g.penId + i} d={pathD(pth as [number, number][])} stroke={g.color} className="tm-path" />))}
          {target && <g key={feed} className="tm-target"><circle cx={target[0]} cy={target[1]} r={4} /><circle cx={target[0]} cy={target[1]} r={1.2} className="dot" /></g>}
          {head && <circle cx={head[0]} cy={head[1]} r={2.6} className="tm-head" />}
        </svg>
      </div>
      <div className="row wrap" style={{ marginTop: 8, justifyContent: 'space-between' }}>
        <span className="small dim">
          {tm ? <>Hedef: <code>X{tm[0].toFixed(1)} Y{tm[1].toFixed(1)}</code></> : 'Henüz dokunmadın'}
          {pos && <> • Kafa: <code>X{pos[0].toFixed(1)} Y{pos[1].toFixed(1)}</code></>}
        </span>
      </div>
      <Toggle label="Varınca kalemi indir" hint="kapalıyken kalem yukarıda bekler" checked={lower} onChange={setLower} />
    </Card>
  );
}
