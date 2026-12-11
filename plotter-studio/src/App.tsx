import { useEffect, useRef, useState } from 'react';
import { useStore, initStore, buildGroups, paperSize, recordJob, type Page } from './store';
import { generate } from './lib/gcode';
import { Studio } from './pages/Studio';
import { GcodePage } from './pages/Gcode';
import { MachinePage } from './pages/Machine';
import { HistoryPage } from './pages/History';
import { PensPage } from './pages/Pens';
import { SettingsPage } from './pages/Settings';
import { GuidePage } from './pages/Guide';
import { SimModal } from './components/SimModal';
import { SendModal } from './components/SendModal';
import { Btn, download, safeName, ConfirmHost, setToastHook } from './components/ui';
import { makeThumb, addImageFile, addGcodeText, addText, importFromCakirHash } from './lib/importers';
import { uid } from './lib/geom';
import { PenTool, LayoutDashboard, FileCode2, Cpu, History, Palette, Settings, BookOpen, Save, FilePlus2, Send, CheckCircle2, Info, XCircle, Play } from 'lucide-react';

const nav: { id: Page; label: string; icon: React.ReactNode; desk?: boolean }[] = [
  { id: 'studio', label: 'Stüdyo', icon: <LayoutDashboard size={21} /> },
  { id: 'gcode', label: 'G-code', icon: <FileCode2 size={21} /> },
  { id: 'machine', label: 'Makine', icon: <Cpu size={21} /> },
  { id: 'history', label: 'Geçmiş', icon: <History size={21} /> },
  { id: 'pens', label: 'Kalemler', icon: <Palette size={21} /> },
  { id: 'guide', label: 'Rehber', icon: <BookOpen size={21} />, desk: true },
  { id: 'settings', label: 'Ayarlar', icon: <Settings size={21} /> },
];

