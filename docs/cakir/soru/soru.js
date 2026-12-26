// ÇAKIR — Soru çözüm bölümü (tarayıcı tarafı).
// 1) PDF ya da fotoğrafı sayfalara çizer, beyaz boşluklara bakarak soruları tek tek keser.
// 2) Çözüm adımlarını EMA Lightning (Apache 2.0, çevrimdışı Türkçe ses) ile sakin tempoda seslendirir.
// 3) Soru setlerini bu cihazda (IndexedDB) saklar.
import { EMA, wavBlob, RATE } from "./tts.js";
import { makeVideo, previewFrames } from "./video.js";

const PDFJS = new URL("./pdfjs/", import.meta.url).href; // yerel kopya: pdfjs-dist 6.5.438 (Apache 2.0)
const MODELS = "https://huggingface.co/ozcancelik/ema-lightning-onnx/resolve/main/";

let pdfjs = null;
async function loadPdf() {
  if (!pdfjs) {
    pdfjs = await import(PDFJS + "pdf.min.mjs");
    pdfjs.GlobalWorkerOptions.workerSrc = PDFJS + "pdf.worker.min.mjs";
  }
  return pdfjs;
}

// ---------------------------------------------------------------- sayfalar

async function pagesOf(bytes, mime) {
  const out = [];
  if (/pdf/i.test(mime)) {
    const lib = await loadPdf();
    const doc = await lib.getDocument({ data: bytes }).promise;
    const n = Math.min(doc.numPages, 40);
    for (let i = 1; i <= n; i++) {
      const page = await doc.getPage(i);
      const v1 = page.getViewport({ scale: 1 });
      const scale = Math.min(3, 1500 / v1.width);
      const vp = page.getViewport({ scale });
      const c = document.createElement("canvas");
      c.width = Math.round(vp.width);
      c.height = Math.round(vp.height);
      const ctx = c.getContext("2d");
      ctx.fillStyle = "#fff";
      ctx.fillRect(0, 0, c.width, c.height);
      await page.render({ canvasContext: ctx, viewport: vp, canvas: c }).promise;
      out.push({ canvas: c, photo: false });
    }
    return { pages: out, total: doc.numPages };
  }
  const bmp = await createImageBitmap(new Blob([bytes], { type: mime || "image/jpeg" }));
  const scale = Math.min(1, 1600 / bmp.width);
  const c = document.createElement("canvas");
  c.width = Math.round(bmp.width * scale);
  c.height = Math.round(bmp.height * scale);
  c.getContext("2d").drawImage(bmp, 0, 0, c.width, c.height);
  out.push({ canvas: c, photo: true });
  return { pages: out, total: 1 };
}

// ---------------------------------------------------------------- kesme

// Mürekkep haritası: fotoğrafta gölge/ışık farkı için yerel ortalamaya göre eşik.
function inkMap(canvas, photo) {
  const W = canvas.width, H = canvas.height;
  const d = canvas.getContext("2d").getImageData(0, 0, W, H).data;
  const g = new Float32Array(W * H);
  for (let i = 0, j = 0; i < g.length; i++, j += 4) g[i] = 0.299 * d[j] + 0.587 * d[j + 1] + 0.114 * d[j + 2];
  const ink = new Uint8Array(W * H);
  if (!photo) {
    for (let i = 0; i < g.length; i++) ink[i] = g[i] < 175 ? 1 : 0;
    return ink;
  }
  const S = new Float64Array((W + 1) * (H + 1));
  for (let y = 0; y < H; y++) {
    let row = 0;
    for (let x = 0; x < W; x++) {
      row += g[y * W + x];
      S[(y + 1) * (W + 1) + x + 1] = S[y * (W + 1) + x + 1] + row;
    }
  }
  const r = Math.max(8, Math.round(W / 40));
  for (let y = 0; y < H; y++) {
    const y0 = Math.max(0, y - r), y1 = Math.min(H, y + r + 1);
    for (let x = 0; x < W; x++) {
      const x0 = Math.max(0, x - r), x1 = Math.min(W, x + r + 1);
      const sum = S[y1 * (W + 1) + x1] - S[y0 * (W + 1) + x1] - S[y1 * (W + 1) + x0] + S[y0 * (W + 1) + x0];
      const mean = sum / ((y1 - y0) * (x1 - x0));
      ink[y * W + x] = g[y * W + x] < mean * 0.78 && g[y * W + x] < 200 ? 1 : 0;
    }
  }
  return ink;
}

