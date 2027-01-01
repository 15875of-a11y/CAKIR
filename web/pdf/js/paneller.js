// Üst çubuk, araçlar, sayfa hapı, sayfalar paneli, "İşaretlerim" paneli, belgede ara.
import { S, on, emit, hepsi, geri, ileri, sil } from "./durum.js";
import { RENK, FOSFOR, CIZGI, TUR, renkOf, bounds } from "./draw.js";
import { fill } from "./katman.js";
import { ayar, ayarla } from "./store.js";
import { viewer, katman, kap, git, yakin, yakinlikDegeri, isareteGit, ara, aramayiKapat, basliklar, basligaGit, kucukResim, motor } from "./gorunum.js";
import { aracSec, renkSec, renkKumesi, etiketOf, isaretCubugu, notKarti, silSor, dene, deneBitir, deneHepsi, deneSayi } from "./araclar.js";
import { menu, renkler, tost } from "./arayuz.js";
import { el, add, tus, adi, debounce, kopyala, sakin, dokunmatik, tarif } from "./util.js";
import { icon } from "./icons.js";
import { ozetMetni } from "./kaydet.js";
import { gomulu } from "./gomulu.js";

const $ = (id) => document.getElementById(id);
const ik = (simge, ad, yap, k, cls = "") => el("button.ik" + cls, { title: k ? `${ad} (${tus(k)})` : ad, "aria-label": ad, html: icon(simge, 20), onclick: yap });
/** ÇAKIR gözü ve fosforlu izi. k: kimlik eki (aynı sayfada iki logo olabilir). */
export const logo = (k, n = 36) => `<svg viewBox="0 0 120 120" width="${n}" height="${n}" aria-hidden="true"><defs><linearGradient id="lb${k}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#172650"/><stop offset="1" stop-color="#0A1022"/></linearGradient><linearGradient id="le${k}" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8FB3FF"/><stop offset="1" stop-color="#5EEAD4"/></linearGradient><radialGradient id="li${k}"><stop offset="0" stop-color="#67E8F9"/><stop offset="1" stop-color="#3B6BFF"/></radialGradient></defs><rect x="4" y="4" width="112" height="112" rx="32" fill="url(#lb${k})" stroke="#30447A" stroke-width="1.5"/><path d="M22 91 Q60 85 98 89" fill="none" stroke="#FFEE43" stroke-width="13" stroke-linecap="round"/><path d="M20 53 Q60 15 100 53 Q60 91 20 53 Z" fill="none" stroke="url(#le${k})" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/><circle cx="60" cy="53" r="17" fill="url(#li${k})"/><circle cx="60" cy="53" r="7" fill="#050A16"/><circle cx="65" cy="47" r="3" fill="#fff" fill-opacity=".95"/></svg>`;

// ---------------------------------------------------------------- üst çubuk

const ust = {};
function ustKur() {
  ust.sol = ik("sol", "Sayfalar", () => panel("sol"), "");
  ust.ad = el("b");
  ust.alt = el("span.ok");
  ust.say = el("span.say.gizli");
  ust.sag = ik("liste", "İşaretlerim", () => panel("sag"), "I");
  ust.sag.append(ust.say);
  add($("ust"), [
    gomulu && ik("okgeri", "Geri", () => emit("geriDon"), ""),
    el("button.logo", { title: "Ana sayfa", "aria-label": "Ana sayfa", html: logo("u"), onclick: () => emit("eve") }),
    ust.sol, el("div.ad", {}, ust.ad, ust.alt),
    ik("ara", "Belgede ara", () => bulAc(), "Ctrl+F"), ust.sag,
    el("button.dg.ana", { title: `İşaretli PDF'i kaydet (${tus("Ctrl+S")})`, html: icon("indir", 18, 2.3), onclick: () => emit("kaydetPenceresi") }, el("span", {}, "Kaydet")),
    ik("nokta3", "Diğer", (e) => { const b = e.currentTarget.getBoundingClientRect(); dahaMenusu(b.right, b.bottom + 6); }),
  ]);
}
function dahaMenusu(x, y) {
  const k = (v, ad, simge) => ({ simge, ad, sec: ayar.kagit === v, yap: () => { ayarla({ kagit: v }); document.body.dataset.kagit = v; } });
  menu(x, y, [
    k("beyaz", "Beyaz sayfa", "gunes"), k("krem", "Krem sayfa (göz yormaz)", "kahve"), k("gece", "Gece sayfası", "ay"), "cizgi",
    { simge: "goz", ad: "Kendini dene", tus: "G", yap: dene },
    { simge: "palet", ad: "Renklerin anlamı", yap: () => emit("etiketler") },
    { simge: "isilti", ad: "Seçince çubuk çıksın", sec: ayar.mini, yap: () => ayarla({ mini: !ayar.mini }) }, "cizgi",
    { simge: "dondur", ad: "Sayfaları döndür", yap: () => emit("dondur") },
    { simge: "yazdir", ad: "Yazdır", tus: tus("Ctrl+P"), yap: () => emit("yazdir") },
    { simge: "ac", ad: "Başka PDF aç", tus: tus("Ctrl+O"), yap: () => emit("sec") }, "cizgi",
    gomulu && !dokunmatik() ? { simge: "ayri", ad: "Ayrı pencerede aç", yap: () => emit("ayri") } : null,
    gomulu && dokunmatik() ? null : { simge: "kur", ad: dokunmatik() ? "Ana ekrana ekle" : "Bilgisayara kur", yap: () => emit("kur") },
    { simge: "klavye", ad: "Nasıl kullanılır", tus: "?", yap: () => emit("yardim") },
  ]);
}

