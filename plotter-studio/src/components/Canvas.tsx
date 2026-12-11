import React, { memo, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { useStore, paperSize } from '../store';
import { localGeo, objMatrix, objCorners, pathD, worldPaths, type Obj } from '../lib/objects';
import { machineToPaper, paperToMachine } from '../lib/gcode';
import { runSmall, penUpCmd } from '../lib/jobs';
import { Btn } from './ui';
import { Maximize, ZoomIn, ZoomOut, Grid3x3, Route, PenLine, Undo2, Redo2 } from 'lucide-react';

type Drag =
  | { t: 'move'; id: string; sx: number; sy: number; ox: number; oy: number }
  | { t: 'scale'; id: string; cx: number; cy: number; d0: number; s0: number; x0: number; y0: number; w: number; h: number }
  | { t: 'rot'; id: string; cx: number; cy: number; a0: number; r0: number }
  | { t: 'pan'; sx: number; sy: number; cx: number; cy: number }
  | null;

const ObjPath = memo(function ObjPath({ o, penW, color, realistic, selected }: { o: Obj; penW: number; color: string; realistic: boolean; selected: boolean }) {
  const geo = localGeo(o, penW);
  const d = useMemo(() => pathD(geo.paths, 2), [geo]);
  const m = objMatrix(o, geo);
  const sw = realistic ? penW / o.scale : undefined;
  return (
    <g transform={`matrix(${m.join(' ')})`} opacity={o.visible ? 1 : 0.15}>
      <path d={d} fill="none" stroke={color} strokeWidth={sw ?? 1.1} strokeLinecap="round" strokeLinejoin="round"
        vectorEffect={realistic ? undefined : 'non-scaling-stroke'} style={selected ? { filter: 'drop-shadow(0 0 0.6px rgba(110,92,255,.6))' } : undefined} />
    </g>
  );
});

export function Canvas({ onReady }: { onReady?: (fit: () => void) => void }) {
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const selectedId = useStore((s) => s.selectedId);
  const prefs = useStore((s) => s.prefs);
  const result = useStore((s) => s.result);
  const status = useStore((s) => s.status);
  const conn = useStore((s) => s.conn);
  const machine = useStore((s) => s.machine());
  const { select, updateObj, commit, setPrefs, undo, redo } = useStore.getState();
  const [pw, ph] = paperSize(project);
  const wrap = useRef<HTMLDivElement>(null);
  const svgRef = useRef<SVGSVGElement>(null);
  const [size, setSize] = useState({ w: 800, h: 600 });
  const [view, setView] = useState({ cx: pw / 2, cy: ph / 2, z: 2 });
  const drag = useRef<Drag>(null);
  const pointers = useRef(new Map<number, { x: number; y: number }>());
  const pinch = useRef<{ d: number; z: number; mx: number; my: number; cx: number; cy: number } | null>(null);
  const [guides, setGuides] = useState<{ v?: number; h?: number }>({});
  const [cursor, setCursor] = useState<[number, number] | null>(null);
  // Düzenle / Şeklin başına git / Dokunulan yere git
  const [jogMode, setJogMode] = useState<'edit' | 'figure' | 'click'>('edit');
  const [jogTarget, setJogTarget] = useState<[number, number] | null>(null);
  const tap = useRef<{ x: number; y: number; mx: number; my: number; oid: string | null } | null>(null);

  useLayoutEffect(() => {
    const el = wrap.current!;
    const ro = new ResizeObserver(() => setSize({ w: el.clientWidth, h: el.clientHeight }));
    ro.observe(el);
    setSize({ w: el.clientWidth, h: el.clientHeight });
    return () => ro.disconnect();
  }, []);

  const fit = useCallback(() => {
    const el = wrap.current; if (!el) return;
    const mobile = el.clientWidth < 700;
    const z = Math.min((el.clientWidth - (mobile ? 24 : 80)) / pw, (el.clientHeight - (mobile ? 130 : 120)) / ph);
    setView({ cx: pw / 2, cy: ph / 2 + (mobile ? 6 : 4) / z * 4, z: Math.max(0.2, z) });
  }, [pw, ph]);
  useEffect(() => { fit(); }, [fit, size.w > 0 && size.h > 0]); // eslint-disable-line
  useEffect(() => { onReady?.(fit); }, [fit, onReady]);

  const vb = { x: view.cx - size.w / 2 / view.z, y: view.cy - size.h / 2 / view.z, w: size.w / view.z, h: size.h / view.z };
  const toMm = (cx: number, cy: number): [number, number] => {
    const r = svgRef.current!.getBoundingClientRect();
    return [vb.x + (cx - r.left) / view.z, vb.y + (cy - r.top) / view.z];
  };
  const zoomAt = (factor: number, clientX?: number, clientY?: number) => {
    setView((v) => {
      const z = Math.min(60, Math.max(0.15, v.z * factor));
      if (clientX === undefined || !svgRef.current) return { ...v, z };
      const r = svgRef.current.getBoundingClientRect();
      const mx = v.cx - size.w / 2 / v.z + (clientX - r.left) / v.z, my = v.cy - size.h / 2 / v.z + (clientY! - r.top) / v.z;
      return { z, cx: mx - (mx - v.cx) * (v.z / z), cy: my - (my - v.cy) * (v.z / z) };
    });
  };
  useEffect(() => {
    const el = svgRef.current!;
    const wh = (e: WheelEvent) => {
      e.preventDefault();
      const isWheel = e.deltaMode !== 0 || (Math.abs(e.deltaX) < 1 && Math.abs(e.deltaY) >= 40 && !e.shiftKey);
      if (e.ctrlKey || e.metaKey) zoomAt(Math.exp(-e.deltaY * 0.01), e.clientX, e.clientY);
      else if (isWheel) zoomAt(Math.exp(-Math.sign(e.deltaY) * 0.16), e.clientX, e.clientY);
      else setView((v) => ({ ...v, cx: v.cx + (e.shiftKey ? e.deltaY : e.deltaX) / v.z, cy: v.cy + (e.shiftKey ? 0 : e.deltaY) / v.z }));
    };
    el.addEventListener('wheel', wh, { passive: false });
    return () => el.removeEventListener('wheel', wh);
  });

  const penOf = (o: Obj) => pens.find((p) => p.id === o.penId) ?? pens[0];
  const sel = project.objects.find((o) => o.id === selectedId) ?? null;

  const onDown = (e: React.PointerEvent) => {
    (e.target as Element).setPointerCapture?.(e.pointerId);
    pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.current.size === 2) {
      const [a, b] = [...pointers.current.values()];
      pinch.current = { d: Math.hypot(a.x - b.x, a.y - b.y), z: view.z, mx: (a.x + b.x) / 2, my: (a.y + b.y) / 2, cx: view.cx, cy: view.cy };
      if (drag.current && drag.current.t !== 'pan') commit();
      drag.current = null;
      return;
    }
    const [mx, my] = toMm(e.clientX, e.clientY);
    if (jogMode !== 'edit' && e.button === 0) {
      tap.current = { x: e.clientX, y: e.clientY, mx, my, oid: (e.target as Element).closest('[data-oid]')?.getAttribute('data-oid') ?? null };
      drag.current = { t: 'pan', sx: e.clientX, sy: e.clientY, cx: view.cx, cy: view.cy };
      return;
    }
    const t = (e.target as Element).closest('[data-h]') as SVGElement | null;
    const h = t?.dataset.h;
    if (h && sel && !sel.locked) {
      const g = localGeo(sel, penOf(sel).width);
      const cx = sel.x + (g.w * sel.scale) / 2, cy = sel.y + (g.h * sel.scale) / 2;
      if (h === 'rot') drag.current = { t: 'rot', id: sel.id, cx, cy, a0: Math.atan2(my - cy, mx - cx), r0: sel.rotation };
      else drag.current = { t: 'scale', id: sel.id, cx, cy, d0: Math.hypot(mx - cx, my - cy), s0: sel.scale, x0: sel.x, y0: sel.y, w: g.w, h: g.h };
      return;
    }
    const oid = (e.target as Element).closest('[data-oid]')?.getAttribute('data-oid');
    if (oid && e.button !== 1) {
      const o = project.objects.find((x) => x.id === oid)!;
      select(oid);
      if (!o.locked) drag.current = { t: 'move', id: oid, sx: mx, sy: my, ox: o.x, oy: o.y };
      return;
    }
    if (e.button === 0 && e.pointerType === 'mouse') select(null);
    else if (e.pointerType !== 'mouse' && !oid) select(null);
    drag.current = { t: 'pan', sx: e.clientX, sy: e.clientY, cx: view.cx, cy: view.cy };
  };

  const onMove = (e: React.PointerEvent) => {
    if (pointers.current.has(e.pointerId)) pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    const [mx, my] = svgRef.current ? toMm(e.clientX, e.clientY) : [0, 0];
    setCursor([mx, my]);
    if (pinch.current && pointers.current.size === 2) {
      const [a, b] = [...pointers.current.values()];
      const p = pinch.current;
      const z = Math.min(60, Math.max(0.15, (p.z * Math.hypot(a.x - b.x, a.y - b.y)) / p.d));
      const nmx = (a.x + b.x) / 2, nmy = (a.y + b.y) / 2;
      setView({ z, cx: p.cx - (nmx - p.mx) / z, cy: p.cy - (nmy - p.my) / z });
      return;
    }
    const d = drag.current;
    if (!d) return;
    if (d.t === 'pan') { setView((v) => ({ ...v, cx: d.cx - (e.clientX - d.sx) / v.z, cy: d.cy - (e.clientY - d.sy) / v.z })); return; }
    const o = project.objects.find((x) => x.id === d.id);
    if (!o) return;
    if (d.t === 'move') {
      let nx = d.ox + (mx - d.sx), ny = d.oy + (my - d.sy);
      const g = localGeo(o, penOf(o).width);
      const w = g.w * o.scale, h = g.h * o.scale;
      const gd: { v?: number; h?: number } = {};
      if (prefs.snap && !e.altKey) {
        const th = 6 / view.z;
        const cxs = [pw / 2], cys = [ph / 2];
        if (Math.abs(nx + w / 2 - cxs[0]) < th) { nx = cxs[0] - w / 2; gd.v = cxs[0]; }
        if (Math.abs(ny + h / 2 - cys[0]) < th) { ny = cys[0] - h / 2; gd.h = cys[0]; }
        if (Math.abs(nx) < th) nx = 0; if (Math.abs(ny) < th) ny = 0;
        if (Math.abs(nx + w - pw) < th) nx = pw - w; if (Math.abs(ny + h - ph) < th) ny = ph - h;
        if (!e.shiftKey) { nx = Math.round(nx * 10) / 10; ny = Math.round(ny * 10) / 10; }
      }
      setGuides(gd);
      updateObj(o.id, { x: nx, y: ny }, false);
    } else if (d.t === 'scale') {
      const s = Math.max(0.01, (d.s0 * Math.hypot(mx - d.cx, my - d.cy)) / Math.max(0.001, d.d0));
      updateObj(o.id, { scale: s, x: d.cx - (d.w * s) / 2, y: d.cy - (d.h * s) / 2 }, false);
    } else if (d.t === 'rot') {
      let r = d.r0 + ((Math.atan2(my - d.cy, mx - d.cx) - d.a0) * 180) / Math.PI;
      r = ((r % 360) + 540) % 360 - 180;
      if (e.shiftKey || prefs.snap) { const sn = Math.round(r / 15) * 15; if (e.shiftKey || Math.abs(sn - r) < 3) r = sn; }
      updateObj(o.id, { rotation: Math.round(r * 10) / 10 }, false);
    }
  };
  const jogTo = async (x: number, y: number) => {
    if (!conn) { useStore.getState().toast('Önce Makine sayfasından bağlan', 'err'); return; }
    let [X, Y] = paperToMachine(machine, pw, ph)(x, y);
    X = Math.min(machine.bedW, Math.max(0, X)); Y = Math.min(machine.bedH, Math.max(0, Y));
    setJogTarget(machineToPaper(machine, pw, ph)(X, Y));
    await runSmall(`G90\n${penUpCmd(machine)}\nG0 X${X.toFixed(2)} Y${Y.toFixed(2)}`);
  };
  const onUp = (e: React.PointerEvent) => {
    const tp = tap.current;
    tap.current = null;
    if (tp && pointers.current.size <= 1 && Math.hypot(e.clientX - tp.x, e.clientY - tp.y) < 8) {
      if (jogMode === 'click') jogTo(tp.mx, tp.my);
      else if (tp.oid) {
        const o = project.objects.find((x) => x.id === tp.oid);
        const first = o ? worldPaths(o, penOf(o)?.width ?? 0.5).find((q) => q.length)?.[0] : undefined;
        if (o) select(o.id);
        if (first) jogTo(first[0], first[1]);
      } else useStore.getState().toast('Bir şekle dokun: makine o şeklin başlangıç noktasına gider', 'info');
    }
    pointers.current.delete(e.pointerId);
    if (pointers.current.size < 2) pinch.current = null;
    if (drag.current && drag.current.t !== 'pan') commit();
    drag.current = null;
    setGuides({});
  };

  const toP = machineToPaper(machine, pw, ph);
  const ba = toP(0, 0), bb = toP(machine.bedW, machine.bedH);
  const bed = { x: Math.min(ba[0], bb[0]), y: Math.min(ba[1], bb[1]), w: Math.abs(bb[0] - ba[0]), h: Math.abs(bb[1] - ba[1]) };
  const margin = project.gen.margin;
  const hs = 7 / view.z;

  const travelD = useMemo(() => {
    if (!prefs.showTravel || !result) return '';
    let s = '';
    for (const g of result.sim) if (!g.down && (g.x0 !== g.x1 || g.y0 !== g.y1)) s += `M${g.x0.toFixed(1)} ${g.y0.toFixed(1)}L${g.x1.toFixed(1)} ${g.y1.toFixed(1)}`;
    return s;
  }, [prefs.showTravel, result]);

  const head = conn && status ? toP(status.wpos?.[0] ?? status.mpos[0], status.wpos?.[1] ?? status.mpos[1]) : null;
  const gridLines = useMemo(() => {
    const out: React.ReactNode[] = [];
    for (let x = 10; x < pw; x += 10) out.push(<line key={'x' + x} x1={x} y1={0} x2={x} y2={ph} className={x % 50 === 0 ? 'g5' : 'g1'} />);
    for (let y = 10; y < ph; y += 10) out.push(<line key={'y' + y} x1={0} y1={y} x2={pw} y2={y} className={y % 50 === 0 ? 'g5' : 'g1'} />);
    return out;
  }, [pw, ph]);

  return (
    <div className="stage" ref={wrap}>
      <svg ref={svgRef} className={`canvas${jogMode !== 'edit' ? ' jog-mode' : ''}`} viewBox={`${vb.x} ${vb.y} ${vb.w} ${vb.h}`} onPointerDown={onDown} onPointerMove={onMove} onPointerUp={onUp} onPointerCancel={onUp} onPointerLeave={() => setCursor(null)}>
        <defs>
          <filter id="paperShadow" x="-10%" y="-10%" width="120%" height="125%"><feDropShadow dx="0" dy={3 / view.z} stdDeviation={10 / view.z} floodColor="#000" floodOpacity=".45" /></filter>
          <style>{`.g1{stroke:#0f172a;stroke-opacity:.05;stroke-width:${0.6 / view.z}}.g5{stroke:#6e5cff;stroke-opacity:.12;stroke-width:${0.8 / view.z}}`}</style>
        </defs>
        {prefs.showBed && <g>
          <rect x={bed.x} y={bed.y} width={bed.w} height={bed.h} rx={2} fill="rgba(139,123,255,0.035)" stroke="rgba(139,123,255,0.45)" strokeDasharray={`${4 / view.z} ${4 / view.z}`} strokeWidth={1 / view.z} />
          <text x={bed.x + 6 / view.z} y={bed.y - 6 / view.z} fontSize={11 / view.z} fill="rgba(139,123,255,0.8)">Makine alanı {machine.bedW}×{machine.bedH} mm</text>
          <circle cx={ba[0]} cy={ba[1]} r={5 / view.z} fill="#3dd6f5" />
          <text x={ba[0] + 8 / view.z} y={ba[1] + (ba[1] > bed.y + bed.h / 2 ? -8 : 16) / view.z} fontSize={11 / view.z} fill="#3dd6f5" fontWeight={600}>0,0</text>
        </g>}
        <rect x={0} y={0} width={pw} height={ph} fill="#fff" filter="url(#paperShadow)" />
        {prefs.showGrid && <g>{gridLines}</g>}
        {margin > 0 && <rect x={margin} y={margin} width={pw - 2 * margin} height={ph - 2 * margin} fill="none" stroke="#f43f5e" strokeOpacity={0.35} strokeDasharray={`${3 / view.z} ${3 / view.z}`} strokeWidth={0.8 / view.z} />}
        {project.objects.map((o) => { const p = penOf(o); return <ObjPath key={o.id} o={o} penW={p?.width ?? 0.5} color={p?.color ?? '#111'} realistic={prefs.realistic} selected={o.id === selectedId} />; })}
        {travelD && <path d={travelD} fill="none" stroke="#f43f5e" strokeOpacity={0.55} strokeWidth={0.7 / view.z} strokeDasharray={`${2 / view.z} ${2 / view.z}`} />}
        {project.objects.map((o) => {
          const c = objCorners(o, penOf(o)?.width ?? 0.5);
          return <polygon key={'h' + o.id} data-oid={o.id} points={c.map((p) => p.join(',')).join(' ')} fill="transparent" stroke="none" style={{ cursor: o.locked ? 'default' : 'move' }} />;
        })}
        {guides.v !== undefined && <line x1={guides.v} y1={-1000} x2={guides.v} y2={2000} stroke="#ec4899" strokeWidth={1 / view.z} />}
        {guides.h !== undefined && <line x1={-1000} y1={guides.h} x2={2000} y2={guides.h} stroke="#ec4899" strokeWidth={1 / view.z} />}
        {sel && (() => {
          const c = objCorners(sel, penOf(sel)?.width ?? 0.5);
          const top: [number, number] = [(c[0][0] + c[1][0]) / 2, (c[0][1] + c[1][1]) / 2];
          const cen: [number, number] = [(c[0][0] + c[2][0]) / 2, (c[0][1] + c[2][1]) / 2];
          const dir = [top[0] - cen[0], top[1] - cen[1]], L = Math.hypot(dir[0], dir[1]) || 1;
          const rh: [number, number] = [top[0] + (dir[0] / L) * 26 / view.z, top[1] + (dir[1] / L) * 26 / view.z];
          return (
            <g>
              <polygon points={c.map((p) => p.join(',')).join(' ')} fill="rgba(139,123,255,0.04)" stroke="#8b7bff" strokeWidth={1.4 / view.z} pointerEvents="none" />
              {!sel.locked && <>
                <line x1={top[0]} y1={top[1]} x2={rh[0]} y2={rh[1]} stroke="#8b7bff" strokeWidth={1.2 / view.z} />
                <circle data-h="rot" cx={rh[0]} cy={rh[1]} r={hs} fill="#fff" stroke="#8b7bff" strokeWidth={1.6 / view.z} style={{ cursor: 'grab' }} />
                {c.map((p, i) => <rect key={i} data-h={'s' + i} x={p[0] - hs} y={p[1] - hs} width={hs * 2} height={hs * 2} rx={hs * 0.35} fill="#fff" stroke="#8b7bff" strokeWidth={1.6 / view.z} style={{ cursor: i % 2 ? 'nesw-resize' : 'nwse-resize' }} />)}
              </>}
            </g>
          );
        })()}
        {jogTarget && jogMode !== 'edit' && <g pointerEvents="none">
          <line x1={jogTarget[0] - 8 / view.z} y1={jogTarget[1]} x2={jogTarget[0] + 8 / view.z} y2={jogTarget[1]} stroke="#8b7bff" strokeWidth={1.4 / view.z} />
          <line x1={jogTarget[0]} y1={jogTarget[1] - 8 / view.z} x2={jogTarget[0]} y2={jogTarget[1] + 8 / view.z} stroke="#8b7bff" strokeWidth={1.4 / view.z} />
        </g>}
        {head && <g pointerEvents="none">
          <circle cx={head[0]} cy={head[1]} r={9 / view.z} fill="rgba(61,214,245,.18)" stroke="#3dd6f5" strokeWidth={1.5 / view.z} />
          <circle cx={head[0]} cy={head[1]} r={2.5 / view.z} fill={(status?.mpos[2] ?? 5) < (machine.zUp + machine.zDown) / 2 ? '#f43f5e' : '#3dd6f5'} />
        </g>}
      </svg>
      <div className="stage-info">
        <span className="chip"><b>{project.paper === 'Özel' ? 'Özel' : project.paper}</b> {pw.toFixed(0)}×{ph.toFixed(0)} mm</span>
        {cursor && <span className="chip desk-only">X <b>{cursor[0].toFixed(1)}</b> Y <b>{cursor[1].toFixed(1)}</b></span>}
      </div>
      <div className="stage-modes" role="radiogroup" aria-label="Dokunma modu">
        {([['edit', 'Şekli düzenle'], ['figure', 'Şeklin başına git'], ['click', 'Dokunulan yere git']] as const).map(([k, l]) => (
          <label key={k} className={jogMode === k ? 'on' : ''}>
            <input type="radio" name="jogmode" checked={jogMode === k} onChange={() => setJogMode(k)} />{l}
          </label>
        ))}
      </div>
      <div className="stage-toolbar">
        <Btn size="sm" icon={<Undo2 size={16} />} onClick={undo} title="Geri al (Ctrl+Z)" />
        <Btn size="sm" icon={<Redo2 size={16} />} onClick={redo} title="Yinele (Ctrl+Y)" />
        <span className="vsep" />
        <Btn size="sm" icon={<ZoomOut size={16} />} onClick={() => zoomAt(1 / 1.25)} title="Uzaklaş" />
        <span className="zoom">{Math.round((view.z / 3.78) * 100)}%</span>
        <Btn size="sm" icon={<ZoomIn size={16} />} onClick={() => zoomAt(1.25)} title="Yakınlaş" />
        <Btn size="sm" icon={<Maximize size={16} />} onClick={fit} title="Sığdır" />
        <span className="vsep" />
        <Btn size="sm" className={prefs.showGrid ? 'active' : ''} icon={<Grid3x3 size={16} />} onClick={() => setPrefs({ showGrid: !prefs.showGrid })} title="Izgara" />
        <Btn size="sm" className={prefs.realistic ? 'active' : ''} icon={<PenLine size={16} />} onClick={() => setPrefs({ realistic: !prefs.realistic })} title="Gerçek kalem kalınlığı" />
        <Btn size="sm" className={prefs.showTravel ? 'active' : ''} icon={<Route size={16} />} onClick={() => setPrefs({ showTravel: !prefs.showTravel })} title="Boşta gidişleri göster" />
      </div>
    </div>
  );
}