// Uzun dikey çizgileri (sütun çizgisi, sayfa kenarı, fotoğraftaki masa kenarı) sil: yazı satırlarını
// birbirine bağlayıp soru aralarındaki boşluğu yok ediyorlar. Harfler bu boydan kısadır.
function dropVerticalLines(ink, W, H) {
  const L = Math.max(30, Math.round(H * 0.03));
  for (let x = 0; x < W; x++) {
    let s = -1;
    for (let y = 0; y <= H; y++) {
      const on = y < H && ink[y * W + x];
      if (on && s < 0) s = y;
      if (!on && s >= 0) {
        if (y - s >= L) for (let k = s; k < y; k++) ink[k * W + x] = 2; // 2: çizgi (sütun bulmada sayılır)
        s = -1;
      }
    }
  }
}

function median(a) {
  if (!a.length) return 0;
  const s = [...a].sort((x, y) => x - y);
  return s[Math.floor(s.length / 2)];
}

// İki sütun mu? Ortadaki boş şerit ya da dikey çizgi. Dönüş: sütunlar + ortadaki şerit (başlık gibi
// iki sütunu kesen satırları bulmak için) + varsa ayraç çizgisinin kendisi.
function columnsOf(ink, W, H) {
  const y0 = Math.round(H * 0.08), y1 = Math.round(H * 0.92);
  const col = new Int32Array(W);
  for (let y = y0; y < y1; y++) for (let x = 0; x < W; x++) col[x] += ink[y * W + x];
  const span = y1 - y0;
  const a = Math.round(W * 0.33), b = Math.round(W * 0.67);
  const one = { cols: [[0, W]], band: null, line: null };
  // dikey ayraç çizgisi: kalınlığı kadar komşu sütunları da al
  for (let x = a; x < b; x++) {
    if (col[x] <= span * 0.5) continue;
    let r = x;
    while (r + 1 < W && col[r + 1] > span * 0.3) r++;
    let l = x;
    while (l - 1 >= 0 && col[l - 1] > span * 0.3) l--;
    const m = Math.max(3, Math.round(W * 0.008));
    return { cols: [[0, l - 2], [r + 3, W]], band: [l - m, r + m], line: [l - 2, r + 2] };
  }
  // en uzun boş şerit
  let best = 0, bestAt = -1, run = 0;
  for (let x = a; x < b; x++) {
    if (col[x] <= span * 0.004) {
      run++;
      if (run > best) { best = run; bestAt = x - Math.floor(run / 2); }
    } else run = 0;
  }
  if (bestAt < 0) return one;
  // iki yanda da gerçekten yazı olmalı
  const left = col.slice(0, bestAt).reduce((p, v) => p + v, 0);
  const right = col.slice(bestAt).reduce((p, v) => p + v, 0);
  if (best >= W * 0.012 && left > span * 2 && right > span * 2) {
    const h = Math.max(1, Math.floor(best / 2) - 1);
    return { cols: [[0, bestAt], [bestAt, W]], band: [bestAt - h, bestAt + h], line: null };
  }
  return one;
}

// Ortadaki şeridi kesen satırlar (sayfa başlığı, iki sütuna yayılan soru): sütunlara katılmaz.
function fullRows(ink, W, H, band, line) {
  const full = new Uint8Array(H);
  if (!band) return full;
  for (let y = 0; y < H; y++) {
    let n = 0;
    for (let x = Math.max(0, band[0]); x <= Math.min(W - 1, band[1]); x++) {
      if (line && x >= line[0] && x <= line[1]) continue;
      n += ink[y * W + x];
    }
    full[y] = n >= 2 ? 1 : 0;
  }
  // tek satırlık delikleri kapat (harf arası boşluk)
  for (let y = 1; y + 1 < H; y++) if (!full[y] && full[y - 1] && full[y + 1]) full[y] = 1;
  return full;
}

