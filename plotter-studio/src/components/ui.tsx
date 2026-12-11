import React, { useEffect, useRef, useState } from 'react';
import { X } from 'lucide-react';

export function Btn({ variant = 'ghost', size = 'md', icon, children, className = '', ...rest }: React.ButtonHTMLAttributes<HTMLButtonElement> & { variant?: 'primary' | 'ghost' | 'soft' | 'danger' | 'outline'; size?: 'sm' | 'md' | 'lg'; icon?: React.ReactNode }) {
  return (
    <button className={`btn btn-${variant} btn-${size} ${children ? '' : 'btn-icon'} ${className}`} {...rest}>
      {icon}{children && <span>{children}</span>}
    </button>
  );
}

export function Field({ label, hint, children, row }: { label: string; hint?: string; children: React.ReactNode; row?: boolean }) {
  return (
    <label className={`field ${row ? 'field-row' : ''}`}>
      <span className="field-label">{label}{hint && <em>{hint}</em>}</span>
      {children}
    </label>
  );
}

export function Num({ value, onChange, step = 1, min, max, suffix, width }: { value: number; onChange: (v: number) => void; step?: number; min?: number; max?: number; suffix?: string; width?: number }) {
  const [txt, setTxt] = useState(String(value));
  useEffect(() => { if (parseFloat(txt.replace(',', '.')) !== value) setTxt(String(Number.isFinite(value) ? +value.toFixed(4) : '')); }, [value]); // eslint-disable-line
  return (
    <div className="num" style={width ? { width } : undefined}>
      <input inputMode="decimal" value={txt} onChange={(e) => { setTxt(e.target.value); const v = parseFloat(e.target.value.replace(',', '.')); if (Number.isFinite(v)) onChange(clamp(v, min, max)); }}
        onBlur={() => setTxt(String(+value.toFixed(4)))}
        onKeyDown={(e) => { if (e.key === 'ArrowUp' || e.key === 'ArrowDown') { e.preventDefault(); const v = clamp(+(value + (e.key === 'ArrowUp' ? 1 : -1) * step * (e.shiftKey ? 10 : 1)).toFixed(4), min, max); onChange(v); } }} />
      {suffix && <span className="num-suffix">{suffix}</span>}
    </div>
  );
}
const clamp = (v: number, min?: number, max?: number) => Math.min(max ?? Infinity, Math.max(min ?? -Infinity, v));

export function Slider({ label, value, onChange, min, max, step = 1, suffix = '', format, onCommit }: { label: string; value: number; onChange: (v: number) => void; min: number; max: number; step?: number; suffix?: string; format?: (v: number) => string; onCommit?: () => void }) {
  const pct = ((value - min) / (max - min)) * 100;
  return (
    <div className="slider">
      <div className="slider-head"><span>{label}</span><b>{format ? format(value) : `${+value.toFixed(3)}${suffix}`}</b></div>
      <input type="range" min={min} max={max} step={step} value={value} style={{ ['--p' as string]: pct + '%' }}
        onChange={(e) => onChange(parseFloat(e.target.value))} onPointerUp={onCommit} onKeyUp={onCommit} />
    </div>
  );
}

export function Toggle({ checked, onChange, label, hint }: { checked: boolean; onChange: (v: boolean) => void; label?: string; hint?: string }) {
  return (
    <label className="toggle">
      <span className="toggle-text">{label}{hint && <em>{hint}</em>}</span>
      <button type="button" role="switch" aria-checked={checked} className={`switch ${checked ? 'on' : ''}`} onClick={() => onChange(!checked)}><i /></button>
    </label>
  );
}

export function Seg<T extends string>({ value, options, onChange, small }: { value: T; options: { value: T; label: React.ReactNode; title?: string }[]; onChange: (v: T) => void; small?: boolean }) {
  return (
    <div className={`seg ${small ? 'seg-sm' : ''}`}>
      {options.map((o) => (
        <button type="button" key={o.value} title={o.title} className={o.value === value ? 'active' : ''} onClick={() => onChange(o.value)}>{o.label}</button>
      ))}
    </div>
  );
}

export function Select<T extends string>({ value, onChange, options }: { value: T; onChange: (v: T) => void; options: { value: T; label: string; group?: string }[] }) {
  const groups = [...new Set(options.map((o) => o.group ?? ''))];
  return (
    <select className="select" value={value} onChange={(e) => onChange(e.target.value as T)}>
      {groups.map((g) => g ? (
        <optgroup key={g} label={g}>{options.filter((o) => o.group === g).map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}</optgroup>
      ) : options.filter((o) => !o.group).map((o) => <option key={o.value} value={o.value}>{o.label}</option>))}
    </select>
  );
}

