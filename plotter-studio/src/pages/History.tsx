import { useEffect, useState } from 'react';
import { useLiveQuery } from 'dexie-react-hooks';
import { db, type JobRec } from '../db';
import { useStore } from '../store';
import { Card, Btn, Empty, Seg, Modal, download, safeName, ask } from '../components/ui';
import { formatDuration, fmt } from '../lib/geom';
import { addGcodeText } from '../lib/importers';
import { FolderOpen, History as HistIcon, Trash2, Download, Star, Copy, LayoutTemplate, Search, StickyNote } from 'lucide-react';

export function HistoryPage() {
  const [tab, setTab] = useState<'projects' | 'jobs'>('projects');
  const [q, setQ] = useState('');
  const projects = useLiveQuery(() => db.projects.orderBy('updatedAt').reverse().toArray(), []) ?? [];
  const jobs = useLiveQuery(() => db.jobs.orderBy('createdAt').reverse().toArray(), []) ?? [];
  const cur = useStore((s) => s.project.id);
  const [note, setNote] = useState<JobRec | null>(null);
  const totals = jobs.filter((j) => j.status === 'tamamlandı').reduce((a, j) => ({ n: a.n + 1, m: a.m + j.stats.drawMm / 1000, t: a.t + (j.actualSec ?? j.stats.timeSec) }), { n: 0, m: 0, t: 0 });
  const fp = projects.filter((p) => p.name.toLowerCase().includes(q.toLowerCase()));
  const fj = jobs.filter((p) => p.name.toLowerCase().includes(q.toLowerCase()));
  return (
    <div className="page">
      <div className="page-head">
        <div><h1>Geçmiş</h1><p>Kaydettiğin çizimler ve makineye gönderdiğin tüm işler.</p></div>
        <div className="row"><div className="num" style={{ width: 220 }}><Search size={14} className="dim" /><input placeholder="Ara…" value={q} onChange={(e) => setQ(e.target.value)} style={{ marginLeft: 6 }} /></div>
          <Seg value={tab} onChange={setTab} options={[{ value: 'projects', label: `Çizimler (${projects.length})` }, { value: 'jobs', label: `İşler (${jobs.length})` }]} /></div>
      </div>
      <div className="grid g3" style={{ marginBottom: 16 }}>
        <Card><div className="stat-label">Tamamlanan iş</div><b style={{ fontSize: 26 }}>{totals.n}</b></Card>
        <Card><div className="stat-label">Toplam çizilen yol</div><b style={{ fontSize: 26 }}>{fmt(totals.m, 1)} m</b></Card>
        <Card><div className="stat-label">Toplam çizim süresi</div><b style={{ fontSize: 26 }}>{formatDuration(totals.t)}</b></Card>
      </div>
      {tab === 'projects' ? (
        fp.length ? <div className="grid gauto">
          {fp.map((p) => (
            <Card key={p.id} pad={false} className="proj-card">
              <div className="proj-thumb" onClick={() => useStore.getState().openProject(p.id)}>{p.thumb ? <img src={p.thumb} alt="" /> : <span className="dim">Önizleme yok</span>}
                {p.id === cur && <span className="pill info" style={{ position: 'absolute', top: 10, left: 10 }}>Açık</span>}</div>
              <div className="proj-meta">
                <div style={{ minWidth: 0 }} onClick={() => useStore.getState().openProject(p.id)}><b>{p.name}</b><small>{new Date(p.updatedAt).toLocaleString('tr-TR', { dateStyle: 'medium', timeStyle: 'short' })} • {p.paper} • {p.objects.length} nesne</small></div>
                <div className="row">
                  <Btn size="sm" icon={<Star size={14} fill={p.favorite ? 'currentColor' : 'none'} />} onClick={() => db.projects.update(p.id, { favorite: !p.favorite })} />
                  <Btn size="sm" icon={<Copy size={14} />} title="Kopyasını oluştur" onClick={async () => { await db.projects.put({ ...p, id: Math.random().toString(36).slice(2), name: p.name + ' (kopya)', updatedAt: Date.now() }); }} />
                  <Btn size="sm" icon={<Trash2 size={14} />} onClick={async () => { if (await ask(`“${p.name}” silinsin mi?`, 'Sil')) db.projects.delete(p.id); }} />
                </div>
              </div>
            </Card>
          ))}
        </div> : <Card><Empty icon={<FolderOpen size={36} />} title="Kayıtlı çizim yok" text="Stüdyoda “Kaydet”e bastığında çizimlerin burada görünür. Otomatik kayıt da açık." /></Card>
      ) : (
        fj.length ? <Card pad={false}><div style={{ overflowX: 'auto' }}><table className="table">
          <thead><tr><th></th><th>İş</th><th>Tarih</th><th>Durum</th><th>Tahmini / Gerçek</th><th>Yol</th><th>Yöntem</th><th></th></tr></thead>
          <tbody>{fj.map((j) => (
            <tr key={j.id}>
              <td>{j.thumb ? <img className="thumb-s" src={j.thumb} alt="" /> : <div className="thumb-s" />}</td>
              <td><b>{j.name}</b><div className="dim small">{j.machineName}{j.rating ? ' • ' + '★'.repeat(j.rating) : ''}{j.notes ? ' • ' + j.notes.slice(0, 40) : ''}</div></td>
              <td className="small">{new Date(j.createdAt).toLocaleString('tr-TR', { dateStyle: 'short', timeStyle: 'short' })}</td>
              <td><span className={`pill ${j.status === 'tamamlandı' ? 'ok' : j.status === 'durduruldu' || j.status === 'hata' ? 'err' : j.status === 'gönderildi' ? 'info' : ''}`}>{j.status}</span></td>
              <td className="small">{formatDuration(j.stats.timeSec)}{j.actualSec ? ' / ' + formatDuration(j.actualSec) : ''}</td>
              <td className="small">{fmt(j.stats.drawMm / 1000, 2)} m</td>
              <td className="small dim">{j.method}</td>
              <td><div className="row">
                <Btn size="sm" icon={<StickyNote size={14} />} title="Not & puan" onClick={() => setNote(j)} />
                <Btn size="sm" icon={<LayoutTemplate size={14} />} title="Kâğıda yerleştir" onClick={() => addGcodeText(j.gcode, j.name)} />
                <Btn size="sm" icon={<Download size={14} />} title="İndir" onClick={() => download(safeName(j.name) + '.gcode', j.gcode)} />
                <Btn size="sm" icon={<Trash2 size={14} />} onClick={() => db.jobs.delete(j.id)} />
              </div></td>
            </tr>
          ))}</tbody></table></div></Card> : <Card><Empty icon={<HistIcon size={36} />} title="Henüz iş yok" text="Makineye gönderdiğin, indirdiğin veya kopyaladığın her G-code burada süre ve istatistikleriyle saklanır." /></Card>
      )}
      <NoteModal job={note} onClose={() => setNote(null)} />
    </div>
  );
}