function blocksOf(ink, W, H, x0, x1, sens, rowMask = null) {
  const row = new Int32Array(H);
  for (let y = 0; y < H; y++) {
    if (rowMask && !rowMask[y]) continue;
    let n = 0;
    for (let x = x0; x < x1; x++) n += ink[y * W + x];
    row[y] = n;
  }
  const minInk = Math.max(2, Math.round((x1 - x0) * 0.004)); // fotoğraf gürültüsü satır sayılmasın
  const lines = [];
  let s = -1;
  for (let y = 0; y < H; y++) {
    const on = row[y] >= minInk;
    if (on && s < 0) s = y;
    if (!on && s >= 0) { lines.push([s, y]); s = -1; }
  }
  if (s >= 0) lines.push([s, H]);
  if (!lines.length) return [];
  const gaps = [];
  for (let i = 1; i < lines.length; i++) gaps.push(lines[i][0] - lines[i - 1][1]);
  // satır arası boşluğun katı kadar boşluk: soru ayrımı. sens: 0 az böl … 1 çok böl
  const f = 3.4 - 2.0 * sens;
  // üst sınır: seyrek satırlarda (başlık + sayfa no) her şey tek parçaya birleşmesin
  const gapT = Math.min(H * 0.045, Math.max(H * (0.03 - 0.016 * sens), median(gaps) * f));
  const out = [];
  let cur = [...lines[0]];
  for (let i = 1; i < lines.length; i++) {
    if (lines[i][0] - cur[1] < gapT) cur[1] = lines[i][1];
    else { out.push(cur); cur = [...lines[i]]; }
  }
  out.push(cur);
  // sayfa no / başlık gibi ince parçalar: komşusuna kat ya da at
  const res = [];
  for (const blk of out) {
    const h = blk[1] - blk[0];
    if (h < H * 0.018) {
      const edge = blk[0] < H * 0.06 || blk[1] > H * 0.95;
      if (edge) continue;
      if (res.length && blk[0] - res[res.length - 1][1] < gapT * 1.6) { res[res.length - 1][1] = blk[1]; continue; }
      continue;
    }
    res.push(blk);
  }
  // yatay sınırlar
  return res.map(([a, b]) => {
    let l = x1, r = x0;
    for (let y = a; y < b; y++) {
      if (rowMask && !rowMask[y]) continue;
      for (let x = x0; x < x1; x++) if (ink[y * W + x]) { if (x < l) l = x; if (x > r) r = x; }
    }
    return { x: l, y: a, w: Math.max(1, r - l + 1), h: b - a };
  });
}

function crop(canvas, b, line = null) {
  const pad = Math.round(canvas.width * 0.012);
  const x = Math.max(0, b.x - pad), y = Math.max(0, b.y - pad);
  const w = Math.min(canvas.width - x, b.w + pad * 2), h = Math.min(canvas.height - y, b.h + pad * 2);
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  const ctx = c.getContext("2d");
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, w, h);
  ctx.drawImage(canvas, x, y, w, h, 0, 0, w, h);
  if (line && line[1] >= x && line[0] <= x + w) {
    ctx.fillStyle = "#fff";
    ctx.fillRect(line[0] - x, 0, line[1] - line[0] + 1, h);
  }
  return { url: c.toDataURL("image/jpeg", 0.86), w, h };
}

let lastPages = null;

async function split(bytes, mime, sens = 0.5, reuse = false) {
  const { pages, total } = reuse && lastPages ? lastPages : await pagesOf(bytes, mime);
  lastPages = { pages, total };
  const out = [];
  pages.forEach(({ canvas, photo }, pi) => {
    const W = canvas.width, H = canvas.height;
    const ink = inkMap(canvas, photo);
    const lay = photo ? { cols: [[0, W]], band: null, line: null } : columnsOf(ink, W, H);
    dropVerticalLines(ink, W, H);
    for (let i = 0; i < ink.length; i++) if (ink[i] === 2) ink[i] = 0;
    const full = fullRows(ink, W, H, lay.band, lay.line);
    const colMask = lay.band ? full.map((f) => 1 - f) : null;
    // okuma sırası: geniş bant (başlık, iki sütuna yayılan soru) → altındaki sol sütun → sağ sütun → sonraki bant
    const wide = lay.band && full.some((f) => f) ? blocksOf(ink, W, H, 0, W, sens, full) : [];
    const ys = wide.map((b) => b.y).sort((p, q) => p - q);
    const region = (y) => ys.filter((v) => v < y).length;
    const found = wide.map((b) => ({ ...b, k: [ys.indexOf(b.y) + 0.5, 0, b.y] }));
    lay.cols.forEach(([x0, x1], ci) => {
      for (const b of blocksOf(ink, W, H, x0, x1, sens, colMask)) found.push({ ...b, k: [region(b.y), ci, b.y] });
    });
    found.sort((p, q) => p.k[0] - q.k[0] || p.k[1] - q.k[1] || p.k[2] - q.k[2]);
    for (const b of found) {
      // çok küçük kalanlar (tek satır işaret) soru değildir
      if (b.h < H * 0.025 && b.w < W * 0.2) continue;
      out.push({ p: pi + 1, ...crop(canvas, b, lay.line) });
    }
    if (photo && out.length === 0) out.push({ p: 1, ...crop(canvas, { x: 0, y: 0, w: W, h: H }) });
  });
  return JSON.stringify({ total, items: out });
}

