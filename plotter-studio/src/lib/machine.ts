/* Machine connections: FluidNC over Wi-Fi (WebSocket + HTTP), USB (Web Serial), Demo simulator. */

export type ConnKind = 'wifi' | 'serial' | 'demo';
export interface MachineStatus { state: string; mpos: [number, number, number]; wpos?: [number, number, number]; feed?: number; sd?: { pct: number; file: string }; raw: string }

export interface ConnEvents {
  line: (s: string, dir: 'in' | 'out' | 'sys') => void;
  status: (s: MachineStatus) => void;
  close: (reason?: string) => void;
}

export abstract class Conn {
  abstract kind: ConnKind;
  ev: ConnEvents;
  connected = false;
  wco: [number, number, number] = [0, 0, 0];
  private pollT: number | null = null;
  private buf = '';
  okWaiters: ((ok: boolean, msg: string) => void)[] = [];
  constructor(ev: ConnEvents) { this.ev = ev; }
  abstract open(): Promise<void>;
  abstract close(): Promise<void>;
  abstract writeRaw(s: string): Promise<void>;
  /** Commands (line based). */
  async send(line: string) { this.ev.line(line, 'out'); await this.writeRaw(line + '\n'); }
  /** Realtime single characters. */
  async realtime(ch: string) { await this.writeRaw(ch); }
  startPolling(ms = 400) { this.stopPolling(); this.pollT = window.setInterval(() => { if (this.connected) this.realtime('?').catch(() => {}); }, ms); }
  stopPolling() { if (this.pollT) clearInterval(this.pollT); this.pollT = null; }
  feed(text: string) {
    this.buf += text;
    let idx: number;
    while ((idx = this.buf.search(/\r?\n/)) >= 0) {
      const line = this.buf.slice(0, idx).trim();
      this.buf = this.buf.slice(idx + (this.buf[idx] === '\r' ? 2 : 1));
      if (line) this.handleLine(line);
    }
    // status reports sometimes arrive without newline
    const m = /^<[^>]*>/.exec(this.buf);
    if (m) { this.handleLine(m[0]); this.buf = this.buf.slice(m[0].length); }
  }
  handleLine(line: string) {
    if (line.startsWith('<') && line.endsWith('>')) { this.ev.status(parseStatus(line, this)); return; }
    if (line === 'ok') { const w = this.okWaiters.shift(); w?.(true, line); this.onAck(true, line); return; }
    if (line.startsWith('error')) { const w = this.okWaiters.shift(); w?.(false, line); this.onAck(false, line); this.ev.line(line, 'in'); return; }
    this.ev.line(line, 'in');
  }
  onAck: (ok: boolean, msg: string) => void = () => {};
}

export function parseStatus(s: string, c?: Conn): MachineStatus {
  const parts = s.slice(1, -1).split('|');
  const st: MachineStatus = { state: parts[0], mpos: [0, 0, 0], raw: s };
  let wpos: [number, number, number] | null = null;
  for (const p of parts.slice(1)) {
    const [k, v] = p.split(':');
    if (!v) continue;
    const nums = v.split(',').map(Number) as [number, number, number];
    if (k === 'MPos') st.mpos = [nums[0], nums[1], nums[2] ?? 0];
    else if (k === 'WPos') wpos = [nums[0], nums[1], nums[2] ?? 0];
    else if (k === 'WCO' && c) c.wco = [nums[0], nums[1], nums[2] ?? 0];
    else if (k === 'FS' || k === 'F') st.feed = nums[0];
    else if (k === 'SD') { const [pct, ...f] = v.split(','); st.sd = { pct: parseFloat(pct), file: f.join(',') }; }
  }
  const w = c?.wco ?? [0, 0, 0];
  if (wpos) { st.wpos = wpos; st.mpos = [wpos[0] + w[0], wpos[1] + w[1], wpos[2] + w[2]]; }
  else st.wpos = [st.mpos[0] - w[0], st.mpos[1] - w[1], st.mpos[2] - w[2]];
  return st;
}