export function Card({ title, icon, actions, children, className = '', pad = true }: { title?: React.ReactNode; icon?: React.ReactNode; actions?: React.ReactNode; children: React.ReactNode; className?: string; pad?: boolean }) {
  return (
    <section className={`card ${className}`}>
      {title && <header className="card-head"><div className="card-title">{icon}{title}</div>{actions}</header>}
      <div className={pad ? 'card-body' : ''}>{children}</div>
    </section>
  );
}

export function Modal({ open, onClose, title, children, footer, wide }: { open: boolean; onClose: () => void; title: React.ReactNode; children: React.ReactNode; footer?: React.ReactNode; wide?: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', k);
    return () => window.removeEventListener('keydown', k);
  }, [open, onClose]);
  if (!open) return null;
  return (
    <div className="modal-back" onPointerDown={(e) => { if (e.target === e.currentTarget) onClose(); }}>
      <div className={`modal ${wide ? 'modal-wide' : ''}`} ref={ref}>
        <header className="modal-head"><h3>{title}</h3><Btn icon={<X size={18} />} onClick={onClose} aria-label="Kapat" /></header>
        <div className="modal-body">{children}</div>
        {footer && <footer className="modal-foot">{footer}</footer>}
      </div>
    </div>
  );
}

export function Stat({ label, value, sub, icon, accent }: { label: string; value: React.ReactNode; sub?: React.ReactNode; icon?: React.ReactNode; accent?: string }) {
  return (
    <div className="stat" style={accent ? { ['--accent-c' as string]: accent } : undefined}>
      <div className="stat-icon">{icon}</div>
      <div className="stat-main"><span className="stat-label">{label}</span><b className="stat-value">{value}</b>{sub && <span className="stat-sub">{sub}</span>}</div>
    </div>
  );
}

export function Empty({ icon, title, text, action }: { icon: React.ReactNode; title: string; text?: string; action?: React.ReactNode }) {
  return <div className="empty">{icon}<h4>{title}</h4>{text && <p>{text}</p>}{action}</div>;
}

const framed = (() => { try { return window.self !== window.top; } catch { return true; } })();
export function download(name: string, data: BlobPart | Blob, type = 'text/plain') {
  if (framed) {
    if (typeof data === 'string') navigator.clipboard?.writeText(data).then(() => toastHook?.(`İndirme bu görünümde engelli — “${name}” içeriği panoya kopyalandı.`), () => toastHook?.('İndirme bu görünümde engelli. Uygulamayı tam sayfada açın.'));
    else toastHook?.('İndirme bu görünümde engelli. Uygulamayı tam sayfada açın.');
    return;
  }
  const blob = data instanceof Blob ? data : new Blob([data], { type });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = name;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

export function pickFile(accept: string): Promise<File | null> {
  return new Promise((res) => {
    const i = document.createElement('input');
    i.type = 'file'; i.accept = accept;
    i.onchange = () => res(i.files?.[0] ?? null);
    i.click();
  });
}

export const safeName = (s: string) => s.toLowerCase().replace(/ç/g, 'c').replace(/ğ/g, 'g').replace(/ı/g, 'i').replace(/ö/g, 'o').replace(/ş/g, 's').replace(/ü/g, 'u').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') || 'cizim';

// ---------- in-app confirm dialog (native confirm() is blocked in sandboxed frames) ----------
type Ask = { text: string; ok: string; danger: boolean; resolve: (v: boolean) => void };
let pushAsk: ((a: Ask | null) => void) | null = null;
export function ask(text: string, ok = 'Evet', danger = true): Promise<boolean> {
  return new Promise((resolve) => { if (!pushAsk) { resolve(window.confirm(text)); return; } pushAsk({ text, ok, danger, resolve }); });
}
export function ConfirmHost() {
  const [a, setA] = useState<Ask | null>(null);
  useEffect(() => { pushAsk = setA; return () => { pushAsk = null; }; }, []);
  const done = (v: boolean) => { a?.resolve(v); setA(null); };
  return (
    <Modal open={!!a} onClose={() => done(false)} title="Emin misin?" footer={<><Btn onClick={() => done(false)}>Vazgeç</Btn><Btn variant={a?.danger ? 'danger' : 'primary'} onClick={() => done(true)} autoFocus>{a?.ok}</Btn></>}>
      <p style={{ margin: 0 }} className="muted">{a?.text}</p>
    </Modal>
  );
}

let toastHook: ((t: string) => void) | null = null;
export const setToastHook = (f: (t: string) => void) => { toastHook = f; };