function NoteModal({ job, onClose }: { job: JobRec | null; onClose: () => void }) {
  const [notes, setNotes] = useState(''); const [rating, setRating] = useState(0);
  useEffect(() => { setNotes(job?.notes ?? ''); setRating(job?.rating ?? 0); }, [job]);
  return (
    <Modal open={!!job} onClose={onClose} title="Sonuç notu" footer={<><Btn onClick={onClose}>Vazgeç</Btn><Btn variant="primary" onClick={async () => { await db.jobs.update(job!.id, { notes, rating }); onClose(); }}>Kaydet</Btn></>}>
      <p className="muted small" style={{ marginTop: 0 }}>Çizim nasıl çıktı? Bir dahaki sefere hatırlaman için not al (ör. “hız fazla, mürekkep atladı”).</p>
      <div className="row" style={{ marginBottom: 12 }}>{[1, 2, 3, 4, 5].map((i) => <Btn key={i} icon={<Star size={20} fill={i <= rating ? '#fbbf24' : 'none'} color={i <= rating ? '#fbbf24' : undefined} />} onClick={() => setRating(i)} />)}</div>
      <textarea className="input" rows={4} value={notes} onChange={(e) => setNotes(e.target.value)} placeholder="Notlar…" />
    </Modal>
  );
}
