// ÇAKIR PDF — açılış ve dosya akışı.
// PDF'i tarayıcıda açar, üstüne yapılan işaretleri bu cihazda saklar, istenince işaretli PDF üretir.
import { S, on, emit, yukle, hepsi, kaydet, hemenKaydet } from "./durum.js";
import { store, cakir, ayar, ayarla } from "./store.js";
import { belgeAc, goster, bosalt, kucukResim, kagitUygula, dondur, motor, kap } from "./gorunum.js";
import { dene, deneBitir, aracSec } from "./araclar.js";
import { kur as panelKur, bulKapat } from "./paneller.js";
import { evCiz } from "./ev.js";
import { parolaSor, adlandir, yardim, kurPenceresi } from "./pencereler.js";
import { kapat, tost, pencere, pencereKapat } from "./arayuz.js";
import { bizden, ayikla } from "./kaydet.js";
import { el, sha256, adi, debounce, dokunmatik, tarif } from "./util.js";
import { icon } from "./icons.js";
import { gomulu, cakirdanAl, cakiraDon } from "./gomulu.js";

const $ = (id) => document.getElementById(id);
const BASLIK = "ÇAKIR PDF";

// ---------------------------------------------------------------- belge aç

const pdfMi = (u8) => { const s = new TextDecoder("latin1").decode(u8.subarray(0, 1024)); return s.includes("%PDF-"); };
let mesgul = false;
function bekle(text) {
  const box = el("div.pencere", { style: "width:min(360px,100%);text-align:center" }, el("h2", {}, text), el("div.cubuk", {}, el("i", { style: "width:12%" })));
  const perde = el("div.perde", {}, box);
  const t = setTimeout(() => $("katman").append(perde), 220); // hemen açılan dosyada yanıp sönmesin
  return { oran: (v) => { box.querySelector("i").style.width = Math.round(12 + v * 84) + "%"; }, bitir: () => { clearTimeout(t); perde.remove(); } };
}

/** Yeni dosya: kaydeder ve açar. */
async function dosyaAc(blob, name) {
  if (mesgul) return;
  mesgul = true;
  const w = bekle("PDF açılıyor…");
  try {
    let u8 = new Uint8Array(await blob.arrayBuffer());
    if (!pdfMi(u8)) { tost(`“${adi(name).slice(0, 40)}” bir PDF değil.`, { kotu: true }); return; }
    let gelen = null, id = null;
    if (bizden(u8)) {
      try { gelen = await ayikla(u8); } catch (e) { console.warn("işaretler ayrılamadı", e); }
      if (gelen && gelen.id && (await store.doc(gelen.id)) && (await store.blob(gelen.id))) id = gelen.id;
      else if (gelen) { u8 = gelen.bytes; blob = new Blob([u8], { type: "application/pdf" }); }
    }
    id ||= await sha256(u8);
    let d = await store.doc(id);
    const vardi = !!d;
    if (!d) {
      d = { id, ad: adi(gelen?.ad || name), boy: blob.size, sayfa: 0, eklendi: Date.now(), acildi: Date.now(), say: 0, notlar: 0 };
      await store.putBlob(id, blob.type === "application/pdf" ? blob : new Blob([u8], { type: "application/pdf" }));
      await store.putDoc(d);
      navigator.storage?.persist?.().catch(() => {});
    }
    if (gelen) {
      const eski = (await store.anns(id))?.marks || [], by = new Map(eski.map((m) => [m.id, m]));
      for (const m of gelen.marks) { const k = by.get(m.id); if (!k || (m.zz || m.z) > (k.zz || k.z)) by.set(m.id, m); }
      await store.putAnns(id, { marks: [...by.values()], z: Date.now() });
      ayarla({ etiket: { ...gelen.etiket, ...ayar.etiket } });
    }
    mesgul = false;
    await belge(id, { w });
    if (S.doc?.id !== id) { // açılmayan dosya listede kalmasın
      if (!vardi) { await store.remove(id); if (!S.pdf) await evCiz(); }
    }
    else {
      if (gelen) tost("Dosyadaki işaretler geldi, kaldığın yerden düzenleyebilirsin.");
      else if (vardi && S.doc.say) tost(`Bu PDF'i daha önce işaretlemiştin: ${S.doc.say} işaretin yerinde.`);
    }
  } catch (e) {
    console.error(e);
    tost(e?.name === "QuotaExceededError" ? "Cihazda yer kalmamış; ana sayfadan eski bir belgeyi kaldır." : "PDF açılamadı; dosya bozuk olabilir.", { kotu: true, sure: 5000 });
  } finally {
    mesgul = false;
    w.bitir();
  }
}