export default function App() {
  const ready = useStore((s) => s.ready);
  const page = useStore((s) => s.page);
  const theme = useStore((s) => s.prefs.theme);
  const project = useStore((s) => s.project);
  const pens = useStore((s) => s.pens);
  const machine = useStore((s) => s.machine());
  const conn = useStore((s) => s.conn);
  const status = useStore((s) => s.status);
  const job = useStore((s) => s.job);
  const toasts = useStore((s) => s.toasts);
  const canDraw = useStore((s) => !!s.result?.stats.drawMoves);
  const [sim, setSim] = useState(false);
  const [send, setSend] = useState(false);
  const { setPage, setProject, saveProject, newProject, toast } = useStore.getState();

  useEffect(() => { setToastHook((t) => useStore.getState().toast(t, 'info')); initStore().then(() => importFromCakirHash()); }, []);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);

  // ---- live G-code generation (debounced)
  useEffect(() => {
    if (!ready) return;
    useStore.setState({ computing: true });
    const t = setTimeout(() => {
      try {
        const [pw, ph] = paperSize(project);
        const groups = buildGroups(project.objects, pens);
        const res = generate(groups, machine, new Map(pens.map((p) => [p.id, p])), pw, ph, project.gen, project.name);
        useStore.setState({ result: res, computing: false });
      } catch (e) { console.error(e); useStore.setState({ computing: false }); }
    }, 220);
    return () => clearTimeout(t);
  }, [ready, project.objects, project.gen, project.paper, project.orientation, project.customW, project.customH, pens, machine]); // eslint-disable-line

  // ---- autosave
  const firstSave = useRef(true);
  useEffect(() => {
    if (!ready) return;
    if (firstSave.current) { firstSave.current = false; if (!project.objects.length) return; }
    const t = setTimeout(() => {
      const [pw, ph] = paperSize(project);
      if (!project.objects.length && !project.thumb) return;
      saveProject(makeThumb(project.objects, pw, ph));
    }, 1800);
    return () => clearTimeout(t);
  }, [ready, project.objects, project.name, project.paper, project.orientation, project.gen]); // eslint-disable-line

  // ---- shortcuts & paste
  useEffect(() => {
    const k = (e: KeyboardEvent) => {
      const s = useStore.getState();
      const typing = /INPUT|TEXTAREA|SELECT/.test((e.target as HTMLElement).tagName);
      const mod = e.ctrlKey || e.metaKey;
      if (mod && e.key.toLowerCase() === 's') { e.preventDefault(); manualSave(); return; }
      if (typing) return;
      if (mod && e.key.toLowerCase() === 'z') { e.preventDefault(); e.shiftKey ? s.redo() : s.undo(); return; }
      if (mod && e.key.toLowerCase() === 'y') { e.preventDefault(); s.redo(); return; }
      const sel = s.project.objects.find((o) => o.id === s.selectedId);
      if (!sel || s.page !== 'studio') return;
      if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); s.removeObj(sel.id); }
      else if (mod && e.key.toLowerCase() === 'd') { e.preventDefault(); s.addObj({ ...sel, id: uid(), name: sel.name + ' kopya', x: sel.x + 8, y: sel.y + 8 }); }
      else if (e.key.startsWith('Arrow') && !sel.locked) {
        e.preventDefault();
        const d = e.shiftKey ? 10 : 1;
        const dx = e.key === 'ArrowLeft' ? -d : e.key === 'ArrowRight' ? d : 0, dy = e.key === 'ArrowUp' ? -d : e.key === 'ArrowDown' ? d : 0;
        s.updateObj(sel.id, { x: sel.x + dx, y: sel.y + dy });
      } else if (e.key === 'Escape') s.select(null);
    };
    const paste = async (e: ClipboardEvent) => {
      if (/INPUT|TEXTAREA/.test((e.target as HTMLElement).tagName)) return;
      if (useStore.getState().page !== 'studio') return;
      const f = [...(e.clipboardData?.files ?? [])].find((x) => x.type.startsWith('image/'));
      if (f) { e.preventDefault(); addImageFile(f); return; }
      const t = e.clipboardData?.getData('text') ?? '';
      if (!t.trim()) return;
      e.preventDefault();
      if (/^\s*(N\d+\s*)?G[0-3]\b/im.test(t) && /[XY]-?\d/.test(t)) addGcodeText(t, 'Yapıştırılan G-code');
      else addText(t.slice(0, 2000));
    };
    window.addEventListener('keydown', k);
    window.addEventListener('paste', paste);
    return () => { window.removeEventListener('keydown', k); window.removeEventListener('paste', paste); };
  }, []);

  const manualSave = async () => {
    const s = useStore.getState();
    const [pw, ph] = paperSize(s.project);
    await s.saveProject(makeThumb(s.project.objects, pw, ph));
    s.toast('Kaydedildi', 'ok');
  };
  const doDownload = async () => {
    const s = useStore.getState();
    if (!s.result) return;
    download(safeName(s.project.name) + '.gcode', s.result.gcode);
    await recordJob({ projectId: s.project.id, name: s.project.name, gcode: s.result.gcode, stats: s.result.stats, thumb: s.project.thumb, status: 'indirildi', method: 'Dosya', penIds: [...new Set(s.project.objects.map((o) => o.penId))], machineName: s.machine().name });
    toast('G-code indirildi ve geçmişe eklendi', 'ok');
  };

  const st = status?.state.split(':')[0];
  const pillCls = !conn ? '' : st === 'Alarm' ? 'alarm' : st === 'Run' || (job && !job.done) ? 'busy' : 'on';
  const pct = job && !job.done ? (job.mode === 'upload' ? job.acked : (job.acked / Math.max(1, job.total)) * 100) : null;

  if (!ready) return <div style={{ height: '100%', display: 'grid', placeItems: 'center' }}><div className="spinner" style={{ width: 28, height: 28 }} /></div>;
  return (
    <div className="app">
      <nav className="rail">
        <div className="logo"><PenTool size={21} /></div>
        {nav.map((n) => (
          <button key={n.id} className={`rail-btn ${page === n.id ? 'active' : ''} ${n.desk ? 'desk-only' : ''}`} onClick={() => setPage(n.id)}>
            {n.icon}<span>{n.label}</span>
            {n.id === 'machine' && conn && <span className="badge-dot" />}
          </button>
        ))}
        <div className="rail-spacer" />
      </nav>
      <header className="top">
        <div className="top-title">
          <small className="hide-m">Plotter Studio</small>
          <input className="title-input" value={project.name} onChange={(e) => setProject({ name: e.target.value })} aria-label="Çizim adı" />
        </div>
        <div className="top-spacer" />
        <div className="top-actions">
          <Btn className="hide-m" variant="ghost" icon={<FilePlus2 size={17} />} onClick={() => { newProject(); setPage('studio'); }}>Yeni</Btn>
          <Btn variant="ghost" icon={<Save size={17} />} onClick={manualSave} title="Kaydet (Ctrl+S)"><span className="hide-m">Kaydet</span></Btn>
          <button className={`conn-pill ${pillCls}`} onClick={() => setPage('machine')}>
            <i />{!conn ? 'Bağlı değil' : pct !== null ? `Çiziyor %${Math.round(pct)}` : st === 'Alarm' ? 'Alarm' : conn.kind === 'demo' ? 'Demo' : 'Bağlı'}
          </button>
          <Btn className="hide-m" variant="soft" icon={<Play size={16} />} onClick={() => setSim(true)} disabled={!canDraw}>Simüle et</Btn>
          <Btn variant="primary" icon={<Send size={16} />} onClick={() => setSend(true)} disabled={!canDraw}><span className="hide-m">Çiz</span></Btn>
        </div>
      </header>
      <main className="main">
        {page === 'studio' && <Studio onSim={() => setSim(true)} onSend={() => setSend(true)} onDownload={doDownload} />}
        {page === 'gcode' && <GcodePage />}
        {page === 'machine' && <MachinePage />}
        {page === 'history' && <HistoryPage />}
        {page === 'pens' && <PensPage />}
        {page === 'settings' && <SettingsPage />}
        {page === 'guide' && <GuidePage />}
      </main>
      <SimModal open={sim} onClose={() => setSim(false)} />
      <SendModal open={send} onClose={() => setSend(false)} />
      <ConfirmHost />
      <div className="toasts">{toasts.map((t) => <div key={t.id} className={`toast ${t.kind}`}>{t.kind === 'ok' ? <CheckCircle2 size={17} /> : t.kind === 'err' ? <XCircle size={17} /> : <Info size={17} />}<span>{t.text}</span></div>)}</div>
    </div>
  );
}
