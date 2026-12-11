import { db } from '../db';
import { PEN_TYPES, penType, withPenType } from '../lib/penTypes';
import React, { useEffect, useMemo, useState } from 'react';
import { useStore, paperSize, PAPERS } from '../store';
import { Canvas } from '../components/Canvas';
import { Btn, Card, Field, Num, Seg, Slider, Toggle, Select, Stat } from '../components/ui';
import { addText, addShape, addImageFile, addSvgFile, addGcodeFile, uploadFont, fontNames, handleDrop } from '../lib/importers';
import { strokeFonts, layoutStrokeText } from '../lib/hershey';
import { localGeo, kindLabel, pathD, assets, type Obj, type GcodeAsset } from '../lib/objects';
import { advise } from '../lib/advisor';
import { formatDuration, fmt, compact, uid } from '../lib/geom';
import type { ImageMode } from '../lib/raster';
import {
  Type, Image as ImageIcon, Shapes, FileCode2, Square, Circle, Star, Heart, Hexagon, Spline, Minus, Grid3x3, Waves, Flower2,
  Eye, EyeOff, Lock, Unlock, Trash2, Copy, ChevronUp, ChevronDown, AlignCenterHorizontal, AlignCenterVertical, Expand, FlipHorizontal, FlipVertical,
  Clock, Ruler, PenTool, ArrowUpDown, Layers, Footprints, FileText, Navigation, Lightbulb, CheckCircle2, Info, AlertTriangle, XCircle, Play, Send, Download, Upload, RotateCcw, Sparkles, SlidersHorizontal, Plus,
} from 'lucide-react';

const kindIcon = (k: Obj['kind'], s = 15) => ({ text: <Type size={s} />, image: <ImageIcon size={s} />, svg: <Spline size={s} />, shape: <Shapes size={s} />, gcode: <FileCode2 size={s} /> }[k]);

export function Studio({ onSim, onSend, onDownload }: { onSim: () => void; onSend: () => void; onDownload: () => void }) {
  const [sheet, setSheet] = useState<'add' | 'layers' | 'props' | 'stats' | null>(null);
  const selectedId = useStore((s) => s.selectedId);
  useEffect(() => { if (selectedId && sheet !== null && sheet !== 'props') setSheet('props'); }, [selectedId]); // eslint-disable-line
  const [drag, setDrag] = useState(false);
  return (
    <div className="studio" onDragOver={(e) => { e.preventDefault(); setDrag(true); }} onDragLeave={() => setDrag(false)} onDrop={(e) => { e.preventDefault(); setDrag(false); handleDrop(e.dataTransfer.files); }}>
      <aside className={`side side-left ${sheet === 'add' || sheet === 'layers' ? 'sheet-open' : ''}`}>
        <div className="sheet-grip mobile-only" onClick={() => setSheet(null)} />
        {sheet !== 'layers' && <AddPanel />}
        {sheet !== 'add' && <LayersPanel />}
        <PaperPanel hideMobile={sheet === 'layers'} />
      </aside>
      <div style={{ position: 'relative', minHeight: 0, minWidth: 0, height: '100%' }}>
        <div className="sheet-tabs">
          {(['add', 'layers', 'props', 'stats'] as const).map((k) => (
            <Btn key={k} size="sm" variant={sheet === k ? 'primary' : 'soft'} onClick={() => setSheet(sheet === k ? null : k)}>{{ add: 'Ekle', layers: 'Katmanlar', props: 'Özellikler', stats: 'Süre & Çiz' }[k]}</Btn>
          ))}
        </div>
        <Canvas />
        {drag && <div className="welcome" style={{ background: 'rgba(139,123,255,.12)', border: '2px dashed var(--accent)', zIndex: 10 }}><div className="chip" style={{ fontSize: 15, padding: '10px 18px' }}><Upload size={18} /> Görsel, SVG veya G-code dosyasını bırak</div></div>}
      </div>
      <aside className={`side side-right ${sheet === 'props' || sheet === 'stats' ? 'sheet-open' : ''}`}>
        <div className="sheet-grip mobile-only" onClick={() => setSheet(null)} />
        {sheet !== 'stats' && <Inspector />}
        {sheet !== 'props' && <StatsPanel onSim={onSim} onSend={onSend} onDownload={onDownload} />}
      </aside>
    </div>
  );
}