// ---------------- Wi-Fi / FluidNC ----------------
export class WifiConn extends Conn {
  kind: ConnKind = 'wifi';
  ws: WebSocket | null = null;
  pageId = '';
  constructor(ev: ConnEvents, public host: string, public port: number, public cmdVia: 'http' | 'ws' = 'http') { super(ev); }
  get base() { const h = this.host.replace(/^https?:\/\//, '').replace(/\/$/, ''); return 'http://' + h; }
  async open() {
    const h = this.host.replace(/^https?:\/\//, '').replace(/\/.*$/, '');
    if (location.protocol === 'https:') this.ev.line('Uyarı: Sayfa HTTPS üzerinden açık. Tarayıcı, yerel ağdaki http:// makineye bağlantıyı engelleyebilir. Uygulamayı “Tek dosya olarak indir” ile indirip bilgisayarda/telefonda dosyadan açın.', 'sys');
    const tryOpen = (url: string) => new Promise<WebSocket>((res, rej) => {
      const ws = new WebSocket(url, ['arduino']);
      ws.binaryType = 'arraybuffer';
      const t = setTimeout(() => { ws.close(); rej(new Error('zaman aşımı')); }, 4000);
      ws.onopen = () => { clearTimeout(t); res(ws); };
      ws.onerror = () => { clearTimeout(t); rej(new Error('bağlanamadı')); };
    });
    const urls = [`ws://${h}:${this.port}/`, `ws://${h}/ws`, `ws://${h}:81/`];
    let lastErr: Error | null = null;
    for (const u of [...new Set(urls)]) {
      try { this.ws = await tryOpen(u); this.ev.line('WebSocket bağlandı: ' + u, 'sys'); break; } catch (e) { lastErr = e as Error; }
    }
    if (!this.ws) throw new Error(`Makineye bağlanılamadı (${h}). Aynı Wi-Fi ağında olduğunuzdan emin olun. ${lastErr?.message ?? ''}`);
    const dec = new TextDecoder();
    this.ws.onmessage = (e) => {
      if (typeof e.data === 'string') {
        const m = /^(CURRENT_ID|currentID|ACTIVE_ID|activeID):\s*(\d+)/.exec(e.data);
        if (m) { if (/current/i.test(m[1])) this.pageId = m[2]; return; }
        if (/^PING:/.test(e.data)) return;
        this.feed(e.data.endsWith('\n') ? e.data : e.data + '\n');
      } else this.feed(dec.decode(e.data as ArrayBuffer));
    };
    this.ws.onclose = () => { if (this.connected) { this.connected = false; this.stopPolling(); this.ev.close('Bağlantı kapandı'); } };
    this.connected = true;
    this.startPolling(500);
  }
  async close() { this.connected = false; this.stopPolling(); this.ws?.close(); this.ws = null; }
  async writeRaw(s: string) {
    if (this.cmdVia === 'ws' && this.ws?.readyState === WebSocket.OPEN) { this.ws.send(s); return; }
    const cmd = s.replace(/\n$/, '');
    await fetch(`${this.base}/command?commandText=${encodeURIComponent(cmd)}&PAGEID=${this.pageId}`, { mode: 'no-cors', cache: 'no-store' });
  }
  async realtime(ch: string) {
    if (this.ws?.readyState === WebSocket.OPEN && this.cmdVia === 'ws') { this.ws.send(ch); return; }
    await fetch(`${this.base}/command?commandText=${encodeURIComponent(ch)}&PAGEID=${this.pageId}`, { mode: 'no-cors', cache: 'no-store' });
  }
  /** Upload a file to the controller (flash or SD). */
  async upload(name: string, content: string | Blob, target: 'localfs' | 'sd') {
    const fd = new FormData();
    const blob = content instanceof Blob ? content : new Blob([content], { type: 'text/plain' });
    fd.append('path', '/');
    fd.append('/' + name + 'S', String(blob.size));
    fd.append('myfile', blob, '/' + name);
    const url = `${this.base}/${target === 'sd' ? 'upload' : 'files'}`;
    await fetch(url, { method: 'POST', body: fd, mode: 'no-cors' });
  }
}

// ---------------- USB / Web Serial ----------------
interface SerialPortLike { open(o: { baudRate: number }): Promise<void>; close(): Promise<void>; setSignals?(s: { dataTerminalReady?: boolean; requestToSend?: boolean }): Promise<void>; getInfo?(): { usbVendorId?: number; usbProductId?: number }; readable: ReadableStream<Uint8Array> | null; writable: WritableStream<Uint8Array> | null }
export class SerialConn extends Conn {
  kind: ConnKind = 'serial';
  port: SerialPortLike | null = null;
  reader: ReadableStreamDefaultReader<Uint8Array> | null = null;
  writer: WritableStreamDefaultWriter<Uint8Array> | null = null;
  constructor(ev: ConnEvents, public baud = 115200) { super(ev); }
  static supported() { return 'serial' in navigator; }
  async open() {
    const nav = navigator as unknown as { serial?: { requestPort(): Promise<SerialPortLike> } };
    if (!nav.serial) throw new Error('Bu tarayıcı USB seri bağlantıyı desteklemiyor. Bilgisayarda Chrome veya Edge kullanın.');
    this.port = await nav.serial.requestPort();
    try { await this.port.open({ baudRate: this.baud }); }
    catch (e) {
      const msg = (e as Error).message || '';
      if (/already open/i.test(msg)) throw new Error('Bu port zaten bu sayfada açık. Bağlantıyı kes ya da sayfayı yenile.');
      throw new Error('COM portu açılamadı: başka bir program kullanıyor. GRBL-Plotter’ı Görev Yöneticisi’nden tamamen kapat ya da USB kablosunu çıkarıp tak, sonra tekrar dene. (' + msg + ')');
    }
    // ESP32 (FluidNC) kartları: tarayıcı portu açınca DTR/RTS açık kalır ve kart reset/boot
    // modunda takılır → hiç cevap gelmez. Sinyalleri bırakıp kartın açılmasına izin ver.
    try { await this.port.setSignals?.({ dataTerminalReady: false, requestToSend: false }); } catch { /* */ }
    this.writer = this.port.writable!.getWriter();
    this.connected = true;
    this.readLoop();
    const info = this.port.getInfo?.() ?? {};
    const chip = ({ 0x1a86: 'CH340', 0x10c4: 'CP210x', 0x0403: 'FTDI', 0x303a: 'ESP32 USB' } as Record<number, string>)[info.usbVendorId ?? 0];
    this.ev.line(`USB bağlandı (${this.baud} baud${chip ? ', ' + chip : ''}). Makine açılıyor…`, 'sys');
    setTimeout(() => { if (this.connected) this.writeRaw('\n'); }, 1200);
    this.startPolling(400);
    // Hâlâ ses yoksa: önce yazılımsal reset, sonra kartı donanımsal olarak yeniden başlat, en son ipuçları.
    setTimeout(() => { if (this.connected && !this.heard) { this.ev.line('Cevap yok → yazılımsal reset (Ctrl-X) gönderiliyor…', 'sys'); this.writeRaw('\x18'); } }, 3000);
    setTimeout(() => { if (this.connected && !this.heard) this.hardReset(); }, 5500);
    setTimeout(() => {
      if (this.connected && !this.heard) this.ev.line(
        'Makineden hâlâ cevap yok. Kontrol et: (1) Doğru COM portunu mu seçtin? Listede birden fazla varsa diğerini dene. ' +
        '(2) GRBL-Plotter, LaserGRBL, UGS, Arduino Serial Monitor gibi başka bir program portu tutuyor olabilir: o programı tamamen kapat (sadece COM penceresini değil, ana pencereyi). ' +
        '(3) Ayarlar’daki baud hızı 115200 olmalı (GRBL 1.1 ve FluidNC varsayılanı). ' +
        '(4) Kablo sadece şarj kablosu olabilir; veri kablosuyla dene. (5) Makinenin güç adaptörü takılı mı?', 'sys');
    }, 9000);
  }
  heard = false;
  /** Kartı RTS ile yeniden başlatır (ESP32 EN pini). */
  async hardReset() {
    if (!this.port?.setSignals) return;
    this.ev.line('Kart yeniden başlatılıyor (RTS)…', 'sys');
    try {
      await this.port.setSignals({ dataTerminalReady: false, requestToSend: true });
      await new Promise((r) => setTimeout(r, 150));
      await this.port.setSignals({ dataTerminalReady: false, requestToSend: false });
      // Arduino (GRBL 1.1, CH340): reset DTR ile olur
      await new Promise((r) => setTimeout(r, 100));
      await this.port.setSignals({ dataTerminalReady: true, requestToSend: false });
      await new Promise((r) => setTimeout(r, 150));
      await this.port.setSignals({ dataTerminalReady: false, requestToSend: false });
    } catch { /* */ }
  }
  async readLoop() {
    const dec = new TextDecoder();
    while (this.port?.readable && this.connected) {
      this.reader = this.port.readable.getReader();
      try {
        for (;;) { const { value, done } = await this.reader.read(); if (done) break; if (value) { this.heard = true; this.feed(dec.decode(value, { stream: true })); } }
      } catch (e) { this.ev.line('Okuma hatası: ' + (e as Error).message, 'sys'); break; }
      finally { this.reader.releaseLock(); }
    }
    if (this.connected) { this.connected = false; this.stopPolling(); this.ev.close('USB bağlantısı kesildi'); }
  }
  async close() {
    this.connected = false; this.stopPolling();
    try { await this.reader?.cancel(); } catch { /* */ }
    try { this.writer?.releaseLock(); } catch { /* */ }
    try { await this.port?.close(); } catch { /* */ }
    this.port = null;
  }
  async writeRaw(s: string) {
    // extended realtime bytes (0x80–0xFF, e.g. 0x85 jog cancel) must go out as a single raw byte, not UTF-8
    const raw = s.length === 1 && s.charCodeAt(0) > 0x7f;
    await this.writer?.write(raw ? new Uint8Array([s.charCodeAt(0)]) : new TextEncoder().encode(s));
  }
}

// ---------------- Demo simulator ----------------
export class DemoConn extends Conn {
  kind: ConnKind = 'demo';
  x = 0; y = 0; z = 5; state = 'Idle'; queue: string[] = []; busy = false; speed = 25; feedRate = 3000; abs = true;
  hold = false; jogCancel = false;
  async open() {
    this.connected = true;
    this.ev.line('Demo makine hazır (gerçek cihaz yok, simülasyon ×' + this.speed + ')', 'sys');
    setTimeout(() => this.feed("Grbl 3.9 [FluidNC v3.9 (demo) '$' for help]\n"), 150);
    this.startPolling(250);
  }
  async close() { this.connected = false; this.stopPolling(); }
  async writeRaw(s: string) {
    if (s === '?') { this.feed(`<${this.state}|MPos:${this.x.toFixed(3)},${this.y.toFixed(3)},${this.z.toFixed(3)}|FS:${this.feedRate},0>\n`); return; }
    if (s === '!') { this.hold = true; this.state = 'Hold:0'; return; }
    if (s === '~') { this.hold = false; this.state = this.queue.length || this.busy ? 'Run' : 'Idle'; this.pump(); return; }
    if (s === '\x85') { this.queue = this.queue.filter((l) => !l.toUpperCase().startsWith('$J=')); this.jogCancel = true; return; }
    if (s === '\x18') { this.queue = []; this.hold = false; this.state = 'Idle'; this.feed('Grbl 3.9 [FluidNC demo]\n'); return; }
    for (const l of s.split('\n')) if (l.trim()) this.queue.push(l.trim());
    this.pump();
  }
  private async pump() {
    if (this.busy) return;
    this.busy = true;
    while (this.queue.length && this.connected) {
      if (this.hold) { await sleep(100); continue; }
      let l = this.queue.shift()!.toUpperCase().replace(/;.*/, '').trim();
      if (!l) { this.feed('ok\n'); continue; }
      let rel = false;
      if (l.startsWith('$J=')) { l = l.slice(3); rel = /G91/.test(l); this.jogCancel = false; }
      if (l.startsWith('$')) { if (l === '$H') { this.state = 'Home'; await sleep(600); this.x = 0; this.y = 0; } this.state = 'Idle'; this.feed(l === '$$' ? '$100=80\n$101=80\nok\n' : 'ok\n'); continue; }
      this.state = 'Run';
      const g = /G0?([0-4])(?!\d)/.exec(l);
      const P = /P([\d.]+)/.exec(l);
      if (g && g[1] === '4' && P) { await sleep((parseFloat(P[1]) * 1000) / this.speed); this.feed('ok\n'); continue; }
      if (/M0\b/.test(l)) { this.feed('ok\n'); this.hold = true; this.state = 'Hold:0'; continue; }
      const F = /F([\d.]+)/.exec(l); if (F) this.feedRate = parseFloat(F[1]);
      const X = /X([-\d.]+)/.exec(l), Y = /Y([-\d.]+)/.exec(l), Z = /Z([-\d.]+)/.exec(l);
      const nx = X ? parseFloat(X[1]) + (rel ? this.x : 0) : this.x, ny = Y ? parseFloat(Y[1]) + (rel ? this.y : 0) : this.y;
      const dist = Math.hypot(nx - this.x, ny - this.y);
      const rate = g && g[1] === '0' ? 8000 : this.feedRate;
      const ms = (dist / (rate / 60)) * 1000 / this.speed;
      // ack early (planner buffer) then move
      this.feed('ok\n');
      if (ms > 4) await sleep(ms); else await sleep(0);
      if (this.jogCancel) { this.jogCancel = false; continue; }
      this.x = nx; this.y = ny; if (Z) this.z = parseFloat(Z[1]);
    }
    this.busy = false;
    if (!this.hold) this.state = 'Idle';
  }
}
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

// ---------------- Streaming ----------------
export function cleanGcode(text: string): string[] {
  return text.split(/\r?\n/).map((l) => l.replace(/\(.*?\)/g, '').replace(/;.*/, '').trim()).filter(Boolean);
}

export class Streamer {
  lines: string[]; sent = 0; acked = 0; errors: string[] = [];
  private inflight: number[] = [];
  private budget: number;
  running = false; paused = false; stopped = false;
  startedAt = 0; pausedMs = 0; private pauseStart = 0;
  onProgress: (acked: number, total: number) => void = () => {};
  onDone: (ok: boolean) => void = () => {};
  constructor(public c: Conn, gcode: string, budget = 120) { this.lines = cleanGcode(gcode); this.budget = budget; }
  start() {
    this.running = true; this.startedAt = performance.now();
    this.c.onAck = (ok, msg) => {
      if (!this.running) return;
      this.inflight.shift();
      this.acked++;
      if (!ok) this.errors.push(`Satır ${this.acked}: ${msg}`);
      this.onProgress(this.acked, this.lines.length);
      if (this.acked >= this.lines.length) { this.finish(true); return; }
      this.pump();
    };
    this.pump();
  }
  private pump() {
    if (!this.running || this.paused) return;
    let used = this.inflight.reduce((a, b) => a + b, 0);
    while (this.sent < this.lines.length) {
      const l = this.lines[this.sent], n = l.length + 1;
      if (used + n > this.budget && this.inflight.length) break;
      this.inflight.push(n); used += n; this.sent++;
      this.c.writeRaw(l + '\n').catch(() => {});
    }
  }
  pause() { if (!this.running || this.paused) return; this.paused = true; this.pauseStart = performance.now(); this.c.realtime('!'); }
  resume() { if (!this.paused) return; this.paused = false; this.pausedMs += performance.now() - this.pauseStart; this.c.realtime('~'); this.pump(); }
  async stop() {
    this.stopped = true; this.running = false;
    await this.c.realtime('!').catch(() => {});
    await new Promise((r) => setTimeout(r, 200));
    await this.c.realtime('\x18').catch(() => {});
    this.onDone(false);
  }
  elapsed() { return (performance.now() - this.startedAt - this.pausedMs - (this.paused ? performance.now() - this.pauseStart : 0)) / 1000; }
  private finish(ok: boolean) { this.running = false; this.c.onAck = () => {}; this.onDone(ok); }
}
