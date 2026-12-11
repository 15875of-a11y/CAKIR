import { useEffect, useState } from 'react';
import { useStore } from '../store';
import { Card, Btn, Seg, Num, Toggle } from './ui';
import { cmd } from '../lib/jobs';
import type { MachineProfile } from '../lib/gcode';
import { ArrowUp, ArrowDown, Save, Minus, Plus, PenLine, Play } from 'lucide-react';

type Mode = 'z' | 'm3';
const sNum = (c: string, d: number) => { const m = /S\s*(-?[\d.]+)/i.exec(c); return m ? parseFloat(m[1]) : d; };
const read = (m: MachineProfile) => ({ mode: (m.penMode === 'm3' ? 'm3' : 'z') as Mode, zUp: m.zUp, zDown: m.zDown, sUp: sNum(m.m3Up, 0), sDown: sNum(m.m3Down, 90) });

/** Pen up/down calibration: type numbers, try them on the machine, save to the machine profile. */
export function PenCalib() {
  const m = useStore((s) => s.machine());
  const conn = useStore((s) => s.conn);
  const [v, setV] = useState(read(m));
  const [live, setLive] = useState(true);
  useEffect(() => setV(read(m)), [m.id]); // eslint-disable-line react-hooks/exhaustive-deps
  const saved = read(m);
  const dirty = v.mode !== saved.mode || (v.mode === 'z' ? v.zUp !== saved.zUp || v.zDown !== saved.zDown : v.sUp !== saved.sUp || v.sDown !== saved.sDown);
  const upVal = v.mode === 'z' ? v.zUp : v.sUp, downVal = v.mode === 'z' ? v.zDown : v.sDown;
  const line = (which: 'up' | 'down', n: number) => v.mode === 'z' ? (which === 'up' ? `G0 Z${n}` : `G1 Z${n} F${m.zFeed}`) : `M3 S${n}`;
  const test = (which: 'up' | 'down', n: number) => { if (!conn) return; if (v.mode === 'z') cmd('G90'); cmd(line(which, n)); };
  const set = (which: 'up' | 'down', n: number) => {
    n = Math.round(n * 100) / 100;
    setV((o) => v.mode === 'z' ? { ...o, [which === 'up' ? 'zUp' : 'zDown']: n } : { ...o, [which === 'up' ? 'sUp' : 'sDown']: n });
    if (live) test(which, n);
  };
  const step = v.mode === 'z' ? 0.5 : 5;
  const save = async () => {
    const st = useStore.getState();
    const next: MachineProfile = v.mode === 'z' ? { ...m, penMode: 'z', zUp: v.zUp, zDown: v.zDown } : { ...m, penMode: 'm3', m3Up: `M3 S${v.sUp}`, m3Down: `M3 S${v.sDown}` };
    await st.saveMachine(next);
    st.toast(`Kalem ayarı kaydedildi: yukarı ${upVal}, aşağı ${downVal}`, 'ok');
  };
  const row = (which: 'up' | 'down', n: number) => (
    <div className="pen-row">
      <span className="pen-lbl">{which === 'up' ? <ArrowUp size={16} /> : <ArrowDown size={16} />}{which === 'up' ? 'Yukarı' : 'Aşağı'}</span>
      <button className="pm" onClick={() => set(which, n - step)} aria-label="azalt"><Minus size={16} /></button>
      <Num value={n} onChange={(x) => set(which, x)} step={step} width={76} />
      <button className="pm" onClick={() => set(which, n + step)} aria-label="artır"><Plus size={16} /></button>
      <button className="pm try" disabled={!conn} onClick={() => test(which, n)} title="Dene"><Play size={14} /><span>Dene</span></button>
    </div>
  );
  return (
    <Card title="Kalem yukarı / aşağı ayarı" icon={<PenLine size={15} />} actions={dirty ? <span className="small" style={{ color: 'var(--warn)' }}>Kaydedilmedi</span> : <span className="small" style={{ color: 'var(--ok)' }}>Kayıtlı</span>}>
      <div className="field-label" style={{ marginBottom: 6 }}>Kalem nasıl kalkıyor?</div>
      <Seg value={v.mode} onChange={(x) => setV({ ...v, mode: x })} options={[{ value: 'z', label: 'Z motoru (G0 Z…)' }, { value: 'm3', label: 'Servo (M3 S…)' }]} />
      <div style={{ marginTop: 12, display: 'grid', gap: 8 }}>
        {row('up', upVal)}
        {row('down', downVal)}
      </div>
      <div className="small dim" style={{ margin: '8px 0' }}>Gönderilen komut: <code>{line('up', upVal)}</code> / <code>{line('down', downVal)}</code></div>
      <Toggle label="Sayıyı değiştirince hemen dene" hint={conn ? 'makine bağlı' : 'denemek için önce makineye bağlan'} checked={live} onChange={setLive} />
      <div className="row" style={{ marginTop: 10 }}>
        <Btn variant="primary" icon={<Save size={15} />} onClick={save} disabled={!dirty}>Kaydet</Btn>
        {dirty && <Btn variant="ghost" onClick={() => setV(saved)}>Vazgeç</Btn>}
      </div>
      <p className="small dim" style={{ marginBottom: 0 }}>Kaydedince bütün çizimler bu sayılarla üretilir. {v.mode === 'm3' ? 'Servoda sayı genelde 0–180 veya 0–1000 arasıdır; kalem ters hareket ediyorsa iki sayıyı yer değiştir.' : 'Z’de yukarı sayısı aşağıdan büyük olur (ör. 5 ve 0).'}</p>
    </Card>
  );
}