/** Pen chooser + pen kind (tükenmez, jel…): the kind sets speed, wait and line width for that pen. */
function PenPicker({ penId, onPick }: { penId: string; onPick: (id: string) => void }) {
  const pens = useStore((s) => s.pens);
  const pen = pens.find((p) => p.id === penId) ?? pens[0];
  if (!pen) return null;
  const info = penType(pen.type);
  return (
    <>
      <div className="pen-pick">{pens.map((p) => <button key={p.id} className={`pen-chip ${p.id === pen.id ? 'sel' : ''}`} onClick={() => onPick(p.id)}><i style={{ background: p.color }} />{p.name}</button>)}</div>
      <div className="field-label" style={{ margin: '10px 0 6px' }}>Kalem türü</div>
      <div className="type-pick">{PEN_TYPES.map((t) => <button key={t.value} className={t.value === pen.type ? 'sel' : ''} onClick={async () => { const st = useStore.getState(); await st.savePen(withPenType(pen, t.value)); st.toast(`${t.label}: ${t.feed} mm/dk hız, ${t.width} mm çizgi`, 'ok'); }}>{t.short}</button>)}</div>
      <p className="small dim" style={{ margin: '6px 0 0' }}>{info.tip} • {pen.drawFeed ?? info.feed} mm/dk • {pen.width} mm</p>
    </>
  );
}

function AddPanel() {
  const shapes: [Parameters<typeof addShape>[0], React.ReactNode, string][] = [
    ['rect', <Square size={17} />, 'Dikdörtgen'], ['ellipse', <Circle size={17} />, 'Daire'], ['polygon', <Hexagon size={17} />, 'Çokgen'], ['star', <Star size={17} />, 'Yıldız'], ['heart', <Heart size={17} />, 'Kalp'],
    ['spiral', <Spline size={17} />, 'Spiral'], ['line', <Minus size={17} />, 'Çizgi'], ['grid', <Grid3x3 size={17} />, 'Izgara'], ['wave', <Waves size={17} />, 'Dalga'], ['flower', <Flower2 size={17} />, 'Çiçek'],
  ];
  const activePenId = useStore((s) => s.activePenId);
  return (
    <Card title="Ekle" icon={<Plus size={15} />}>
      <div className="field-label" style={{ marginBottom: 6 }}>Hangi kalemle?</div>
      <PenPicker penId={activePenId} onPick={(id) => { useStore.setState({ activePenId: id }); db.kv.put({ key: 'activePenId', value: id }); }} />
      <hr className="sep" />
      <div className="add-grid">
        <button className="add-tile" onClick={() => addText()}><span className="ic"><Type size={17} /></span><b>Yazı</b><span>Tek çizgi font</span></button>
        <button className="add-tile" onClick={() => addImageFile()}><span className="ic"><ImageIcon size={17} /></span><b>Fotoğraf</b><span>PNG, JPG, WEBP</span></button>
        <button className="add-tile" onClick={() => addSvgFile()}><span className="ic"><Spline size={17} /></span><b>SVG</b><span>Vektör çizim</span></button>
        <button className="add-tile" onClick={() => addGcodeFile()}><span className="ic"><FileCode2 size={17} /></span><b>G-code</b><span>Dosyadan yerleştir</span></button>
      </div>
      <div className="field-label" style={{ margin: '14px 0 8px' }}>Şekiller</div>
      <div className="shape-row">{shapes.map(([k, ic, t]) => <button key={k} title={t} onClick={() => addShape(k)}>{ic}</button>)}</div>
    </Card>
  );
}

