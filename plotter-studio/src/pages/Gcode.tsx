import { useState } from 'react';
import { useStore } from '../store';
import { Card, Btn, download, safeName } from '../components/ui';
import { addGcodeText, addGcodeFile } from '../lib/importers';
import { parseGcode } from '../lib/gcode';
import { ClipboardPaste, FileCode2, Download, Copy, Upload, LayoutTemplate } from 'lucide-react';

export function GcodePage() {
  const result = useStore((s) => s.result);
  const project = useStore((s) => s.project);
  const [text, setText] = useState('');
  const info = (() => { if (!text.trim()) return null; try { const p = parseGcode(text); return p; } catch { return null; } })();
  const preview = result?.gcode.split('\n').slice(0, 400).join('\n') ?? '';
  return (
    <div className="page">
      <div className="page-head"><div><h1>G-code</h1><p>Başka bir programdan aldığın G-code’u yapıştır: kâğıdın neresine düşeceğini gör, taşı, büyüt, yeniden üret.</p></div></div>
      <div className="grid g2" style={{ alignItems: 'start' }}>
        <Card title="G-code yapıştır / içe aktar" icon={<ClipboardPaste size={15} />}>
          <textarea className="code" rows={16} placeholder={'G21\nG90\nG0 X10 Y10\nG1 Z0\nG1 X60 Y10 F3000\n...'} value={text} onChange={(e) => setText(e.target.value)} spellCheck={false} />
          {info && <p className="small muted">{info.paths.length} çizgi • {info.lines} satır • alan {isFinite(info.bounds.minX) ? `${(info.bounds.maxX - info.bounds.minX).toFixed(1)}×${(info.bounds.maxY - info.bounds.minY).toFixed(1)} mm` : '—'} • kalem: {info.mode}</p>}
          <div className="row wrap" style={{ marginTop: 10 }}>
            <Btn variant="primary" icon={<LayoutTemplate size={16} />} disabled={!info?.paths.length} onClick={() => { addGcodeText(text, 'Yapıştırılan G-code'); setText(''); }}>Kâğıda yerleştir</Btn>
            <Btn variant="soft" icon={<ClipboardPaste size={16} />} onClick={async () => { try { setText(await navigator.clipboard.readText()); } catch { useStore.getState().toast('Panoya erişilemedi, elle yapıştır (Ctrl+V)', 'err'); } }}>Panodan yapıştır</Btn>
            <Btn variant="soft" icon={<Upload size={16} />} onClick={addGcodeFile}>Dosya seç</Btn>
          </div>
        </Card>
        <Card title="Üretilen G-code" icon={<FileCode2 size={15} />} actions={<div className="row">
          <Btn size="sm" variant="soft" icon={<Copy size={14} />} disabled={!result} onClick={async () => { await navigator.clipboard.writeText(result!.gcode); useStore.getState().toast('Kopyalandı', 'ok'); }}>Kopyala</Btn>
          <Btn size="sm" variant="soft" icon={<Download size={14} />} disabled={!result} onClick={() => download(safeName(project.name) + '.gcode', result!.gcode)}>İndir</Btn>
        </div>}>
          {result ? <>
            <pre className="code" style={{ maxHeight: 460 }}>{preview}{result.stats.gcodeLines > 400 ? `\n… (+${(result.stats.gcodeLines - 400).toLocaleString('tr-TR')} satır)` : ''}</pre>
            <p className="small dim">{result.stats.gcodeLines.toLocaleString('tr-TR')} satır • {(result.gcode.length / 1024).toFixed(1)} KB</p>
          </> : <p className="dim">Stüdyoda bir şey ekleyince burada görünecek.</p>}
        </Card>
      </div>
    </div>
  );
}