export function panel(ad, acik) {
  const c = ad + "-acik", b = document.body;
  acik ??= !b.classList.contains(c);
  b.classList.toggle(c, acik);
  if (innerWidth <= 1060 && acik) b.classList.remove((ad === "sol" ? "sag" : "sol") + "-acik");
  ayarla({ [ad]: acik && innerWidth > 1060 });
  ust[ad].classList.toggle("acik", acik);
  ust[ad === "sol" ? "sag" : "sol"].classList.toggle("acik", b.classList.contains((ad === "sol" ? "sag" : "sol") + "-acik"));
  if (acik) ad === "sol" ? solCiz() : sagCiz();
}

function durumYaz(hata) {
  if (!S.doc) return;
  const n = S.doc.say || 0;
  ust.ad.textContent = adi(S.doc.ad);
  ust.ad.parentNode.title = adi(S.doc.ad);
  ust.alt.className = hata ? "" : "ok";
  ust.alt.textContent = hata ? "Kaydedilemedi: cihazda yer kalmamış olabilir" : n ? `${n} işaret · kendiliğinden kaydediliyor` : dokunmatik() ? "Yazıya basılı tut, seç" : "Yazıyı seç, sağ tıkla";
  ust.say.textContent = n > 99 ? "99+" : n;
  ust.say.classList.toggle("gizli", !n);
}

// ---------------------------------------------------------------- araç çubuğu

