// Küçük yardımcılar.

/** DOM kurucu: el('button.tus', {onclick, title}, 'yazı', alt...) */
export function el(spec, props, ...kids) {
  const [tag, ...cls] = spec.split(".");
  const n = document.createElement(tag || "div");
  if (cls.length) n.className = cls.join(" ");
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "html") n.innerHTML = v;
    else if (k === "style") typeof v === "string" ? (n.style.cssText = v) : Object.entries(v).forEach(([a, b]) => n.style.setProperty(a, b));
    else if (k === "data") Object.assign(n.dataset, v);
    else if (k.startsWith("on")) n.addEventListener(k.slice(2), v);
    else if (v === true) n.setAttribute(k, "");
    else n.setAttribute(k, v);
  }
  add(n, kids);
  return n;
}
// Koşullu çocuklar (`x && el(…)`) için: false, null ve undefined yazıya dönüşmez. Çıplak append bunları "false" diye yazar.
export function add(n, kids) {
  for (const k of kids) {
    if (k === undefined || k === null || k === false) continue;
    if (Array.isArray(k)) add(n, k);
    else n.append(k);
  }
}

export const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
export const uid = () => "m" + Date.now().toString(36) + Math.random().toString(36).slice(2, 7);

export function debounce(fn, ms) {
  let t = 0;
  const f = (...a) => {
    clearTimeout(t);
    t = setTimeout(() => { t = 0; fn(...a); }, ms);
  };
  f.flush = (...a) => { if (t) { clearTimeout(t); t = 0; fn(...a); } };
  return f;
}

export async function sha256(buf) {
  if (crypto.subtle) {
    const d = new Uint8Array(await crypto.subtle.digest("SHA-256", buf));
    return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
  }
  // Güvenli olmayan adreste (yerel ağ) crypto.subtle yok: basit ama yeterli bir özet.
  const b = new Uint8Array(buf);
  let a = 0x811c9dc5, c = 0x1000193;
  for (let i = 0; i < b.length; i++) { a = Math.imul(a ^ b[i], 16777619); c = Math.imul(c + b[i], 2654435761) ^ (c >>> 13); }
  return "x" + (a >>> 0).toString(16) + (c >>> 0).toString(16) + b.length.toString(16);
}

const AY = ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"];
const two = (n) => String(n).padStart(2, "0");
export const saat = (t) => { const d = new Date(t); return two(d.getHours()) + ":" + two(d.getMinutes()); };
export const tarih = (t) => { const d = new Date(t); return `${d.getDate()} ${AY[d.getMonth()]} ${d.getFullYear()}`; };

/** "az önce", "12 dk önce", "bugün 14:05", "dün 09:30", "3 Oca 2027" */
export function neZaman(t) {
  const now = Date.now(), dk = Math.round((now - t) / 60000);
  if (dk < 1) return "az önce";
  if (dk < 60) return `${dk} dk önce`;
  const gun = (x) => { const d = new Date(x); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime(); };
  const fark = Math.round((gun(now) - gun(t)) / 86400000);
  if (fark === 0) return "bugün " + saat(t);
  if (fark === 1) return "dün " + saat(t);
  if (fark < 7) return `${fark} gün önce`;
  return tarih(t);
}

export const boyut = (b) => (b > 1048576 ? (b / 1048576).toFixed(1).replace(".", ",") + " MB" : Math.max(1, Math.round(b / 1024)) + " KB");

/** ".pdf" uzantısı olmadan ad. */
export const adi = (n) => String(n || "Adsız").replace(/\.pdf$/i, "").trim() || "Adsız";

/** Dosya adına uygun metin. */
export const dosyaAdi = (n) => adi(n).replace(/[\\/:*?"<>|\u0000-\u001f]+/g, " ").replace(/\s+/g, " ").trim().slice(0, 120) || "belge";

export const dokunmatik = () =>
  /iPhone|iPad|iPod|Android/i.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
/** Cihaza göre tarif: farede sağ tık, parmakta basılı tutma. */
export const tarif = () => (dokunmatik() ? "yazıya basılı tut, seç, çubuktan renge dokun" : "yazıyı seç, sağ tıkla, Vurgula de");
export const mac = () => /Mac|iPhone|iPad/.test(navigator.platform || "") || /Mac OS X/.test(navigator.userAgent);
/** Kısayol yazısı: Windows'ta "Ctrl+S", Mac'te "⌘S". */
export const tus = (k) => (mac() ? k.replace("Ctrl+", "⌘").replace("Shift+", "⇧") : k);
export const sakin = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Aynı ada göre hep aynı "el titremesi": kalem izi her çizimde aynı kalır. */
export function zar(seed) {
  let h = 2166136261;
  for (let i = 0; i < seed.length; i++) h = Math.imul(h ^ seed.charCodeAt(i), 16777619);
  return () => {
    h = Math.imul(h ^ (h >>> 15), 2246822507);
    h = Math.imul(h ^ (h >>> 13), 3266489909);
    h ^= h >>> 16;
    return (h >>> 0) / 4294967296;
  };
}

export function script(src) {
  return new Promise((res, rej) => {
    const s = document.createElement("script");
    s.src = src;
    s.onload = res;
    s.onerror = () => rej(new Error("yüklenemedi: " + src));
    document.head.append(s);
  });
}

export async function kopyala(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    const t = el("textarea", { style: "position:fixed;opacity:0;left:0;top:0" });
    t.value = text;
    document.body.append(t);
    t.select();
    let ok = false;
    try { ok = document.execCommand("copy"); } catch {}
    t.remove();
    return ok;
  }
}