function LayersPanel() {
  const objs = useStore((s) => s.project.objects);
  const sel = useStore((s) => s.selectedId);
  const pens = useStore((s) => s.pens);
  const { select, updateObj, removeObj, setObjects } = useStore.getState();
  const move = (id: string, d: number) => setObjects((os) => { const i = os.findIndex((o) => o.id === id), j = i + d; if (j < 0 || j >= os.length) return os; const c = os.slice(); [c[i], c[j]] = [c[j], c[i]]; return c; });
  return (
    <Card title={`Katmanlar (${objs.length})`} icon={<Layers size={15} />}>
      {!objs.length && <p className="dim small" style={{ margin: 0 }}>Henüz bir şey yok. Yukarıdan ekle veya dosyayı tuvale sürükle.</p>}
      <div className="layers">
        {[...objs].reverse().map((o) => {
          const pen = pens.find((p) => p.id === o.penId);
          return (
            <div key={o.id} className={`layer ${o.id === sel ? 'sel' : ''}`} onClick={() => select(o.id)}>
              <span className="lic">{kindIcon(o.kind)}</span>
              <span className="lname">{o.name}<small>{kindLabel[o.kind]}{o.kind === 'text' ? ' • ' + o.text.split('\n')[0].slice(0, 18) : ''}</small></span>
              <span className="pen-dot" style={{ background: pen?.color ?? '#999' }} title={pen?.name} />
              <span className="lact" onClick={(e) => e.stopPropagation()}>
                <Btn size="sm" icon={<ChevronUp size={14} />} onClick={() => move(o.id, 1)} title="Öne" />
                <Btn size="sm" icon={<ChevronDown size={14} />} onClick={() => move(o.id, -1)} title="Arkaya" />
                <Btn size="sm" icon={o.visible ? <Eye size={14} /> : <EyeOff size={14} />} onClick={() => updateObj(o.id, { visible: !o.visible })} title="Göster/gizle" />
                <Btn size="sm" icon={<Trash2 size={14} />} onClick={() => removeObj(o.id)} title="Sil" />
              </span>
            </div>
          );
        })}
      </div>
    </Card>
  );
}

function PaperPanel({ hideMobile }: { hideMobile?: boolean }) {
  const project = useStore((s) => s.project);
  const machines = useStore((s) => s.machines);
  const machineId = useStore((s) => s.machineId);
  const machine = useStore((s) => s.machine());
  const { setProject, set, saveMachine } = useStore.getState();
  if (hideMobile && window.innerWidth < 1020) return null;
  return (
    <Card title="Kâğıt" icon={<FileText size={15} />}>
      <div className="cols2">
        <Field label="Boyut"><Select value={project.paper} onChange={(v) => setProject({ paper: v })} options={Object.keys(PAPERS).map((k) => ({ value: k, label: k === 'Özel' ? 'Özel boyut' : `${k} · ${Math.round(PAPERS[k][0])}×${Math.round(PAPERS[k][1])}` }))} /></Field>
        <Field label="Yön"><Seg small value={project.orientation} onChange={(v) => setProject({ orientation: v })} options={[{ value: 'portrait', label: 'Dikey' }, { value: 'landscape', label: 'Yatay' }]} /></Field>
      </div>
      {project.paper === 'Özel' && <div className="cols2">
        <Field label="Genişlik"><Num value={project.customW ?? 210} onChange={(v) => setProject({ customW: v })} suffix="mm" min={10} /></Field>
        <Field label="Yükseklik"><Num value={project.customH ?? 297} onChange={(v) => setProject({ customH: v })} suffix="mm" min={10} /></Field>
      </div>}
      <div className="cols2">
        <Field label="Kâğıt X (makinede)" hint="ofset"><Num value={machine.paperX} onChange={(v) => saveMachine({ ...machine, paperX: v })} suffix="mm" /></Field>
        <Field label="Kâğıt Y (makinede)"><Num value={machine.paperY} onChange={(v) => saveMachine({ ...machine, paperY: v })} suffix="mm" /></Field>
      </div>
      <div className="cols2">
        <Field label="Kenar boşluğu"><Num value={project.gen.margin} onChange={(v) => setProject({ gen: { ...project.gen, margin: v } })} suffix="mm" min={0} max={60} /></Field>
        <Field label="Makine"><Select value={machineId} onChange={(v) => { set({ machineId: v }); }} options={machines.map((m) => ({ value: m.id, label: m.name }))} /></Field>
      </div>
    </Card>
  );
}