const ARACLAR = [["sec", "Seç", "sec", "V"], ["fosfor", "Fosforlu kalem: seçtiğin yazı hemen boyanır", "fosfor", "H"], ["alt", "Altını çiz: seçtiğin yazının altı hemen çizilir", "alt", "U"], ["kalem", "Kalem", "kalem", "K"], ["alan", "Alan boya", "alan", "A"], ["not", "Not", "not", "N"], ["silgi", "Silgi", "silgi", "E"]];
const IPUCU = {
  fosfor: "Fosforlu kalem elinde: yazıyı seç, boyansın", alt: "Seçtiğin yazının altı çizilir", alan: "Sürükle, seçtiğin alan boyansın",
  not: "Notu koymak istediğin yere tıkla", silgi: "Silmek istediğin işaretin üstünden geç",
};
function aracCiz() {
  const [key, list, kind, label] = renkKumesi();
  $("arac").replaceChildren(
    ...ARACLAR.map(([a, ad, s, k]) => { const b = ik(s, ad, () => aracSec(S.arac === a && a !== "sec" ? "sec" : a), k, S.arac === a ? ".acik" : ""); b.setAttribute("aria-pressed", S.arac === a); return b; }),
    el("span.ayrac"), el("div.renkler", {}, renkler(list, RENK, kind, ayar[key], renkSec, label)), el("span.ayrac"),
    Object.assign(ik("geri", "Geri al", geri, "Ctrl+Z"), { disabled: !S.undo.length }), Object.assign(ik("ileri", "Yinele", ileri, "Ctrl+Y"), { disabled: !S.redo.length }),
  );
  const b = $("bant");
  if (S.dene) return deneBandi();
  if (S.arac === "sec") { b.replaceChildren(); return; }
  const kapa = el("button.ik", { title: "Bitir (Esc)", "aria-label": "Bitir", html: icon("kapat", 17), style: "width:30px;height:30px", onclick: () => aracSec("sec") });
  if (S.arac === "kalem") {
    const w = (v, h, ad) => el("button" + (!ayar.kalemHi && ayar.kalemW === v ? ".acik" : ""), { title: ad, "aria-label": ad, onclick: () => { ayarla({ kalemW: v, kalemHi: false }); aracCiz(); } }, el("i", { style: `height:${h}px` }));
    const hi = el("button" + (ayar.kalemHi ? ".acik" : ""), { title: "Serbest fosforlu", "aria-label": "Serbest fosforlu", html: icon("fosfor", 18), onclick: () => { ayarla({ kalemHi: !ayar.kalemHi, kalemW: 2 }); aracCiz(); } });
    b.replaceChildren(el("div", {}, "Kalem", el("div.kal", {}, w(1.2, 2, "İnce"), w(2, 3.5, "Orta"), w(3.6, 6, "Kalın"), hi), dokunmatik() ? null : el("span", { style: "color:var(--muted);font-size:12px" }, tus("Shift") + ": düz çizgi"), kapa));
  } else b.replaceChildren(el("div", {}, IPUCU[S.arac], kapa));
}
function deneBandi() {
  const [a, n] = deneSayi();
  $("bant").replaceChildren(el("div", {}, el("span", {}, `Üstü kapalı yeri aklından söyle, sonra tıkla · ${a} / ${n} açık`),
    el("button.dg.yazi", { style: "height:30px", onclick: () => deneHepsi(a < n) }, a < n ? "Hepsini aç" : "Hepsini kapat"),
    el("button.ik", { title: "Bitir (Esc)", "aria-label": "Bitir", html: icon("kapat", 17), style: "width:30px;height:30px", onclick: deneBitir })));
}

// ---------------------------------------------------------------- sayfa hapı

const hap = {};
function hapKur() {
  hap.no = el("input", { inputmode: "numeric", "aria-label": "Sayfa", onfocus: () => hap.no.select(), onkeydown: (e) => { e.stopPropagation(); if (e.key === "Enter") { git(+hap.no.value); hap.no.blur(); } if (e.key === "Escape") hap.no.blur(); }, onblur: () => { hap.no.value = viewer?.currentPageNumber || 1; } });
  hap.top = el("span.top");
  hap.oran = el("button.oran", { title: "Yakınlık", onclick: (e) => {
    const b = e.currentTarget.getBoundingClientRect();
    menu(b.left, b.top - 8, [
      { simge: "genislik", ad: "Genişliğe sığdır", yap: () => yakinlikDegeri("page-width") }, { simge: "sigdir", ad: "Sayfayı sığdır", yap: () => yakinlikDegeri("page-fit") },
      ...[75, 100, 125, 150, 200].map((v) => ({ simge: "ara", ad: "%" + v, yap: () => yakinlikDegeri(String(v / 100)) })),
    ], { yukari: true });
  } });
  $("sayfa").append(ik("solok", "Önceki sayfa", () => git(viewer.currentPageNumber - 1)), hap.no, hap.top, ik("sagok", "Sonraki sayfa", () => git(viewer.currentPageNumber + 1)),
    el("span.ayrac"), ik("eksi", "Uzaklaştır", () => yakin(-1), "Ctrl+-"), hap.oran, ik("arti", "Yakınlaştır", () => yakin(1), "Ctrl++"));
}

// ---------------------------------------------------------------- sayfalar