/** Kayıtlı belgeyi açar. */
async function belge(id, { w, gecmis = true } = {}) {
  if (mesgul) return;
  mesgul = true;
  const kendi = !w;
  w ||= bekle("PDF açılıyor…");
  try {
    await hemenKaydet();
    const [d, blob, anns] = await Promise.all([store.doc(id), store.blob(id), store.anns(id)]);
    if (!d || !blob) { tost("Bu belge bu cihazda yok; PDF'i yeniden seç.", { kotu: true }); return eve(false); }
    const { pdf, sifre } = await belgeAc(new Uint8Array(await blob.arrayBuffer()), parolaSor, w.oran);
    const eski = S.pdf;
    kapat();
    if (S.dene) deneBitir();
    Object.assign(S, { doc: d, pdf, sifre, undo: [], redo: [], arac: "sec" });
    yukle(anns?.marks);
    d.sayfa = pdf.numPages;
    d.acildi = Date.now();
    d.say = new Set(hepsi().map((m) => m.g || m.id)).size;
    d.notlar = hepsi().filter((m) => m.n).length;
    store.putDoc(d);
    document.body.classList.remove("ev", "cizim");
    document.title = `${adi(d.ad)} · ${BASLIK}`;
    if (gecmis && !gomulu) history.pushState({ d: id }, "", "#" + id.slice(0, 20));
    emit("belge");
    goster(pdf);
    eski?.loadingTask?.destroy?.();
    kap.focus({ preventScroll: true });
    resim(d, pdf);
    ilkIpucu(id, pdf);
  } catch (e) {
    if (e?.name !== "PasswordException" && !/destroyed|aborted/i.test(e?.message || "")) { // parola sorusundan vazgeçmek hata değil
      console.error(e);
      tost("PDF açılamadı; dosya bozuk olabilir.", { kotu: true });
    }
    if (!S.pdf) eve(false);
  } finally {
    mesgul = false;
    if (kendi) w.bitir();
  }
}

/** İlk açılışta kısa tarif; yazısı seçilemeyen (taranmış) PDF'te ne yapılacağını söyler. */
async function ilkIpucu(id, pdf) {
  let yazi = false;
  try {
    for (let i = 1; i <= Math.min(3, pdf.numPages) && !yazi; i++) yazi = (await (await pdf.getPage(i)).getTextContent()).items.some((x) => x.str?.trim());
  } catch { return; }
  const ilk = yazi && !ayar.gordu;
  if (yazi && !ilk) return;
  if (ilk) ayarla({ gordu: true });
  await new Promise((r) => setTimeout(r, 900));
  if (S.doc?.id !== id) return;
  if (!yazi) tost("Bu PDF fotoğraftan yapılmış; yazısı seçilemiyor. Alan boya ya da Kalem kullan.", { simge: "alan", sure: 8000, eylem: "Alan boya", yap: () => aracSec("alan") });
  else tost(dokunmatik() ? `İşaretlemek için ${tarif()}.` : "Yazıyı fareyle seç, sağ tıkla: Vurgula ya da Altını çiz.", { simge: "fosfor", sure: 7000, eylem: dokunmatik() ? "Nasıl?" : "Kısayollar", yap: yardim });
}

/** Ana sayfadaki kapak resmi. */
async function resim(d, pdf) {
  if (d.resim) return;
  try {
    const { canvas } = await kucukResim(pdf, 1, 380);
    d.resim = await new Promise((r) => canvas.toBlob(r, "image/jpeg", 0.82));
    await store.putDoc(d);
  } catch {}
}

async function eve(gecmis = true) {
  await hemenKaydet();
  kapat();
  bulKapat();
  if (S.dene) deneBitir();
  const eski = S.pdf;
  if (S.doc) await store.putDoc(S.doc).catch(() => {});
  Object.assign(S, { doc: null, pdf: null, marks: new Map(), undo: [], redo: [] });
  bosalt();
  eski?.loadingTask?.destroy?.();
  document.body.className = "ev";
  document.title = BASLIK;
  if (gecmis && location.hash) history.pushState({}, "", location.pathname);
  await evCiz();
}
addEventListener("popstate", (e) => { if (e.state?.d) belge(e.state.d, { gecmis: false }); else eve(false); });

const yerYaz = debounce(() => { if (S.doc) store.putDoc(S.doc).catch(() => {}); }, 900);
on("yer", yerYaz);
for (const ev of ["pagehide", "blur"]) addEventListener(ev, () => { hemenKaydet(); yerYaz.flush(); });
document.addEventListener("visibilitychange", () => { if (document.hidden) { hemenKaydet(); yerYaz.flush(); } });

on("ac", (id) => belge(id));
on("eve", () => eve());
on("sec", () => $("sec").click());
on("dondur", dondur);
on("adlandir", (d) => adlandir(d, evCiz));
on("alistirma", async () => {
  try { const r = await fetch("alistirma.pdf"); if (!r.ok) throw 0; dosyaAc(await r.blob(), "Alıştırma sayfası"); } catch { tost("Alıştırma sayfası yüklenemedi; internetini kontrol et.", { kotu: true }); }
});

$("sec").addEventListener("change", async (e) => {
  const f = [...e.target.files];
  e.target.value = "";
  if (f[0]) await dosyaAc(f[0], f[0].name);
});