// ------------------------------------------------------------------ Inspector
function Inspector() {
  const o = useStore((s) => s.project.objects.find((x) => x.id === s.selectedId) ?? null);
  const pens = useStore((s) => s.pens);
  const project = useStore((s) => s.project);
  const { updateObj, removeObj, addObj, commit } = useStore.getState();
  if (!o) return (
    <Card title="Özellikler" icon={<SlidersHorizontal size={15} />}>
      <p className="dim small" style={{ margin: 0 }}>Düzenlemek için tuvalden veya katmanlardan bir nesne seç. <br /><br />
        <span className="kbd">Sürükle</span> taşı • <span className="kbd">Köşe</span> boyut • <span className="kbd">Üst tutamaç</span> döndür • <span className="kbd">Shift</span> 15° adım • <span className="kbd">Alt</span> mıknatıs kapalı • <span className="kbd">Del</span> sil • <span className="kbd">Ctrl+D</span> çoğalt • <span className="kbd">Oklar</span> 1 mm kaydır</p>
    </Card>
  );
  const pen = pens.find((p) => p.id === o.penId) ?? pens[0];
  const geo = localGeo(o, pen?.width ?? 0.5);
  const [pw, ph] = paperSize(project);
  const W = geo.w * o.scale, H = geo.h * o.scale;
  const up = (p: Partial<Obj>, c = true) => updateObj(o.id, p, c);
  const live = (p: Partial<Obj>) => updateObj(o.id, p, false);
  return (
    <>
      <Card title={kindLabel[o.kind]} icon={kindIcon(o.kind)} actions={<div className="row">
        <Btn size="sm" icon={o.locked ? <Lock size={14} /> : <Unlock size={14} />} onClick={() => up({ locked: !o.locked })} title="Kilitle" />
        <Btn size="sm" icon={<Copy size={14} />} onClick={() => addObj({ ...o, id: uid(), name: o.name + ' kopya', x: o.x + 8, y: o.y + 8 })} title="Çoğalt" />
        <Btn size="sm" icon={<Trash2 size={14} />} onClick={() => removeObj(o.id)} title="Sil" />
      </div>}>
        <Field label="Ad"><input className="input" value={o.name} onChange={(e) => up({ name: e.target.value }, false)} onBlur={commit} /></Field>
        <Field label="Kalem"><PenPicker penId={o.penId} onPick={(id) => { up({ penId: id }); useStore.setState({ activePenId: id }); }} /></Field>
        <div className="cols2">
          <Field label="X"><Num value={+o.x.toFixed(2)} onChange={(v) => up({ x: v })} suffix="mm" step={1} /></Field>
          <Field label="Y"><Num value={+o.y.toFixed(2)} onChange={(v) => up({ y: v })} suffix="mm" step={1} /></Field>
          <Field label="Genişlik"><Num value={+W.toFixed(2)} onChange={(v) => { const s = Math.max(0.001, v / geo.w); up({ scale: s, x: o.x + (W - geo.w * s) / 2, y: o.y + (H - geo.h * s) / 2 }); }} suffix="mm" min={0.5} /></Field>
          <Field label="Yükseklik"><Num value={+H.toFixed(2)} onChange={(v) => { const s = Math.max(0.001, v / geo.h); up({ scale: s, x: o.x + (W - geo.w * s) / 2, y: o.y + (H - geo.h * s) / 2 }); }} suffix="mm" min={0.5} /></Field>
        </div>
        <Slider label="Döndür" value={o.rotation} min={-180} max={180} step={1} suffix="°" onChange={(v) => live({ rotation: v })} onCommit={commit} />
        <div className="row wrap">
          <Btn size="sm" variant="soft" icon={<AlignCenterVertical size={14} />} onClick={() => up({ x: (pw - W) / 2 })}>Yatay ortala</Btn>
          <Btn size="sm" variant="soft" icon={<AlignCenterHorizontal size={14} />} onClick={() => up({ y: (ph - H) / 2 })}>Dikey ortala</Btn>
          <Btn size="sm" variant="soft" icon={<Expand size={14} />} onClick={() => { const m = Math.max(project.gen.margin, 10); const s = Math.min((pw - 2 * m) / geo.w, (ph - 2 * m) / geo.h); up({ scale: s, rotation: 0, x: (pw - geo.w * s) / 2, y: (ph - geo.h * s) / 2 }); }}>Kâğıda sığdır</Btn>
          <Btn size="sm" variant="soft" icon={<FlipHorizontal size={14} />} onClick={() => up({ flipX: !o.flipX })} title="Yatay aynala" />
          <Btn size="sm" variant="soft" icon={<FlipVertical size={14} />} onClick={() => up({ flipY: !o.flipY })} title="Dikey aynala" />
          {o.kind === 'gcode' && <Btn size="sm" variant="soft" icon={<RotateCcw size={14} />} onClick={() => up({ x: o.origX, y: o.origY, scale: 1, rotation: 0 })}>Orijinal konum</Btn>}
        </div>
      </Card>
      {o.kind === 'text' && <TextProps o={o} up={up} live={live} />}
      {o.kind === 'image' && <ImageProps o={o} up={up} live={live} />}
      {(o.kind === 'shape' || o.kind === 'svg') && <FillProps o={o} up={up} live={live} />}
      {o.kind === 'gcode' && <Card title="G-code bilgisi" icon={<FileCode2 size={15} />}><p className="small muted" style={{ margin: 0 }}>{geo.paths.length} çizgi • {fmt(W, 1)}×{fmt(H, 1)} mm<br />Kalem algılama: {(assets.get(o.assetId) as GcodeAsset | undefined)?.mode ?? '—'}</p><p className="small dim">Yapıştırdığın G-code kâğıt üzerinde gerçek konumunda gösterilir. Sürükleyerek taşı, köşeden büyüt/küçült; çıktı senin makine ayarlarınla yeniden üretilir.</p></Card>}
    </>
  );
}