let solSekme = "sayfa", gozcu = null, sira = Promise.resolve(), nesil = 0;
function solCiz() {
  if (!S.pdf || !document.body.classList.contains("sol-acik")) return;
  const n = ++nesil, kay = el("div.kay"), box = el("div", {}, el("div.bas", {}, el("span", {}, "Sayfalar"), ik("kapat", "Kapat", () => panel("sol", false))));
  const sek = el("div.sekme.gizli", {}, ["sayfa", "baslik"].map((s) => el("button" + (s === solSekme ? ".acik" : ""), { onclick: () => { solSekme = s; solCiz(); } }, s === "sayfa" ? "Sayfalar" : "Başlıklar")));
  box.append(sek, kay);
  $("sol").replaceChildren(box);
  basliklar().then((o) => {
    if (n !== nesil) return;
    sek.classList.toggle("gizli", !o?.length);
    if (solSekme === "baslik" && o?.length) {
      const ekle = (list, d) => list.forEach((x) => { kay.append(el("button.icerik", { style: `padding-left:${10 + d * 14}px`, onclick: () => x.dest && basligaGit(x.dest) }, x.title)); if (x.items?.length) ekle(x.items, d + 1); });
      kay.replaceChildren();
      ekle(o, 0);
    }
  });
  if (solSekme === "baslik") return;
  gozcu?.disconnect();
  gozcu = new IntersectionObserver((es) => es.forEach((e) => {
    if (!e.isIntersecting || e.target.hazir) return;
    e.target.hazir = true;
    const p = +e.target.dataset.p;
    sira = sira.then(async () => {
      if (n !== nesil || !S.pdf) return;
      const { canvas, vp } = await kucukResim(S.pdf, p + 1, 132 * Math.min(2, devicePixelRatio || 1));
      if (n !== nesil) return;
      const k = e.target.querySelector(".k");
      k.style.aspectRatio = `${vp.width} / ${vp.height}`;
      k.prepend(canvas);
      kucukIsaret(p);
    }).catch(() => {});
  }), { root: kay, rootMargin: "300px" });
  const v0 = viewer.getPageView(0)?.viewport;
  for (let p = 0; p < S.pdf.numPages; p++) {
    const hl = document.createElementNS("http://www.w3.org/2000/svg", "svg"), ln = hl.cloneNode();
    hl.setAttribute("class", "mk mk-hl");
    ln.setAttribute("class", "mk mk-ln");
    const b = el("button.kucuk" + (p + 1 === viewer.currentPageNumber ? ".acik" : ""), { data: { p }, "aria-label": `Sayfa ${p + 1}`, onclick: () => { git(p + 1); if (innerWidth <= 1060) panel("sol", false); } },
      el("div.k", { style: { width: "132px", "aspect-ratio": v0 ? `${v0.width} / ${v0.height}` : "0.707" } }, hl, ln), String(p + 1));
    kay.append(b);
    gozcu.observe(b);
  }
  solSecili(false);
}
function kucukIsaret(p) {
  const b = $("sol").querySelector(`.kucuk[data-p="${p}"]`);
  if (!b || !b.hazir) return;
  const view = viewer.getPageView(p);
  if (!view?.pdfPage) return;
  const [hl, ln] = b.querySelectorAll("svg.mk");
  const vp = view.pdfPage.getViewport({ scale: 1 });
  fill(hl, ln, hepsi().filter((m) => m.p === p), vp);
  for (const s of [hl, ln]) s.setAttribute("preserveAspectRatio", "none");
}
function solSecili(kaydir = true) {
  const s = $("sol");
  s.querySelector(".kucuk.acik")?.classList.remove("acik");
  const b = s.querySelector(`.kucuk[data-p="${viewer.currentPageNumber - 1}"]`);
  b?.classList.add("acik");
  if (b && kaydir) b.scrollIntoView({ block: "nearest", behavior: sakin() ? "auto" : "smooth" });
  else if (b) { const k = b.parentNode; k.scrollTop = b.offsetTop - k.clientHeight / 2 + b.offsetHeight / 2; }
}

// ---------------------------------------------------------------- İşaretlerim

