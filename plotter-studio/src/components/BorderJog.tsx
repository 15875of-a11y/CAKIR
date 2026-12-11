import { useMemo } from 'react';
import { useStore, paperSize, buildGroups } from '../store';
import { Btn } from './ui';
import { runSmall, penUpCmd, penDownCmd } from '../lib/jobs';
import { paperToMachine } from '../lib/gcode';
import { ArrowUp, ArrowDown, ArrowLeft, ArrowRight, ArrowUpLeft, ArrowUpRight, ArrowDownLeft, ArrowDownRight, Crosshair, Dot, Frame } from 'lucide-react';

/** Çizimin köşelerine/kenarlarına/ortasına git (kalem yukarı), çizim çerçevesini dolaş, nokta koy. */
export function BorderJog() {
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const m = useStore((s) => s.machine());
  const [pw, ph] = paperSize(project);
  const b = useMemo(() => {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const g of buildGroups(project.objects, pens)) for (const pth of g.paths) for (const [x, y] of pth) {
      if (x < x0) x0 = x; if (y < y0) y0 = y; if (x > x1) x1 = x; if (y > y1) y1 = y;
    }
    return x0 === Infinity ? null : { x0, y0, x1, y1 };
  }, [project.objects, pens]);
  const toM = paperToMachine(m, pw, ph);
  const clamp = ([X, Y]: [number, number]): [number, number] => [Math.min(m.bedW, Math.max(0, X)), Math.min(m.bedH, Math.max(0, Y))];
  const at = (fx: number, fy: number) => clamp(toM(b!.x0 + (b!.x1 - b!.x0) * fx, b!.y0 + (b!.y1 - b!.y0) * fy));
  const go = (fx: number, fy: number) => { const [X, Y] = at(fx, fy); runSmall(`G90\n${penUpCmd(m)}\nG0 X${X.toFixed(2)} Y${Y.toFixed(2)}`); };
  const frame = () => {
    const pts = [at(0, 0), at(1, 0), at(1, 1), at(0, 1), at(0, 0)];
    runSmall(['G90', penUpCmd(m), ...pts.map(([X, Y], i) => `${i ? 'G1' : 'G0'} X${X.toFixed(2)} Y${Y.toFixed(2)}${i ? ` F${m.travelFeed}` : ''}`)].join('\n'));
  };
  const dot = () => runSmall(`${penDownCmd(m)}\nG4 P${Math.max(0.3, m.penDownDelay)}\n${penUpCmd(m)}\nG4 P${Math.max(0.2, m.penUpDelay)}`);
  // ekranda üst = kâğıdın üstü (fy=0)
  const cells: [number, number, JSX.Element, string][] = [
    [0, 0, <ArrowUpLeft size={18} />, 'Sol üst köşe'], [0.5, 0, <ArrowUp size={18} />, 'Üst kenar ortası'], [1, 0, <ArrowUpRight size={18} />, 'Sağ üst köşe'],
    [0, 0.5, <ArrowLeft size={18} />, 'Sol kenar ortası'], [0.5, 0.5, <Crosshair size={18} />, 'Çizimin ortası'], [1, 0.5, <ArrowRight size={18} />, 'Sağ kenar ortası'],
    [0, 1, <ArrowDownLeft size={18} />, 'Sol alt köşe'], [0.5, 1, <ArrowDown size={18} />, 'Alt kenar ortası'], [1, 1, <ArrowDownRight size={18} />, 'Sağ alt köşe'],
  ];
  return (
    <div>
      <div className="field-label" style={{ marginBottom: 8 }}>Çizimin kenarlarına git</div>
      <div className="row" style={{ alignItems: 'flex-start', gap: 16, flexWrap: 'wrap' }}>
        <div className="jog border-jog">
          {cells.map(([fx, fy, ic, t]) => <button key={t} disabled={!b} onClick={() => go(fx, fy)} title={t} className={fx === 0.5 && fy === 0.5 ? 'center' : ''}>{ic}</button>)}
        </div>
        <div style={{ flex: 1, minWidth: 180, display: 'grid', gap: 8 }}>
          <p className="small dim" style={{ margin: 0 }}>
            {b ? `Çizim: ${(b.x1 - b.x0).toFixed(1)} × ${(b.y1 - b.y0).toFixed(1)} mm. Kalem yukarıda gider; kâğıdın doğru yerde olduğunu kontrol et.` : 'Stüdyo’da çizim yok.'}
          </p>
          <div className="row wrap">
            <Btn size="sm" variant="soft" icon={<Frame size={14} />} disabled={!b} onClick={frame} title="Kalem yukarıda çizimin çevresini dolaşır">Çizim çerçevesi</Btn>
            <Btn size="sm" variant="soft" icon={<Dot size={14} />} onClick={dot} title="Kalemi indirip kaldırır: kâğıda nokta koyar">Nokta koy</Btn>
          </div>
        </div>
      </div>
    </div>
  );
}