type UpFn = (p: Partial<Obj>, c?: boolean) => void;

function FontPreview({ id }: { id: string }) {
  const d = useMemo(() => { const r = layoutStrokeText({ text: 'Çizim Ağış 123', fontId: id, size: 10, letterSpacing: 0.3, lineHeight: 1, align: 'left' }); return { d: pathD(r.paths, 1), w: r.w }; }, [id]);
  return <svg className="prev" viewBox={`-1 2 ${d.w + 2} 13`} preserveAspectRatio="xMinYMid meet"><path d={d.d} fill="none" stroke="currentColor" strokeWidth={0.7} strokeLinecap="round" /></svg>;
}

function TextProps({ o, up, live }: { o: Extract<Obj, { kind: 'text' }>; up: UpFn; live: (p: Partial<Obj>) => void }) {
  const { commit } = useStore.getState();
  const [ttf, setTtf] = useState<{ id: string; name: string }[]>([]);
  useEffect(() => { fontNames().then(setTtf); }, []);
  const fonts = strokeFonts();
  return (
    <Card title="Yazı" icon={<Type size={15} />}>
      <Field label="Metin"><textarea className="input" rows={3} value={o.text} onChange={(e) => live({ text: e.target.value })} onBlur={commit} placeholder="Yazını buraya yaz…" /></Field>
      <Field label="Font" hint="tek çizgi fontlar kalem için en iyisi">
        <div className="font-list">
          {fonts.map((f) => <div key={f.id} className={`font-item ${o.fontType === 'stroke' && o.fontId === f.id ? 'sel' : ''}`} onClick={() => up({ fontType: 'stroke', fontId: f.id })}><FontPreview id={f.id} /><span>{f.name}</span></div>)}
          {ttf.map((f) => <div key={f.id} className={`font-item ${o.fontId === f.id ? 'sel' : ''}`} onClick={() => up({ fontType: 'ttf', fontId: f.id, outline: true })}><b style={{ flex: 1, fontSize: 13 }}>{f.name}</b><span>TTF</span></div>)}
        </div>
        <Btn size="sm" variant="soft" icon={<Upload size={14} />} onClick={async () => { const id = await uploadFont(); if (id) { setTtf(await fontNames()); up({ fontType: 'ttf', fontId: id }); } }}>Kendi fontunu yükle (TTF/OTF)</Btn>
      </Field>
      <Field label="Hizalama"><Seg small value={o.align} onChange={(v) => up({ align: v })} options={[{ value: 'left', label: 'Sol' }, { value: 'center', label: 'Orta' }, { value: 'right', label: 'Sağ' }]} /></Field>
      <Slider label="Büyüklük (büyük harf yüksekliği)" value={o.size} min={2} max={80} step={0.5} suffix=" mm" onChange={(v) => live({ size: v })} onCommit={commit} />
      <Slider label="Harf aralığı" value={o.letterSpacing} min={-2} max={10} step={0.1} suffix=" mm" onChange={(v) => live({ letterSpacing: v })} onCommit={commit} />
      <Slider label="Satır aralığı" value={o.lineHeight} min={0.8} max={4} step={0.05} suffix="×" onChange={(v) => live({ lineHeight: v })} onCommit={commit} />
      <Slider label="Eğiklik (italik)" value={o.italic} min={-25} max={25} step={1} suffix="°" onChange={(v) => live({ italic: v })} onCommit={commit} />
      {o.fontType === 'stroke' && <>
        <Slider label="El yazısı doğallığı" value={o.jitter ?? 0} min={0} max={100} suffix="%" onChange={(v) => live({ jitter: v } as Partial<Obj>)} onCommit={commit} />
        {(o.jitter ?? 0) > 0 && <Btn size="sm" variant="soft" icon={<Sparkles size={14} />} onClick={() => up({ seed: Math.floor(Math.random() * 1e6) } as Partial<Obj>)} style={{ marginBottom: 12 }}>Yeniden karıştır</Btn>}
        <Slider label="Satır genişliği (otomatik kaydır)" value={o.wrap ?? 0} min={0} max={400} step={5} format={(v) => (v ? v + ' mm' : 'Kapalı')} onChange={(v) => live({ wrap: v } as Partial<Obj>)} onCommit={commit} />
      </>}
      {o.fontType === 'stroke' ? (
        <Slider label="Kalınlık (geçiş sayısı)" value={o.weight} min={1} max={5} step={1} format={(v) => ['İnce', 'Normal+', 'Kalın', 'Çok kalın', 'Ekstra'][v - 1]} onChange={(v) => live({ weight: v })} onCommit={commit} />
      ) : (<>
        <Toggle label="Dış hat" checked={o.outline} onChange={(v) => up({ outline: v })} />
        <Toggle label="İçini doldur" hint="harflerin içini tarar" checked={o.fill} onChange={(v) => up({ fill: v })} />
        {o.fill && <Slider label="Dolgu yoğunluğu" value={o.fillDensity} min={10} max={100} suffix="%" onChange={(v) => live({ fillDensity: v })} onCommit={commit} />}
      </>)}
    </Card>
  );
}

