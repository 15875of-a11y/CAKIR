import { useState } from 'react';
import { useStore } from '../store';
import { Card, Btn, Field, Num, Select, Modal, Empty, ask } from '../components/ui';
import type { PenProfile } from '../lib/gcode';
import { uid, fmt } from '../lib/geom';
import { PEN_TYPES, withPenType } from '../lib/penTypes';
import { PenTool, Plus, Trash2, Pencil, RotateCcw, CheckCircle2 } from 'lucide-react';

const types = PEN_TYPES;

export function PensPage() {
  const pens = useStore((s) => s.pens);
  const active = useStore((s) => s.activePenId);
  const [edit, setEdit] = useState<PenProfile | null>(null);
  const { savePen, deletePen } = useStore.getState();
  return (
    <div className="page">
      <div className="page-head">
        <div><h1>Kalemler</h1><p>Her kalemin rengini, uç kalınlığını, hızını ve kalem iniş ayarını kaydet. Ömrünü otomatik takip ederiz.</p></div>
        <Btn variant="primary" icon={<Plus size={16} />} onClick={() => setEdit({ id: uid(), name: 'Yeni kalem', color: '#111827', width: 0.5, type: 'fineliner', drawFeed: 3000, lifeMeters: 300, usedMeters: 0, notes: '' })}>Kalem ekle</Btn>
      </div>
      {pens.length ? <div className="grid gauto">
        {pens.map((p) => {
          const life = p.lifeMeters > 0 ? Math.min(1, p.usedMeters / p.lifeMeters) : 0;
          return (
            <Card key={p.id}>
              <div className="row" style={{ alignItems: 'flex-start' }}>
                <div style={{ width: 46, height: 46, borderRadius: 14, background: p.color, boxShadow: `0 8px 22px -8px ${p.color}`, flex: 'none', display: 'grid', placeItems: 'center' }}><PenTool size={20} color="#fff" /></div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <b style={{ fontSize: 15 }}>{p.name}</b>
                  <div className="small dim">{types.find((t) => t.value === p.type)?.label} • {p.width} mm uç</div>
                  {p.id === active && <span className="pill ok" style={{ marginTop: 6 }}>Varsayılan</span>}
                </div>
              </div>
              <svg viewBox="0 0 200 24" style={{ width: '100%', height: 26, margin: '12px 0 4px' }}><path d="M4 14 C 30 2, 50 22, 80 12 S 130 4, 160 14 S 190 18, 196 10" fill="none" stroke={p.color} strokeWidth={Math.max(0.8, p.width * 3)} strokeLinecap="round" /></svg>
              <div className="cols2 small" style={{ margin: '6px 0 10px' }}>
                <div><span className="dim">Çizim hızı</span><br /><b>{p.drawFeed ?? '—'} mm/dk</b></div>
                <div><span className="dim">Kullanım</span><br /><b>{fmt(p.usedMeters, 1)} / {p.lifeMeters} m</b></div>
              </div>
              <div className="progress" style={{ height: 6 }}><i style={{ width: life * 100 + '%', background: life > 0.85 ? 'var(--err)' : undefined }} /></div>
              {p.notes && <p className="small muted" style={{ marginBottom: 0 }}>{p.notes}</p>}
              <div className="row" style={{ marginTop: 12 }}>
                <Btn size="sm" variant="soft" icon={<Pencil size={14} />} onClick={() => setEdit(p)}>Düzenle</Btn>
                <Btn size="sm" variant="ghost" icon={<CheckCircle2 size={14} />} onClick={() => { useStore.setState({ activePenId: p.id }); import('../db').then(({ db }) => db.kv.put({ key: 'activePenId', value: p.id })); }}>Varsayılan yap</Btn>
                <Btn size="sm" variant="ghost" icon={<RotateCcw size={14} />} title="Yeni kalem taktım (sayacı sıfırla)" onClick={() => savePen({ ...p, usedMeters: 0 })} />
                <Btn size="sm" variant="ghost" icon={<Trash2 size={14} />} disabled={pens.length < 2} onClick={async () => { if (await ask('Bu kalem silinsin mi?', 'Sil')) deletePen(p.id); }} />
              </div>
            </Card>
          );
        })}
      </div> : <Empty icon={<PenTool size={36} />} title="Kalem yok" />}
      <PenEditor pen={edit} onClose={() => setEdit(null)} onSave={async (p) => { await savePen(p); setEdit(null); }} />
    </div>
  );
}

function PenEditor({ pen, onClose, onSave }: { pen: PenProfile | null; onClose: () => void; onSave: (p: PenProfile) => void }) {
  const [p, setP] = useState<PenProfile | null>(pen);
  if (pen && (!p || p.id !== pen.id)) setP(pen);
  if (!pen || !p) return null;
  const m = useStore.getState().machine();
  return (
    <Modal open={!!pen} onClose={onClose} title="Kalem ayarı" footer={<><Btn onClick={onClose}>Vazgeç</Btn><Btn variant="primary" onClick={() => onSave(p)}>Kaydet</Btn></>}>
      <Field label="Ad"><input className="input" value={p.name} onChange={(e) => setP({ ...p, name: e.target.value })} /></Field>
      <div className="cols2">
        <Field label="Tür"><Select value={p.type} onChange={(v) => setP(withPenType(p, v))} options={types.map((t) => ({ value: t.value, label: t.label }))} /></Field>
        <Field label="Renk"><div className="row"><input type="color" value={p.color} onChange={(e) => setP({ ...p, color: e.target.value })} style={{ width: 44, height: 34, border: 0, background: 'none', padding: 0 }} /><input className="input" value={p.color} onChange={(e) => setP({ ...p, color: e.target.value })} /></div></Field>
        <Field label="Uç kalınlığı" hint="tarama aralığı buna göre"><Num value={p.width} step={0.05} min={0.05} max={5} onChange={(v) => setP({ ...p, width: v })} suffix="mm" /></Field>
        <Field label="Çizim hızı"><Num value={p.drawFeed ?? m.drawFeed} step={100} min={100} onChange={(v) => setP({ ...p, drawFeed: v })} suffix="mm/dk" /></Field>
        <Field label="Kalem iniş Z" hint="boş = makine ayarı"><Num value={p.zDown ?? m.zDown} step={0.1} onChange={(v) => setP({ ...p, zDown: v })} suffix="mm" /></Field>
        <Field label="İniş bekleme"><Num value={p.downDelay ?? m.penDownDelay} step={0.05} min={0} onChange={(v) => setP({ ...p, downDelay: v })} suffix="sn" /></Field>
        <Field label="Tahmini ömür"><Num value={p.lifeMeters} step={50} min={0} onChange={(v) => setP({ ...p, lifeMeters: v })} suffix="m" /></Field>
        <Field label="Kullanılan"><Num value={p.usedMeters} step={1} min={0} onChange={(v) => setP({ ...p, usedMeters: v })} suffix="m" /></Field>
      </div>
      <Field label="Notlar"><textarea className="input" rows={2} value={p.notes} onChange={(e) => setP({ ...p, notes: e.target.value })} /></Field>
    </Modal>
  );
}
