import { useEffect, useState } from 'react';
import { useStore } from '../store';
import { Card, Btn, Seg, Num, Toggle } from './ui';
import { cmd, penMidZ, penMidS } from '../lib/jobs';
import type { MachineProfile } from '../lib/gcode';
import { ArrowUp, ArrowDown, Save, Minus, Plus, PenLine, Play, CircleDot } from 'lucide-react';

type Mode = 'z' | 'm3';
const sNum = (c: string, d: number) => { const m = /S\s*(-?[\d.]+)/i.exec(c); return m ? parseFloat(m[1]) : d; };
type Which = 'up' | 'mid' | 'down';
const read = (m: MachineProfile) => ({ mode: (m.penMode === 'm3' ? 'm3' : 'z') as Mode, zUp: m.zUp, zMid: penMidZ(m), zDown: m.zDown, sUp: sNum(m.m3Up, 0), sMid: penMidS(m), sDown: sNum(m.m3Down, 90) });
const key = (mode: Mode, w: Which) => (mode === 'z' ? 'z' : 's') + (w === 'up' ? 'Up' : w === 'mid' ? 'Mid' : 'Down') as 'zUp' | 'zMid' | 'zDown' | 'sUp' | 'sMid' | 'sDown';

/** Pen up/down calibration: type numbers, try them on the machine, save to the machine profile. */
export function PenCalib() {
  const m = useStore((s) => s.machine());
  const conn = useStore((s) => s.conn);
  const [v, setV] = useState(read(m));
  const [live, setLive] = useState(true);
  useEffect(() => setV(read(m)), [m.id]); // eslint-disable-line react-hooks/exhaustive-deps
  const saved = read(m);
  const ws: Which[] = ['up', 'mid', 'down'];
  const dirty = v.mode !== saved.mode || ws.some((w) => v[key(v.mode, w)] !== saved[key(v.mode, w)]);
  const val = (w: Which) => v[key(v.mode, w)];
  const upVal = val('up'), midVal = val('mid'), downVal = val('down');
  const line = (which: Which, n: number) => v.mode === 'z' ? (which === 'down' ? `G1 Z${n} F${m.zFeed}` : `G0 Z${n}`) : `M3 S${n}`;
  const test = (which: Which, n: number) => { if (!conn) return; if (v.mode === 'z') cmd('G90'); cmd(line(which, n)); };
  const set = (which: Which, n: number) => {
    n = Math.round(n * 100) / 100;
    setV((o) => ({ ...o, [key(v.mode, which)]: n }));
    if (live) test(which, n);
  };
  const step = v.mode === 'z' ? 0.5 : 50;
  const save = async () => {
    const st = useStore.getState();
    const next: MachineProfile = v.mode === 'z' ? { ...m, penMode: 'z', zUp: v.zUp, zMid: v.zMid, zDown: v.zDown } : { ...m, penMode: 'm3', m3Up: `M3 S${v.sUp}`, m3Mid: `M3 S${v.sMid}`, m3Down: `M3 S${v.sDown}` };
    await st.saveMachine(next);
    st.toast(`Kalem ayarı kaydedildi: yukarı ${upVal}, orta ${midVal}, aşağı ${downVal}`, 'ok');
  };
  const icon = (w: Which) => (w === 'up' ? <ArrowUp size={16} /> : w === 'mid' ? <CircleDot size={16} /> : <ArrowDown size={16} />);
  const label = (w: Which) => (w === 'up' ? 'Yukarı' : w === 'mid' ? 'Orta' : 'Aşağı');
  const row = (which: Which, n: number) => (
    <div className="pen-row">
      <span className="pen-lbl">{icon(which)}{label(which)}</span>
      <button className="pm" onClick={() => set(which, n - step)} aria-label="azalt"><Minus size={16} /></button>
      <Num value={n} onChange={(x) => set(which, x)} step={step} width={76} />
      <button className="pm" onClick={() => set(which, n + step)} aria-label="artır"><Plus size={16} /></button>
      <button className="pm try" disabled={!conn} onClick={() => test(which, n)} title="Dene"><Play size={14} /><span>Dene</span></button>
    </div>
  );
  return (
    <Card title="Kalem yukarı / aşağı ayarı" icon={<PenLine size={15} />} actions={dirty ? <span className="small" style={{ color: 'var(--warn)' }}>Kaydedilmedi</span> : <span className="small" style={{ color: 'var(--ok)' }}>Kayıtlı</span>}>
      <div className="pen-quick">
        {ws.map((w) => (
          <button key={w} className="pen-q" disabled={!conn} onClick={() => test(w, val(w))} title={line(w, val(w))}>
            {icon(w)}<b>{label(w)}</b><small>{val(w)}</small>
          </button>
        ))}
      </div>
      {!conn && <div className="small dim" style={{ margin: '-4px 0 10px' }}>Düğmeler makineye bağlanınca çalışır. Sayıları şimdiden ayarlayıp kaydedebilirsin.</div>}
      <div className="field-label" style={{ marginBottom: 6 }}>Kalem nasıl kalkıyor?</div>
      <Seg value={v.mode} onChange={(x) => setV({ ...v, mode: x })} options={[{ value: 'z', label: 'Z motoru (G0 Z…)' }, { value: 'm3', label: 'Servo (M3 S…)' }]} />
      <div style={{ marginTop: 12, display: 'grid', gap: 8 }}>
        {row('up', upVal)}
        {row('mid', midVal)}
        {row('down', downVal)}
      </div>
      <div className="small dim" style={{ margin: '8px 0' }}>Gönderilen komut: <code>{line('up', upVal)}</code> / <code>{line('mid', midVal)}</code> / <code>{line('down', downVal)}</code></div>
      <Toggle label="Sayıyı değiştirince hemen dene" hint={conn ? 'makine bağlı' : 'denemek için önce makineye bağlan'} checked={live} onChange={setLive} />
      <div className="row" style={{ marginTop: 10 }}>
        <Btn variant="primary" icon={<Save size={15} />} onClick={save} disabled={!dirty}>Kaydet</Btn>
        {dirty && <Btn variant="ghost" onClick={() => setV(saved)}>Vazgeç</Btn>}
      </div>
      <p className="small dim" style={{ marginBottom: 0 }}>Kaydedince bütün çizimler bu sayılarla üretilir. {v.mode === 'm3' ? 'Servoda sayı genelde 0–180, 0–1000 ya da 0–2000 arasıdır; kalem ters hareket ediyorsa yukarı ve aşağıyı yer değiştir.' : 'Z’de yukarı sayısı aşağıdan büyük olur (ör. 5 ve 0).'} <b>Orta</b>: kalem kâğıda değmeden bekler; kalemi takarken ya da kâğıt yerleştirirken kullan.{''}</p>
    </Card>
  );
}