function FillProps({ o, up, live }: { o: Extract<Obj, { kind: 'shape' | 'svg' }>; up: UpFn; live: (p: Partial<Obj>) => void }) {
  const { commit } = useStore.getState();
  return (
    <Card title={o.kind === 'shape' ? 'Şekil' : 'SVG'} icon={<Shapes size={15} />}>
      {o.kind === 'shape' && <>
        <div className="cols2">
          <Field label="Genişlik (ham)"><Num value={o.w} onChange={(v) => up({ w: Math.max(1, v) })} suffix="mm" /></Field>
          <Field label="Yükseklik (ham)"><Num value={o.h} onChange={(v) => up({ h: Math.max(1, v) })} suffix="mm" /></Field>
        </div>
        {['polygon', 'star', 'grid', 'flower'].includes(o.shape) && <Slider label={o.shape === 'grid' ? 'Bölme' : o.shape === 'flower' ? 'Yaprak' : 'Köşe sayısı'} value={o.sides} min={3} max={24} onChange={(v) => live({ sides: v })} onCommit={commit} />}
        {['spiral', 'wave'].includes(o.shape) && <Slider label="Tur" value={o.turns} min={1} max={40} onChange={(v) => live({ turns: v })} onCommit={commit} />}
        {o.shape === 'rect' && <Slider label="Köşe yuvarlaklığı" value={o.radius} min={0} max={Math.min(o.w, o.h) / 2} step={0.5} suffix=" mm" onChange={(v) => live({ radius: v })} onCommit={commit} />}
      </>}
      <Toggle label="Dış hat" checked={o.outline} onChange={(v) => up({ outline: v })} />
      <Toggle label="Dolgu (tarama)" hint="kapalı alanları çizgilerle doldurur" checked={o.fill} onChange={(v) => up({ fill: v })} />
      {o.fill && <>
        <Slider label="Dolgu yüzdesi" value={o.fillDensity} min={5} max={100} suffix="%" onChange={(v) => live({ fillDensity: v })} onCommit={commit} />
        <Slider label="Tarama açısı" value={o.fillAngle} min={-90} max={90} suffix="°" onChange={(v) => live({ fillAngle: v })} onCommit={commit} />
      </>}
    </Card>
  );
}