// ---------------------------------------------------------------- ÇAKIR'dan gelen dosya

/** Denemeye eklenmiş dosya. key: "cakir-files" anahtarı. */
async function cakirdan(key) {
  const f = await cakir.file(key).catch(() => null);
  if (!f?.blob) {
    tost("Dosya bu cihazda yok. PDF'i buradan seçebilirsin.", { kotu: true, sure: 5000 });
    if (!S.pdf) await eve(false);
    return;
  }
  await dosyaAc(f.blob, f.name || "ÇAKIR belgesi");
}
on("cakirdan", (key) => cakirdan(key));

// ÇAKIR'ın içindeyken: belge oradan açıldıysa "geri" doğrudan ÇAKIR'a döner, listeden açıldıysa listeye.
let dogrudan = false;
const kapan = async () => { await hemenKaydet(); if (S.doc) await store.putDoc(S.doc).catch(() => {}); };
on("geriDon", () => { if (S.pdf && !dogrudan) eve(); else cakiraDon(); });
on("cakira", async () => { await kapan(); cakiraDon(); });
on("ayri", async () => { await kapan(); if (open(location.pathname + "#" + S.doc.id.slice(0, 20), "_blank")) cakiraDon(); });
if (gomulu) {
  window.cakirPdfKapan = kapan;
  /** Tarayıcının geri tuşu: pencere ya da liste kapanacaksa true, bölüm kapanabilir ise false. */
  window.cakirPdfGeri = () => {
    if (pencereKapat()) return true;
    if (S.pdf && !dogrudan) { eve(); return true; }
    return false;
  };
}

// ---------------------------------------------------------------- sürükle bırak, yapıştır, birlikte aç

let derin = 0;
const dosyaVar = (e) => [...(e.dataTransfer?.types || [])].includes("Files");
addEventListener("dragenter", (e) => { if (dosyaVar(e)) { derin++; $("birak").classList.add("acik"); e.preventDefault(); } });
addEventListener("dragover", (e) => { if (dosyaVar(e)) e.preventDefault(); });
addEventListener("dragleave", (e) => { if (dosyaVar(e) && --derin <= 0) { derin = 0; $("birak").classList.remove("acik"); } });
addEventListener("drop", (e) => {
  if (!dosyaVar(e)) return;
  e.preventDefault();
  derin = 0;
  $("birak").classList.remove("acik");
  const f = [...e.dataTransfer.files].find((x) => /pdf$/i.test(x.type) || /\.pdf$/i.test(x.name)) || e.dataTransfer.files[0];
  if (f) dosyaAc(f, f.name);
});
addEventListener("paste", (e) => {
  const f = [...(e.clipboardData?.files || [])].find((x) => /pdf$/i.test(x.type) || /\.pdf$/i.test(x.name));
  if (f) { e.preventDefault(); dosyaAc(f, f.name); }
});
addEventListener("keydown", (e) => { if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "o") { e.preventDefault(); $("sec").click(); } });

// ---------------------------------------------------------------- başlat

async function basla() {
  $("birak").querySelector("span").innerHTML = icon("yukle", 54, 1.8);
  kagitUygula();
  panelKur();
  const hash = location.hash.slice(1), kur = new URLSearchParams(location.search).has("kur"), gelen = cakirdanAl();
  if (kur) history.replaceState({}, "", location.pathname);
  // Windows'ta "Birlikte aç → ÇAKIR PDF"
  let acildi = false;
  if (!gomulu) window.launchQueue?.setConsumer(async (p) => {
    const h = p?.files?.[0];
    if (!h) return;
    acildi = true;
    const f = await h.getFile();
    await hazir;
    dosyaAc(f, f.name);
  });
  const hazir = (async () => {
    if (gelen) {
      await (gelen.key ? cakirdan(gelen.key) : dosyaAc(gelen.blob, gelen.name));
      dogrudan = !!S.pdf;
      if (!S.pdf) await evCiz();
      return;
    }
    const d = hash && (await store.docs().catch(() => [])).find((x) => x.id.startsWith(hash));
    if (d) { history.replaceState({ d: d.id }, "", "#" + hash); await belge(d.id, { gecmis: false }); return; }
    if (hash) history.replaceState({}, "", location.pathname);
    if (!acildi) await evCiz();
  })();
  try { await hazir; } finally {
    const s = $("splash"), en = matchMedia("(prefers-reduced-motion: reduce)").matches || S.pdf ? 250 : gomulu ? 500 : 1250;
    setTimeout(() => { s.classList.add("git"); setTimeout(() => s.remove(), 340); }, Math.max(0, en - performance.now()));
  }
  motor().catch(() => {}); // PDF motoru hazır beklesin
  if (kur) setTimeout(() => kurPenceresi(false), 1600); // ÇAKIR'ın içindeki "Bilgisayara kur"dan gelindi
  if ("serviceWorker" in navigator && location.protocol === "https:") navigator.serviceWorker.register("sw.js").catch(() => {});
}
basla();