const suz = { renk: null, notlu: false, yazi: "" };
const top = (m) => bounds(m)[3];
/** Panelde bir satır = bir seçim (iki sayfaya taşsa da) ya da bir sayfanın kalem çizimleri. */
function satirlar() {
  const out = [], seen = new Set(), kalem = new Map();
  for (const m of hepsi().sort((a, b) => a.p - b.p || top(b) - top(a))) {
    if (m.g) { if (seen.has(m.g)) continue; seen.add(m.g); }
    if (m.t === "ink" && !m.n) {
      const k = `${m.p}|${m.c}|${!!m.hi}`;
      if (kalem.has(k)) { kalem.get(k).tum.push(m); continue; }
      const r = { m, tum: [m], s: "" };
      kalem.set(k, r);
      out.push(r);
      continue;
    }
    const tum = m.g ? hepsi().filter((x) => x.g === m.g).sort((a, b) => a.p - b.p) : [m];
    out.push({ m, tum, s: tum.map((x) => x.s || "").join(" ").trim(), n: tum.map((x) => x.n).find(Boolean) });
  }
  return out;
}
let sagListe = null, sagSuz = null;
function sagCiz() {
  if (!S.pdf || !document.body.classList.contains("sag-acik")) return;
  if (!sagListe) {
    sagSuz = el("div.suz");
    sagListe = el("div.kay");
    const q = el("input", { placeholder: "İşaretlerde ara", "aria-label": "İşaretlerde ara", oninput: () => { suz.yazi = q.value; listele(); }, onkeydown: (e) => { e.stopPropagation(); if (e.key === "Escape") { q.value = suz.yazi = ""; listele(); q.blur(); } } });
    $("sag").replaceChildren(el("div", {},
      el("div.bas", {}, el("span", {}, "İşaretlerim"), ik("palet", "Renklerin anlamı", () => emit("etiketler")), ik("kapat", "Kapat", () => panel("sag", false))),
      el("div.arama", { html: icon("ara", 16) }, q), sagSuz, sagListe,
      el("div.alt", {}, el("button.dg", { title: "Bütün işaretli yerleri düz yazı olarak kopyala", html: icon("kopya", 17), onclick: metinKopya }, "Metni kopyala"), el("button.dg", { title: "Üstleri kapat, aklından söyle, aç", html: icon("goz", 17), onclick: dene }, "Kendini dene"))));
  }
  listele();
}
async function metinKopya() {
  if (!hepsi().some((m) => m.s || m.n)) return tost("Henüz işaretli yazı yok.");
  tost((await kopyala(ozetMetni(hepsi(), adi(S.doc.ad), ayar.etiket))) ? "İşaretlerin kopyalandı; istediğin yere yapıştır" : "Kopyalanamadı", { simge: "kopya" });
}
function listele() {
  const all = satirlar(), say = {};
  for (const r of all) say[r.m.c] = (say[r.m.c] || 0) + 1;
  const notlu = all.filter((r) => r.n).length;
  if (suz.renk && !say[suz.renk]) suz.renk = null;
  if (suz.notlu && !notlu) suz.notlu = false;
  const renkAdi = (c) => (FOSFOR.includes(c) ? etiketOf(c) : RENK[c].ad);
  sagSuz.replaceChildren(...[...FOSFOR, ...CIZGI.filter((c) => !FOSFOR.includes(c))].filter((c) => say[c]).map((c) => el("button" + (suz.renk === c ? ".acik" : ""), { style: { "--r": RENK[c].hl }, title: RENK[c].ad, onclick: () => { suz.renk = suz.renk === c ? null : c; listele(); } }, el("i"), `${renkAdi(c)} ${say[c]}`)),
    ...(notlu ? [el("button" + (suz.notlu ? ".acik" : ""), { html: icon("yorum", 13), onclick: () => { suz.notlu = !suz.notlu; listele(); } }, `Notlu ${notlu}`)] : []));
  sagSuz.classList.toggle("gizli", !all.length);
  const kucukHarf = (s) => s.toLocaleLowerCase("tr"), q = kucukHarf(suz.yazi.trim());
  const list = all.filter((r) => (!suz.renk || r.m.c === suz.renk) && (!suz.notlu || r.n) && (!q || kucukHarf(r.s + " " + (r.n || "")).includes(q)));
  const yer = sagListe.scrollTop;
  if (!list.length) {
    sagListe.replaceChildren(el("div.bos", { html: icon(all.length ? "ara" : "fosfor", 34, 1.6) }, el("b", {}, all.length ? "Eşleşen yok" : "Henüz işaret yok"), all.length ? "Başka bir kelime ya da renk dene." : `İlk işaretin için ${tarif()}. Burada sayfa sayfa birikir.`));
    return;
  }
  const out = [];
  let last = -1;
  for (const r of list) {
    const { m } = r;
    if (m.p !== last) { out.push(el("div.grup", {}, `Sayfa ${m.p + 1}`)); last = m.p; }
    const cizgi = r.tum.reduce((a, x) => a + (x.pts?.length || 0), 0);
    const ac = () => { isareteGit(m); if (innerWidth <= 1060) panel("sag", false); };
    out.push(el("div.isaret", { role: "button", tabindex: "0", style: { "--r": renkOf(m) }, data: { id: m.id }, onclick: ac, onkeydown: (e) => { if (e.key === "Enter" && e.target === e.currentTarget) { e.stopPropagation(); ac(); } } },
      el("div.ne", { html: icon(TUR[m.t].simge, 13, 2.3) }, el("span", {}, m.t === "ink" && cizgi > 1 ? `Kalem · ${cizgi} çizgi` : TUR[m.t].ad + (TUR[m.t].boya ? ` · ${renkAdi(m.c)}` : "")),
        ik("duzenle", r.n ? "Notu düzenle" : "Not ekle", (e) => { e.stopPropagation(); isareteGit(m); setTimeout(() => notKarti(S.marks.get(m.id)), 420); }, "", ""),
        ik("cop", "Sil", (e) => { e.stopPropagation(); if (r.tum.length > 1 && !m.g) { sil(r.tum); tost("Silindi", { simge: "cop", eylem: "Geri al", yap: geri }); } else silSor(m); })),
      r.s ? el("p", {}, r.s) : null,
      r.n ? el("div.nt", { html: icon("yorum", 14) }, el("span", {}, r.n)) : null));
  }
  sagListe.replaceChildren(...out);
  sagListe.scrollTop = yer;
}