function ImageProps({ o, up, live }: { o: Extract<Obj, { kind: 'image' }>; up: UpFn; live: (p: Partial<Obj>) => void }) {
  const { commit } = useStore.getState();
  const p = o.params;
  const set = (q: Partial<typeof p>, c = false) => (c ? up : live)({ params: { ...p, ...q } } as Partial<Obj>);
  const modes: { value: ImageMode; label: string; desc: string }[] = [
    { value: 'hatch', label: 'Tarama', desc: 'Siyah alanları paralel çizgilerle doldurur + duvar' },
    { value: 'crosshatch', label: 'Çapraz', desc: 'İki yönlü tarama, daha koyu dolgu' },
    { value: 'shade', label: 'Gölgeleme', desc: 'Fotoğraflar için: tonlara göre katmanlı tarama' },
    { value: 'outline', label: 'Dış hat', desc: 'Sadece kenar çizgileri (duvarlar)' },
    { value: 'wave', label: 'Dalga', desc: 'Satır satır dalgalı çizgi: koyu yerde dalga büyür' },
    { value: 'spiral', label: 'Spiral', desc: 'Tek parça spiral, tonla titreşir' },
    { value: 'stipple', label: 'Nokta', desc: 'Noktacık (stipple) efekti' },
  ];
  const mask = ['hatch', 'crosshatch', 'outline'].includes(p.mode);
  return (
    <Card title="Görsel → Çizim" icon={<Sparkles size={15} />}>
      <Field label="Çizim modu"><Select value={p.mode} onChange={(v) => set({ mode: v }, true)} options={modes.map((m) => ({ value: m.value, label: `${m.label} — ${m.desc}` }))} /></Field>
      <Field label="Çizilecek kısım"><Seg small value={p.invert ? 'light' : 'dark'} onChange={(v) => set({ invert: v === 'light' }, true)} options={[{ value: 'dark', label: 'Koyu (siyah) yerler' }, { value: 'light', label: 'Açık (beyaz) yerler' }]} /></Field>
      {(mask || p.mode === 'shade') && <Slider label={p.mode === 'shade' ? 'Ton aralığı' : 'Eşik'} value={p.threshold} min={0.05} max={0.95} step={0.01} format={(v) => Math.round(v * 100) + '%'} onChange={(v) => set({ threshold: v })} onCommit={commit} />}
      <Slider label={p.mode === 'wave' || p.mode === 'spiral' ? 'Satır sıklığı' : 'Dolgu yüzdesi'} value={p.density} min={5} max={100} suffix="%" onChange={(v) => set({ density: v })} onCommit={commit} />
      {mask && <Slider label="Duvar sayısı (dış hat)" value={p.walls} min={0} max={6} onChange={(v) => set({ walls: v })} onCommit={commit} />}
      {p.mode === 'shade' && <Slider label="Ton katmanı" value={p.levels} min={2} max={5} onChange={(v) => set({ levels: v })} onCommit={commit} />}
      {['hatch', 'crosshatch', 'shade'].includes(p.mode) && <Slider label="Tarama açısı" value={p.angle} min={-90} max={90} suffix="°" onChange={(v) => set({ angle: v })} onCommit={commit} />}
      <Slider label="Parlaklık" value={p.brightness} min={-50} max={50} onChange={(v) => set({ brightness: v })} onCommit={commit} />
      <Slider label="Kontrast" value={p.contrast} min={-50} max={100} onChange={(v) => set({ contrast: v })} onCommit={commit} />
      <Slider label="Detay" value={p.detail} min={0.4} max={2} step={0.1} suffix="×" onChange={(v) => set({ detail: v })} onCommit={commit} />
    </Card>
  );
}