// ---------------------------------------------------------------- ses

let tts = null, loading = null, state = "idle", progress = 0;

function prepare() {
  if (tts) return Promise.resolve(true);
  if (!loading) {
    state = "loading";
    loading = EMA.load("wasm", MODELS, (_stage, f) => { progress = f; })
      .then((e) => { tts = e; state = "ready"; progress = 1; return true; })
      .catch((err) => { console.error(err); state = "error"; loading = null; return false; });
  }
  return loading;
}

// Cümle cümle üretir, aralarına düşünme payı koyar. speed < 1: daha yavaş.
async function synthPCM(text, speed = 0.86, lead = 0.2) {
  if (!(await prepare())) throw new Error("ses motoru yüklenemedi");
  // "8. soru" gibi sıra sayılarında durma: rakamdan sonraki nokta cümle sonu değildir
  const parts = String(text).split(/(?<=[^\d\s][.!?…:]|[!?…:])\s+/).map((s) => s.trim()).filter(Boolean);
  const chunks = [new Float32Array(Math.round(lead * RATE))]; // ilk hece kesilmesin
  for (const p of parts) {
    for await (const a of tts.stream(p, { speed, seed: 7 })) chunks.push(a);
    const end = p[p.length - 1];
    const pause = end === "?" ? 1.0 : end === ":" ? 0.45 : 0.65;
    chunks.push(new Float32Array(Math.round(pause * RATE)));
  }
  // son cümlenin arkasındaki boşluğu video zaman çizelgesi kendi ekler
  chunks.pop();
  const n = chunks.reduce((a, c) => a + c.length, 0);
  const out = new Float32Array(n);
  let o = 0;
  for (const c of chunks) { out.set(c, o); o += c.length; }
  return out;
}

async function synth(text, speed = 0.86) {
  const pcm = await synthPCM(text, speed);
  return URL.createObjectURL(wavBlob([pcm, new Float32Array(Math.round(0.65 * RATE))]));
}

let audio = null, resolveEnd = null;
function play(url) {
  stop();
  return new Promise((res) => {
    audio = new Audio(url);
    resolveEnd = res;
    audio.onended = () => { resolveEnd = null; res(true); };
    audio.onerror = () => { resolveEnd = null; res(false); };
    audio.play().catch(() => { resolveEnd = null; res(false); });
  });
}
function stop() {
  if (audio) { audio.pause(); audio = null; }
  if (resolveEnd) { const r = resolveEnd; resolveEnd = null; r(false); }
}
function pause() { if (audio) audio.pause(); }
function resume() { if (audio) audio.play(); }

// ---------------------------------------------------------------- saklama

function db() {
  return new Promise((res, rej) => {
    const r = indexedDB.open("cakir-soru", 2);
    r.onupgradeneeded = () => {
      for (const n of ["sets", "videos"]) if (!r.result.objectStoreNames.contains(n)) r.result.createObjectStore(n);
    };
    r.onsuccess = () => res(r.result);
    r.onerror = () => rej(r.error);
  });
}
async function tx(mode, fn, store = "sets") {
  const d = await db();
  return new Promise((res, rej) => {
    const t = d.transaction(store, mode);
    const st = t.objectStore(store);
    const req = fn(st);
    t.oncomplete = () => res(req ? req.result : true);
    t.onerror = () => rej(t.error);
  });
}

// ---------------------------------------------------------------- Gemini (kullanıcının kendi anahtarı)
// Anahtar yalnızca bu tarayıcıda (localStorage) durur; buluta, koda, hiçbir yere gitmez.
const KEY = "cakir-gemini-key", MODEL = "cakir-gemini-model";
const API = "https://generativelanguage.googleapis.com/v1beta/";

async function pickModel(key) {
  const cached = localStorage.getItem(MODEL);
  if (cached) return cached;
  let best = "gemini-2.5-flash", bestV = 0;
  try {
    const r = await fetch(API + "models?pageSize=200", { headers: { "x-goog-api-key": key } });
    if (r.ok) {
      for (const m of (await r.json()).models || []) {
        const name = (m.name || "").replace("models/", "");
        if (!(m.supportedGenerationMethods || []).includes("generateContent")) continue;
        const mm = /^gemini-(\d+(?:\.\d+)?)-flash$/.exec(name); // kararlı "flash" sürümleri
        if (mm && +mm[1] > bestV) { bestV = +mm[1]; best = name; }
      }
    }
  } catch {}
  localStorage.setItem(MODEL, best);
  return best;
}