// ---------------------------------------------------------------- belgede ara

let bul = null;
export function bulAc(q = "") {
  if (!S.pdf) return;
  if (!bul) {
    const say = el("span.kac"), inp = el("input", { placeholder: "Belgede ara", "aria-label": "Belgede ara", oninput: debounce(() => ara(inp.value), 160),
      onkeydown: (e) => { e.stopPropagation(); if (e.key === "Enter") { e.preventDefault(); ara(inp.value, { again: true, back: e.shiftKey }); } if (e.key === "Escape") bulKapat(); } });
    const box = el("div", { id: "bul", role: "search", html: icon("ara", 17) }, inp, say, ik("yukari", "Önceki", () => ara(inp.value, { again: true, back: true })), ik("asagi", "Sonraki", () => ara(inp.value, { again: true })), ik("kapat", "Kapat", bulKapat));
    bul = { box, inp, say };
  }
  $("sahne").append(bul.box);
  document.body.classList.add("ariyor");
  if (q) bul.inp.value = q;
  bul.inp.focus();
  bul.inp.select();
  bul.say.textContent = "";
  if (bul.inp.value) ara(bul.inp.value);
}
export function bulKapat() {
  if (!bul?.box.isConnected) return;
  bul.box.remove();
  document.body.classList.remove("ariyor");
  aramayiKapat();
}

// ---------------------------------------------------------------- bağlantılar

export function kur() {
  ustKur();
  hapKur();
  on("arac", aracCiz);
  on("dene", aracCiz);
  const gec = debounce(() => { if (S.pdf) for (const b of $("sol").querySelectorAll(".kucuk")) if (b.hazir) kucukIsaret(+b.dataset.p); }, 250);
  on("isaret", () => { if (!S.doc) return; S.doc.say = new Set(hepsi().map((m) => m.g || m.id)).size; durumYaz(); aracCiz(); sagCiz(); gec(); });
  on("kayit", (ok) => { if (!ok) { durumYaz(true); tost("İşaretler kaydedilemedi: cihazda yer açman gerekebilir.", { kotu: true }); } });
  on("sayfa", (n) => { hap.no.value = n; solSecili(); });
  on("olcek", (v) => { hap.oran.textContent = "%" + Math.round(v * 100); });
  on("panel", (ad) => panel(ad));
  on("ara", (q) => bulAc(q));
  on("esc", bulKapat);
  on("bul", (c, durum) => {
    if (!bul?.box.isConnected) return;
    const t = c?.total || 0;
    bul.say.textContent = !bul.inp.value ? "" : t ? `${c.current} / ${t}` : durum === 1 ? "Bulunamadı" : "";
    bul.say.classList.toggle("yok", !!bul.inp.value && !t && durum === 1);
  });
  on("belge", () => {
    if (!S.doc) return;
    bulKapat();
    suz.renk = null; suz.notlu = false; suz.yazi = "";
    sagListe = null;
    nesil++;
    durumYaz();
    aracCiz();
    for (const ad of ["sol", "sag"]) { const a = ayar[ad] && innerWidth > 1060; document.body.classList.toggle(ad + "-acik", a); ust[ad].classList.toggle("acik", a); }
  });
  on("hazir", () => {
    hap.top.textContent = "/ " + viewer.pagesCount;
    hap.no.value = viewer.currentPageNumber;
    hap.oran.textContent = "%" + Math.round(viewer.currentScale * 100);
    solCiz();
    sagCiz();
  });
}