// ------------------------------------------------------------------ Stats
export function StatsPanel({ onSim, onSend, onDownload }: { onSim: () => void; onSend: () => void; onDownload: () => void }) {
  const result = useStore((s) => s.result);
  const computing = useStore((s) => s.computing);
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const m = useStore((s) => s.machine());
  const st = result?.stats;
  const [pw, ph] = paperSize(project);
  const tips = useMemo(() => advise(project.objects, pens, m, pw, ph, st ?? null, project.gen.margin), [project.objects, pens, m, pw, ph, st, project.gen.margin]);
  const select = useStore((s) => s.select);
  const ink = st ? st.drawMm / 1000 : 0;
  return (
    <>
      <Card title="Çizim özeti" icon={<Clock size={15} />} actions={computing ? <span className="spinner" /> : null}>
        <div className="hero-time"><div><small>Tahmini süre</small><b>{st ? formatDuration(st.timeSec) : '—'}</b></div><Clock size={28} style={{ color: 'var(--accent2)', opacity: .8 }} /></div>
        <div className="stats">
          <Stat icon={<Ruler size={15} />} label="Çizilen yol" value={st ? (ink >= 1 ? fmt(ink, 2) + ' m' : fmt(st.drawMm / 10, 1) + ' cm') : '—'} accent="#8b7bff" />
          <Stat icon={<Navigation size={15} />} label="Boşta gidiş" value={st ? fmt(st.travelMm / 1000, 2) + ' m' : '—'} accent="#f472b6" />
          <Stat icon={<PenTool size={15} />} label="Çizgi sayısı" value={st ? compact(st.strokes) : '—'} accent="#34d399" />
          <Stat icon={<ArrowUpDown size={15} />} label="Kalem kalkma" value={st ? compact(st.penLifts) : '—'} accent="#fbbf24" />
          <Stat icon={<Footprints size={15} />} label="Motor adımı" value={st ? compact(st.steps) : '—'} accent="#3dd6f5" />
          <Stat icon={<FileCode2 size={15} />} label="G-code satırı" value={st ? compact(st.gcodeLines) : '—'} accent="#a78bfa" />
        </div>
        {st && st.timeSec > 0 && <p className="small dim" style={{ margin: '10px 2px 0' }}>Ortalama çizim hızı {fmt(st.drawMm / 1000 / (st.timeSec / 60), 2)} m/dk • {compact(st.drawMoves)} çizim hareketi • {st.pens} kalem</p>}
      </Card>
      <div className="cta">
        <Btn variant="primary" size="lg" icon={<Send size={18} />} onClick={onSend} disabled={!st || !st.drawMoves}>Makineye gönder ve çiz</Btn>
        <div className="row">
          <Btn variant="soft" icon={<Play size={16} />} onClick={onSim} disabled={!st || !st.drawMoves} style={{ flex: 1 }}>Simülasyon</Btn>
          <Btn variant="soft" icon={<Download size={16} />} onClick={onDownload} disabled={!st || !st.drawMoves} style={{ flex: 1 }}>G-code indir</Btn>
        </div>
      </div>
      <Card title="Asistan önerileri" icon={<Lightbulb size={15} />}>
        <div className="tips">
          {tips.map((t, i) => (
            <div key={i} className={`tip ${t.level} ${t.objId ? 'clickable' : ''}`} onClick={() => t.objId && select(t.objId)}>
              {{ ok: <CheckCircle2 size={16} />, info: <Info size={16} />, warn: <AlertTriangle size={16} />, err: <XCircle size={16} /> }[t.level]}
              <div><b>{t.title}</b><p>{t.text}</p></div>
            </div>
          ))}
        </div>
      </Card>
    </>
  );
}