async function geminiSolve(prompt, imageDataUrl) {
  const key = localStorage.getItem(KEY);
  if (!key) return JSON.stringify({ error: "nokey" });
  const model = await pickModel(key);
  const parts = [{ text: prompt }];
  if (imageDataUrl) {
    const [head, data] = imageDataUrl.split(",");
    const mime = (/data:([^;]+)/.exec(head) || [])[1] || "image/jpeg";
    parts.push({ inline_data: { mime_type: mime, data } });
  }
  const body = {
    contents: [{ role: "user", parts }],
    generationConfig: { temperature: 0.3, responseMimeType: "application/json" },
  };
  let r;
  try {
    r = await fetch(API + `models/${model}:generateContent`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": key },
      body: JSON.stringify(body),
    });
  } catch (e) {
    return JSON.stringify({ error: "net" });
  }
  if (!r.ok) {
    let msg = "";
    try { msg = (await r.json()).error?.message || ""; } catch {}
    if (r.status === 404) localStorage.removeItem(MODEL);
    const kind = r.status === 400 && /key/i.test(msg) ? "badkey" : r.status === 403 ? "badkey" : r.status === 429 ? "quota" : "http";
    return JSON.stringify({ error: kind, status: r.status, message: msg.slice(0, 300) });
  }
  const j = await r.json();
  const text = (j.candidates?.[0]?.content?.parts || []).map((p) => p.text || "").join("");
  if (!text) return JSON.stringify({ error: "empty", message: j.promptFeedback?.blockReason || "" });
  return JSON.stringify({ text, model });
}

// ---------------------------------------------------------------- video

let actx = null;
// Dokunma anında çağrılır: iPhone'da ses bağlamı ancak kullanıcı dokununca açılır.
function unlockAudio() {
  try {
    if (!actx) actx = new (window.AudioContext || window.webkitAudioContext)({ sampleRate: RATE });
    if (actx.state !== "running") actx.resume();
  } catch {}
  return true;
}

let vstate = { stage: "idle", p: 0, error: "" };
let overlay = null;

function makeOverlay() {
  const o = document.createElement("div");
  o.style.cssText = "position:fixed;inset:0;z-index:99999;background:rgba(10,12,18,.92);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;font-family:-apple-system,Segoe UI,Roboto,sans-serif;color:#fff;padding:16px;box-sizing:border-box";
  document.body.appendChild(o);
  return o;
}

async function videoMake(sceneJson, imageDataUrl, key, speed = 0.86) {
  const scene = JSON.parse(sceneJson);
  vstate = { stage: "ses", p: 0, error: "" };
  unlockAudio();
  const o = makeOverlay();
  overlay = o;
  const title = document.createElement("div");
  title.style.cssText = "font-weight:800;font-size:18px";
  title.textContent = "Video çözüm hazırlanıyor…";
  const canvas = document.createElement("canvas");
  canvas.style.cssText = "width:min(92vw,1000px);aspect-ratio:16/9;border-radius:14px;background:#ece7dc;box-shadow:0 10px 40px rgba(0,0,0,.4)";
  const bar = document.createElement("div");
  bar.style.cssText = "width:min(92vw,1000px);height:6px;border-radius:3px;background:rgba(255,255,255,.15);overflow:hidden";
  const fill = document.createElement("div");
  fill.style.cssText = "height:100%;width:0;background:#c98b7f;transition:width .2s";
  bar.appendChild(fill);
  const info = document.createElement("div");
  info.style.cssText = "font-size:13px;opacity:.75;text-align:center;max-width:560px";
  info.textContent = "Ses hazırlanıyor. Bu ekranı kapatma.";
  o.append(title, canvas, bar, info);
  const labels = { ses: "Anlatım seslendiriliyor", video: "Animasyon çiziliyor", kayit: "Video kaydediliyor (gerçek zamanlı)" };
  try {
    const { blob, seconds } = await makeVideo(scene, imageDataUrl, (t) => synthPCM(t, speed), {
      actx,
      canvas,
      onProgress: (stage, p) => {
        vstate = { stage, p, error: "" };
        const total = stage === "ses" ? p * 0.3 : 0.3 + p * 0.7;
        fill.style.width = `${Math.round(total * 100)}%`;
        if (labels[stage]) info.textContent = `${labels[stage]}… %${Math.round(p * 100)}. Bu ekranı kapatma.`;
      },
    });
    await tx("readwrite", (s) => s.put({ blob, seconds, type: blob.type, made: Date.now() }, key), "videos");
    vstate = { stage: "bitti", p: 1, error: "" };
    o.remove();
    overlay = null;
    return JSON.stringify({ ok: true, seconds, type: blob.type, size: blob.size });
  } catch (e) {
    console.error(e);
    vstate = { stage: "hata", p: 0, error: String(e && e.message || e) };
    o.remove();
    overlay = null;
    return JSON.stringify({ ok: false, error: vstate.error });
  }
}

async function videoHas(key) {
  const v = await tx("readonly", (s) => s.get(key), "videos");
  return !!v;
}

async function videoShow(key, name) {
  const v = await tx("readonly", (s) => s.get(key), "videos");
  if (!v) return false;
  const url = URL.createObjectURL(v.blob);
  const o = makeOverlay();
  const video = document.createElement("video");
  video.src = url;
  video.controls = true;
  video.playsInline = true;
  video.autoplay = true;
  video.style.cssText = "width:min(94vw,1100px);max-height:78vh;border-radius:14px;background:#ece7dc";
  const row = document.createElement("div");
  row.style.cssText = "display:flex;gap:10px;flex-wrap:wrap;justify-content:center";
  const btn = (txt, bg) => {
    const b = document.createElement("button");
    b.textContent = txt;
    b.style.cssText = `border:0;border-radius:12px;padding:12px 18px;font-weight:700;font-size:15px;color:#fff;background:${bg};cursor:pointer`;
    row.appendChild(b);
    return b;
  };
  const ext = v.type.includes("mp4") ? "mp4" : "webm";
  const fname = `${name || "cozum"}.${ext}`;
  const save = btn("Kaydet / Paylaş", "#8a4e44");
  const close = btn("Kapat", "#3a3634");
  const meta = document.createElement("div");
  meta.style.cssText = "font-size:12px;opacity:.6";
  meta.textContent = `${Math.round(v.seconds)} sn • ${(v.blob.size / 1048576).toFixed(1)} MB • ${ext.toUpperCase()}`;
  o.append(video, row, meta);
  save.onclick = async () => {
    const file = new File([v.blob], fname, { type: v.type });
    if (navigator.canShare && navigator.canShare({ files: [file] })) {
      try { await navigator.share({ files: [file], title: "Video çözüm" }); return; } catch (e) { if (e && e.name === "AbortError") return; }
    }
    const a = document.createElement("a");
    a.href = url;
    a.download = fname;
    document.body.appendChild(a);
    a.click();
    a.remove();
  };
  return new Promise((res) => {
    close.onclick = () => { video.pause(); o.remove(); URL.revokeObjectURL(url); res(true); };
  });
}

window.cakirSoru = {
  split: (bytes, mime, sens, reuse) => split(bytes, mime, sens, reuse),
  prepare,
  ttsState: () => state,
  ttsProgress: () => progress,
  synth,
  play,
  stop,
  pause,
  resume,
  revoke: (url) => URL.revokeObjectURL(url),
  save: (key, json) => tx("readwrite", (s) => s.put(json, key)).then(() => true),
  load: (key) => tx("readonly", (s) => s.get(key)).then((v) => v ?? null),
  remove: (key) => tx("readwrite", (s) => s.delete(key)).then(() => true),
  keys: () => tx("readonly", (s) => s.getAllKeys()).then((k) => JSON.stringify(k)),
  hasKey: () => !!localStorage.getItem(KEY),
  setKey: (k) => { localStorage.setItem(KEY, String(k).trim()); localStorage.removeItem(MODEL); return true; },
  clearKey: () => { localStorage.removeItem(KEY); localStorage.removeItem(MODEL); return true; },
  geminiSolve,
  unlockAudio,
  videoMake,
  videoHas,
  videoShow,
  videoRemove: (key) => tx("readwrite", (s) => s.delete(key), "videos").then(() => true),
  videoState: () => JSON.stringify(vstate),
  // test için
  _preview: (sceneJson, img, times) => previewFrames(JSON.parse(sceneJson), img, null, times, document.createElement("canvas")).then((r) => JSON.stringify(r)),
  _pcm: (t) => synthPCM(t),
};
