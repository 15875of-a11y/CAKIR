// Asıl iş: seç → sağ tık → Vurgula / Altını çiz. Kalem, alan, not, silgi ve kısayollar da burada.
import { S, on, emit, islem, isaretle, ekle, degistir, sil, geri, ileri, grup, sayfada } from "./durum.js";
import { RENK, FOSFOR, CIZGI, TUR, hit, renkOf } from "./draw.js";
import { ayar, ayarla } from "./store.js";
import { readSelection, textAt } from "./metin.js";
import { kap, yuzey, viewer, katman, gorunenler, notAcan, yakin, yakinlikDegeri, git, baglanti } from "./gorunum.js";
import { menu, mini, kutu, kapat, acikMi, menuTusu, renkler, ipucu, tost, pencereVar } from "./arayuz.js";
import { el, tus, mac, dokunmatik, kopyala } from "./util.js";
import { icon } from "./icons.js";
import { anlatVar, anlat } from "./anlat.js";

const CIZIM = new Set(["kalem", "alan", "silgi", "not"]);
export const etiketOf = (c) => ayar.etiket[c] || RENK[c].etiket;
const fosforAd = (c) => `${RENK[c].ad} · ${etiketOf(c)}`;
const cizgiAd = (c) => RENK[c].ad;
const ekKisayol = { hl: "H", ul: "U", sq: "D", st: "S" };

/** Aracın renk kümesi: [anahtar, renkler, biçim, etiket]. */
export function renkKumesi(a = S.arac) {
  if (a === "alt") return ["cizgi", CIZGI, "ln", cizgiAd];
  if (a === "kalem") return ayar.kalemHi ? ["renk", FOSFOR, "hl", fosforAd] : ["kalem", CIZGI, "ln", cizgiAd];
  return ["renk", FOSFOR, "hl", fosforAd];
}

// ---------------------------------------------------------------- araç seçimi

function imlec(path, color, x, y) {
  const s = `<svg xmlns='http://www.w3.org/2000/svg' width='28' height='28' viewBox='0 0 24 24' fill='none' stroke-linecap='round' stroke-linejoin='round'><g stroke='white' stroke-width='5'>${path}</g><g stroke='#141a2b' stroke-width='2' fill='${color}'>${path}</g></svg>`;
  return `url("data:image/svg+xml,${encodeURIComponent(s)}") ${x} ${y}`;
}
function imlecler() {
  const st = document.body.style;
  const kalem = "<path d='m9 11-6 6v3h9l3-3'/><path d='m22 12-4.6 4.6a2 2 0 0 1-2.8 0l-5.2-5.2a2 2 0 0 1 0-2.8L14 4'/>";
  st.setProperty("--im-fosfor", imlec(kalem, RENK[ayar.renk].hl, 4, 24));
  st.setProperty("--im-alt", imlec(kalem, RENK[ayar.cizgi].ln, 4, 24));
  st.setProperty("--im-silgi", imlec("<path d='M21 21H8a2 2 0 0 1-1.42-.587l-3.994-3.999a2 2 0 0 1 0-2.828l10-10a2 2 0 0 1 2.829 0l5.999 6a2 2 0 0 1 0 2.828L12.834 21'/>", "#ffb3c7", 8, 22));
}

export function aracSec(a) {
  if (!S.doc) return;
  if (S.dene) deneBitir();
  S.arac = a;
  document.body.dataset.arac = a;
  document.body.classList.toggle("cizim", CIZIM.has(a));
  kapat();
  secimIptal();
  katman?.select(null);
  imlecler();
  emit("arac");
}
export function renkSec(c) {
  const [key] = renkKumesi();
  ayarla({ [key]: c });
  const sel = S.secim;
  if (sel && !CIZIM.has(S.arac)) uygula(S.arac === "alt" ? "ul" : "hl", c, sel);
  else if (S.arac === "sec") aracSec("fosfor");
  imlecler();
  emit("arac");
}

// ---------------------------------------------------------------- seçim

const oku = () => (S.pdf ? readSelection(gorunenler()) : null);
export function secimIptal() {
  S.secim = null;
  const sel = document.getSelection();
  if (sel && !sel.isCollapsed) sel.removeAllRanges();
}

/** Seçime işaret koyar. */
function uygula(t, c, sel = S.secim || oku()) {
  if (!sel) return null;
  ayarla(TUR[t].boya ? { renk: c } : { cizgi: c });
  const m = isaretle(sel.parts, t, c);
  kapat();
  secimIptal();
  imlecler();
  emit("arac");
  return m;
}
const boya = (t, sel) => uygula(t, TUR[t].boya ? ayar.renk : ayar.cizgi, sel);

const ilkRect = (rs) => ({ left: Math.min(...rs.map((r) => r.left)), right: Math.max(...rs.map((r) => r.right)), top: Math.min(...rs.map((r) => r.top)), bottom: Math.max(...rs.map((r) => r.bottom)) });
const dugme = (simge, ad, yap, k) => el("button.ik", { title: k ? `${ad} (${tus(k)})` : ad, "aria-label": ad, html: icon(simge, 19), onclick: yap });

/** Seçimin üstündeki küçük çubuk. */
function secimCubugu(sel) {
  S.secim = sel;
  const rs = sel.rects, r = ilkRect(rs), up = rs[0];
  const at = r.top < 70 ? rs[rs.length - 1] : up;
  mini({ left: at.left, right: at.right, top: r.top, bottom: r.bottom }, [
    ...renkler(FOSFOR, RENK, "hl", ayar.renk, (c) => uygula("hl", c, sel), (c) => "Vurgula: " + fosforAd(c)),
    el("span.ayrac"),
    dugme("alt", "Altını çiz", () => boya("ul", sel), "U"),
    dugme("ust", "Üstünü çiz", () => boya("st", sel), "S"),
    dugme("not", "Not ekle", () => notluVurgu(sel), "N"),
    dugme("kopya", "Kopyala", () => kopya(sel.text), "Ctrl+C"),
    dugme("nokta3", "Diğerleri", (e) => { const b = e.currentTarget.getBoundingClientRect(); secimMenusu(b.left, b.bottom + 6, sel); }),
  ], { below: dokunmatik(), kind: "secim" });
}

async function kopya(text) {
  kapat();
  tost((await kopyala(text)) ? "Kopyalandı" : "Kopyalanamadı", { simge: "kopya" });
}

/** Seçimi vurgulayıp not kartını açar. */
function notluVurgu(sel) {
  const m = boya("hl", sel);
  if (m) requestAnimationFrame(() => notKarti(S.marks.get(m[0].id)));
}

const satirRenk = (list, kind, active, yap, label) => el("div.rs", {}, renkler(list, RENK, kind, active, (c) => { kapat(); yap(c); }, label));

/** İmlecin altında bağlantı varsa menüye seçenek. */
function bagSecenek(x, y) {
  const a = baglanti(x, y);
  if (!a) return null;
  let yer = "";
  try { const u = new URL(a.getAttribute("href") || "", location.href); if (a.target === "_blank") yer = u.hostname.replace(/^www\./, ""); } catch {}
  return { simge: "baglanti", ad: yer ? `Bağlantıyı aç · ${kisalt(yer, 22)}` : "Bağlantıya git", yap: () => a.click() };
}

/** Sağ tık menüsü: seçili metin. */
function secimMenusu(x, y, sel) {
  S.secim = sel;
  menu(x, y, [
    { simge: "fosfor", ad: "Vurgula", tus: "H", iri: true, yap: () => boya("hl", sel) },
    satirRenk(FOSFOR, "hl", ayar.renk, (c) => uygula("hl", c, sel), (c) => "Vurgula: " + fosforAd(c)),
    { simge: "alt", ad: "Altını çiz", tus: "U", iri: true, yap: () => boya("ul", sel) },
    satirRenk(CIZGI, "ln", ayar.cizgi, (c) => uygula("ul", c, sel), (c) => "Altını çiz: " + cizgiAd(c)),
    { simge: "dalga", ad: "Dalgalı çiz", tus: "D", yap: () => boya("sq", sel) },
    { simge: "ust", ad: "Üstünü çiz", tus: "S", yap: () => boya("st", sel) },
    "cizgi",
    { simge: "not", ad: "Not ekle", tus: "N", yap: () => notluVurgu(sel) },
    { simge: "kopya", ad: "Kopyala", tus: tus("Ctrl+C"), yap: () => kopya(sel.text) },
    { simge: "ara", ad: "Belgede ara", yap: () => { secimIptal(); emit("ara", sel.text.slice(0, 80)); } },
    anlatVar() && { simge: "isilti", ad: "Sade anlat", yap: () => anlat(sel.text, { not: (t) => anlatNotu(sel, t) }) },
    bagSecenek(x, y),
  ], { alinti: sel.text });
}
function anlatNotu(sel, text) {
  const m = boya("hl", sel);
  if (m) degistir(S.marks.get(m[0].id), { n: text });
}

/** Sağ tık: seçim yok, imleç yazının üstünde. */
function yaziMenusu(x, y, t, yer) {
  const yap = (v, tur) => () => isaretle([{ p: yer.p, q: v.q, s: v.s }], tur, TUR[tur].boya ? ayar.renk : ayar.cizgi);
  const tek = t.cumle && t.satir && t.cumle.s === t.satir.s;
  menu(x, y, [
    t.cumle && !tek && { simge: "cumle", ad: "Bu cümleyi vurgula", iri: true, yap: yap(t.cumle, "hl") },
    { simge: "satir", ad: "Bu satırı vurgula", iri: !t.cumle || tek, yap: yap(t.satir, "hl") },
    t.kelime && { simge: "kelime", ad: `“${kisalt(t.kelime.s, 18)}” kelimesini vurgula`, yap: yap(t.kelime, "hl") },
    "cizgi",
    t.cumle && !tek && { simge: "alt", ad: "Bu cümlenin altını çiz", yap: yap(t.cumle, "ul") },
    { simge: "alt", ad: "Bu satırın altını çiz", yap: yap(t.satir, "ul") },
    "cizgi",
    { simge: "not", ad: "Buraya not koy", yap: () => notKoy(yer) },
    { simge: "kopya", ad: "Cümleyi kopyala", yap: () => kopya((t.cumle || t.satir).s) },
    bagSecenek(x, y),
    ...sayfaSecenekleri(yer),
  ], { alinti: (t.cumle || t.satir).s });
}
const kisalt = (s, n) => (s.length > n ? s.slice(0, n - 1) + "…" : s);

const sayfaSecenekleri = (yer) => {
  const n = sayfada(yer.p).length;
  return n ? [{ simge: "cop", ad: "Bu sayfanın işaretlerini sil", tehlike: true, yap: () => { const k = sil(sayfada(yer.p)); tost(`${k} işaret silindi`, { simge: "cop", eylem: "Geri al", yap: geri }); } }] : [];
};
function bosMenu(x, y, yer) {
  menu(x, y, [
    { simge: "not", ad: "Buraya not koy", iri: true, yap: () => notKoy(yer) },
    { simge: "alan", ad: "Alan boya", tus: "A", yap: () => aracSec("alan") },
    { simge: "kalem", ad: "Kalemle çiz", tus: "K", yap: () => aracSec("kalem") },
    "cizgi",
    { simge: "genislik", ad: "Genişliğe sığdır", yap: () => yakinlikDegeri("page-width") },
    { simge: "sigdir", ad: "Sayfayı sığdır", yap: () => yakinlikDegeri("page-fit") },
    bagSecenek(x, y),
    ...sayfaSecenekleri(yer),
  ]);
}

// ---------------------------------------------------------------- işaretin kendisi

const turler = ["hl", "ul", "sq", "st"];
const renkListesi = (m) => (TUR[m.t].boya || m.hi || m.t === "note" ? [FOSFOR, "hl", fosforAd] : [CIZGI, "ln", cizgiAd]);

/** Türü değişince rengi de o türün kümesine uysun. */
function turDegis(m, t) {
  const c = TUR[t].boya ? (FOSFOR.includes(m.c) ? m.c : ayar.renk) : CIZGI.includes(m.c) ? m.c : ayar.cizgi;
  degistir(m, { t, c });
}
export function silSor(m) {
  kapat();
  sil([m]);
  katman.select(null);
  tost(`${TUR[m.t].ad} silindi`, { simge: "cop", eylem: "Geri al", yap: geri });
}

function isaretMenusu(x, y, m) {
  katman.select(m);
  const [list, kind, label] = renkListesi(m);
  menu(x, y, [
    el("div.rs.genis", { style: "padding-top:6px" }, renkler(list, RENK, kind, m.c, (c) => { kapat(); degistir(m, { c }); }, label)),
    ...(TUR[m.t].metin ? turler.map((t) => ({ simge: TUR[t].simge, ad: TUR[t].yap, sec: m.t === t, yap: () => m.t !== t && turDegis(m, t) })) : []),
    TUR[m.t].metin && "cizgi",
    { simge: "not", ad: m.n ? "Notu düzenle" : "Not ekle", tus: "N", yap: () => notKarti(m) },
    m.s && { simge: "kopya", ad: "Metni kopyala", yap: () => kopya(grup(m).map((k) => k.s).join(" ")) },
    m.s && anlatVar() && { simge: "isilti", ad: "Sade anlat", yap: () => anlat(m.s, { not: (t) => degistir(S.marks.get(m.id), { n: t }) }) },
    bagSecenek(x, y),
    "cizgi",
    { simge: "cop", ad: "Sil", tus: "Del", tehlike: true, yap: () => silSor(m) },
  ], { alinti: m.s || undefined, onclose: () => setTimeout(() => { if (!acikMi()) katman.select(null); }) });
}

/** İşarete tıklanınca çıkan küçük çubuk. */
export function isaretCubugu(m, bag) {
  const r = katman.rect(m);
  if (!r) return;
  katman.select(m);
  const [list, kind, label] = renkListesi(m);
  mini(r, [
    ...renkler(list, RENK, kind, m.c, (c) => { degistir(m, { c }); isaretCubugu(S.marks.get(m.id), bag); }, label),
    el("span.ayrac"),
    ...(TUR[m.t].metin ? [m.t === "hl" ? "ul" : "hl"].map((t) => dugme(TUR[t].simge, TUR[t].yap, () => { turDegis(m, t); isaretCubugu(S.marks.get(m.id), bag); })) : []),
    dugme("not", m.n ? "Notu düzenle" : "Not ekle", () => notKarti(S.marks.get(m.id)), "N"),
    bag && dugme("baglanti", "Bağlantıya git", () => { kapat(); bag.click(); }),
    dugme("cop", "Sil", () => silSor(S.marks.get(m.id)), "Del"),
  ], { kind: "isaret", onclose: () => setTimeout(() => { if (!acikMi()) katman.select(null); }) });
}

// ---------------------------------------------------------------- not kartı

let kartta = null; // kartı açık olan işaret
export function notKarti(m) {
  if (!m || (kartta === m.id && acikMi("not"))) return;
  const r = katman.rect(m) || { left: innerWidth / 2, right: innerWidth / 2, top: 120, bottom: 140 };
  const once = m, yeniNot = m.t === "note" && !m.n;
  katman.select(m);
  ipucu();
  const ta = el("textarea", { placeholder: "Notunu yaz…", rows: 4, "aria-label": "Not" });
  ta.value = m.n || "";
  const boy = () => { ta.style.height = "auto"; ta.style.height = Math.min(ta.scrollHeight + 2, innerHeight * 0.4) + "px"; };
  let silindi = false, renk = m.c;
  const [list, kind, label] = renkListesi(m);
  const rs = el("div", { style: "display:flex" });
  const box = el("div.notk", { style: { "--r": RENK[m.c][kind] } },
    el("div.tepe", {}, el("b", {}, m.t === "note" ? "Not" : `${TUR[m.t].ad} notu`),
      el("button.ik", { title: "Sil", "aria-label": "Sil", html: icon("cop", 17), onclick: () => { silindi = true; kapat(); silSor(S.marks.get(once.id)); } }),
      el("button.ik", { title: "Kapat (Esc)", "aria-label": "Kapat", html: icon("kapat", 18), onclick: () => kapat() })),
    ta, el("div.dip", {}, rs, el("button.dg.ana", { onclick: () => kapat() }, "Tamam")));
  const cizRenk = () => rs.replaceChildren(...renkler(list, RENK, kind, renk, (c) => { renk = c; box.style.setProperty("--r", RENK[c][kind]); cizRenk(); }, label));
  cizRenk();
  ta.addEventListener("input", boy);
  ta.addEventListener("keydown", (e) => {
    e.stopPropagation();
    if (e.key === "Escape" || (e.key === "Enter" && (e.ctrlKey || e.metaKey))) { e.preventDefault(); kapat(); }
  });
  kutu(r, box, {
    kind: "not",
    onclose: () => {
      kartta = null;
      katman.select(null);
      if (silindi) return;
      const v = ta.value.replace(/\s+$/, ""), now = S.marks.get(once.id);
      if (!now) return;
      if (yeniNot && !v.trim()) { // boş bırakılan yeni not kalmasın
        S.undo.pop();
        S.marks.delete(now.id);
        emit("isaret", { sayfalar: new Set([now.p]) });
        return;
      }
      if (v !== (now.n || "") || renk !== now.c) degistir(now, { n: v, c: renk });
    },
  });
  kartta = m.id;
  boy();
  ta.focus({ preventScroll: true });
  ta.setSelectionRange(ta.value.length, ta.value.length);
}
notAcan((id) => notKarti(S.marks.get(id)));

const yuvar = (n) => Math.round(n * 100) / 100;
function notKoy(yer) {
  const m = ekle({ t: "note", c: ayar.renk, p: yer.p, at: [yuvar(yer.x), yuvar(yer.y)] });
  requestAnimationFrame(() => notKarti(S.marks.get(m.id)));
}

// ---------------------------------------------------------------- fare ve dokunma

const sagTus = (e) => e.button === 2 || (e.button === 0 && e.ctrlKey && mac());
let basili = null, sakla = null, klavyede = 0;

yuzey.addEventListener("mousedown", (e) => {
  if (sagTus(e)) { sakla = oku(); if (sakla) e.preventDefault(); } // sağ tık seçimi bozmasın
});
yuzey.addEventListener("pointerdown", (e) => {
  basili = { x: e.clientX, y: e.clientY, tus: e.button };
  ipucu();
});

kap.addEventListener("contextmenu", (e) => {
  if (S.pdf && Date.now() - klavyede < 700) { e.preventDefault(); return; } // menü tuşu: aşağıda açıldı
  if (!S.pdf || e.shiftKey) return; // Shift + sağ tık: tarayıcının kendi menüsü
  e.preventDefault();
  if (ciz) return;
  const x = e.clientX, y = e.clientY;
  const sel = oku() || sakla;
  sakla = null;
  const yer = katman.locate(x, y);
  const icinde = (r, t) => x >= r.left - t && x <= r.right + t && y >= r.top - t && y <= r.bottom + t;
  if (sel && sel.rects.some((r) => icinde(r, 5))) return secimMenusu(x, y, sel);
  const m = katman.at(x, y);
  if (m) { secimIptal(); return isaretMenusu(x, y, m); }
  const t = yer && textAt(yer.view, x, y);
  // Seçimin hemen yanına tıklandıysa yine seçim menüsü.
  if (sel && (!t || sel.rects.some((r) => icinde(r, 26)))) return secimMenusu(x, y, sel);
  secimIptal();
  if (!yer) return;
  if (t) yaziMenusu(x, y, t, yer);
  else bosMenu(x, y, yer);
});

document.addEventListener("pointerup", (e) => {
  if (!S.pdf || CIZIM.has(S.arac) || S.dene || !basili || e.button === 2 || sagTus(e)) { basili = null; return; }
  basili = null;
  if (e.target instanceof Element && e.target.closest("#katman, #ust, #arac, .panel, .hap, #bul")) return;
  setTimeout(() => {
    const sel = oku();
    if (!sel) { if (S.secim && acikMi("secim")) kapat("secim"); S.secim = null; return; }
    if (S.arac === "fosfor") boya("hl", sel);
    else if (S.arac === "alt") boya("ul", sel);
    else if (ayar.mini && !acikMi("menu")) secimCubugu(sel);
    else S.secim = sel;
  }, 12);
});

// Dokunmatikte seçim tutamaçlarla değişir: durunca çubuğu göster.
let bekle = 0;
document.addEventListener("selectionchange", () => {
  if (!S.pdf) return;
  const s = document.getSelection();
  if (!s || s.isCollapsed) {
    if (acikMi("secim") && !basili) setTimeout(() => { const d = document.getSelection(); if ((!d || d.isCollapsed) && acikMi("secim") && !dokunmatik()) { kapat("secim"); S.secim = null; } }, 60);
    return;
  }
  if (!dokunmatik() || CIZIM.has(S.arac) || S.dene) return;
  clearTimeout(bekle);
  bekle = setTimeout(() => {
    const sel = oku();
    if (!sel || acikMi("menu") || acikMi("not")) return;
    if (S.arac === "sec" && ayar.mini) secimCubugu(sel);
    else S.secim = sel;
  }, 420);
});

let gidis = 0; // bağlantı tek tıkta açılır; çift tık (kelime seçme) olursa vazgeçilir
yuzey.addEventListener("click", (e) => {
  clearTimeout(gidis);
  if (!S.pdf || e.button) return;
  if (S.dene) return deneTikla(e);
  if (CIZIM.has(S.arac)) return;
  if (e.target.closest(".annotationLayer a, .nb")) return;
  const s = document.getSelection();
  if (s && !s.isCollapsed) return;
  if (e.detail > 1) return;
  const m = katman.at(e.clientX, e.clientY, 2), bag = baglanti(e.clientX, e.clientY);
  if (m) return m.t === "note" ? notKarti(m) : isaretCubugu(m, bag);
  katman.select(null);
  if (bag && S.arac === "sec") gidis = setTimeout(() => bag.click(), 230);
});

// Bağlantının üstünde el imleci
let ustBag = null;
function bagGoster(a) {
  if (a === ustBag) return;
  ustBag?.parentNode?.classList.remove("uzeri");
  ustBag = a;
  a?.parentNode.classList.add("uzeri");
  yuzey.classList.toggle("bagda", !!a);
}
yuzey.addEventListener("pointermove", (e) => bagGoster(e.pointerType === "mouse" && !e.buttons && S.pdf && S.arac === "sec" && !S.dene ? baglanti(e.clientX, e.clientY) : null));
yuzey.addEventListener("pointerleave", () => bagGoster(null));

// Notu olan işaretin üstünde durunca notu göster
let ust = null;
yuzey.addEventListener("pointermove", (e) => {
  if (e.pointerType !== "mouse" || e.buttons || !S.pdf || acikMi() || S.dene || CIZIM.has(S.arac)) { if (ust) { ust = null; ipucu(); } return; }
  const b = e.target.closest?.(".nb");
  const m = b ? S.marks.get(b.dataset.id) : katman.at(e.clientX, e.clientY, 1);
  const id = m?.n ? m.id : null;
  if (id === ust) return;
  ust = id;
  ipucu(id && katman.rect(m), id && m.n);
});
yuzey.addEventListener("pointerleave", () => { ust = null; ipucu(); });
kap.addEventListener("scroll", () => { ipucu(); ust = null; if (acikMi("secim") || acikMi("isaret") || acikMi("menu")) kapat(); }, { passive: true });

// ---------------------------------------------------------------- kalem, alan, silgi, not

let ciz = null, kalemli = false, sonCizim = null;
const NS = "http://www.w3.org/2000/svg";

yuzey.addEventListener("pointerdown", (e) => {
  if (!S.pdf || !CIZIM.has(S.arac) || e.button !== 0 || sagTus(e)) return;
  if (e.target.closest?.(".nb") && S.arac !== "silgi") return;
  if (e.pointerType === "pen" && !kalemli) { kalemli = true; document.body.classList.add("kalemli"); }
  if (e.pointerType === "touch" && (kalemli || ciz)) return; // Pencil varken parmak sayfayı kaydırır
  const yer = katman.locate(e.clientX, e.clientY);
  if (!yer) return;
  e.preventDefault();
  kapat();
  if (S.arac === "not") { ciz = { arac: "not", yer, id: e.pointerId, x: e.clientX, y: e.clientY }; return; }
  try { yuzey.setPointerCapture(e.pointerId); } catch {}
  const o = katman.ensure(yer.p), vp = katman.vp(yer.p);
  ciz = { arac: S.arac, id: e.pointerId, yer, vp, o, pts: [[yuvar(yer.x), yuvar(yer.y)]], x0: yer.x, y0: yer.y, silinen: new Set() };
  if (S.arac === "silgi") { silgi(e); return; }
  const g = document.createElementNS(NS, "path");
  const kalem = S.arac === "kalem", hi = kalem && ayar.kalemHi;
  for (const s of [o.hl, o.ln]) s.setAttribute("viewBox", `0 0 ${vp.width} ${vp.height}`);
  if (kalem) {
    g.setAttribute("fill", "none");
    g.setAttribute("stroke", hi ? RENK[ayar.renk].hl : RENK[ayar.kalem].ln);
    g.setAttribute("stroke-width", hi ? ayar.kalemW * 6 + 2 : ayar.kalemW);
    g.setAttribute("stroke-linecap", "round");
    g.setAttribute("stroke-linejoin", "round");
  } else {
    g.setAttribute("fill", RENK[ayar.renk].hl);
    g.setAttribute("stroke", RENK[ayar.renk].ln);
    g.setAttribute("stroke-opacity", ".55");
  }
  (hi || !kalem ? o.hl : o.ln).append(g);
  ciz.g = g;
  izCiz();
});

function izCiz() {
  const at = (p) => ciz.vp.convertToViewportPoint(p[0], p[1]).map((v) => v.toFixed(1)).join(" ");
  if (ciz.arac === "alan") {
    const [a, b] = [ciz.pts[0], ciz.pts[ciz.pts.length - 1]];
    const c = [ciz.vp.convertToViewportPoint(...a), ciz.vp.convertToViewportPoint(...b)];
    const x = Math.min(c[0][0], c[1][0]), y = Math.min(c[0][1], c[1][1]), w = Math.abs(c[0][0] - c[1][0]), h = Math.abs(c[0][1] - c[1][1]);
    ciz.g.setAttribute("d", `M${x} ${y}h${w}v${h}h${-w}Z`);
  } else ciz.g.setAttribute("d", "M" + ciz.pts.map(at).join("L") + (ciz.pts.length === 1 ? "l.01 0" : ""));
}

yuzey.addEventListener("pointermove", (e) => {
  if (!ciz || e.pointerId !== ciz.id) return;
  if (ciz.arac === "not") return;
  e.preventDefault();
  if (ciz.arac === "silgi") { silgi(e); return; }
  const r = ciz.yer.view.div.getBoundingClientRect(), vp = ciz.yer.view.viewport, k = vp.width / r.width;
  const ev = (e.getCoalescedEvents?.() || []).length ? e.getCoalescedEvents() : [e];
  for (const c of ev) {
    const cx = Math.min(r.width, Math.max(0, c.clientX - r.left)) * k, cy = Math.min(r.height, Math.max(0, c.clientY - r.top)) * k;
    const p = vp.convertToPdfPoint(cx, cy).map(yuvar);
    if (ciz.arac === "alan" || e.shiftKey) {
      if (e.shiftKey && ciz.arac === "kalem") { // düz çizgi
        const a = ciz.pts[0];
        if (Math.abs(p[0] - a[0]) > Math.abs(p[1] - a[1]) * 4) p[1] = a[1];
        else if (Math.abs(p[1] - a[1]) > Math.abs(p[0] - a[0]) * 4) p[0] = a[0];
      }
      ciz.pts = [ciz.pts[0], p];
    } else {
      const s = ciz.pts[ciz.pts.length - 1];
      if (Math.hypot(p[0] - s[0], p[1] - s[1]) > 0.6) ciz.pts.push(p);
    }
  }
  izCiz();
});

function silgi(e) {
  const m = katman.at(e.clientX, e.clientY, 5);
  if (!m) return;
  for (const x of grup(m)) {
    if (ciz.silinen.has(x)) continue;
    ciz.silinen.add(x);
    const o = katman.pages.get(x.p);
    o?.nodes.forEach((n) => n.querySelectorAll(`[data-id="${x.id}"]`).forEach((g) => g.classList.add("gidiyor")));
  }
}

function bitir(e) {
  if (!ciz || e.pointerId !== ciz.id) return;
  const c = ciz;
  ciz = null;
  if (c.arac === "not") {
    if (e.type === "pointerup" && Math.hypot(e.clientX - c.x, e.clientY - c.y) < 8) { aracSec("sec"); notKoy(c.yer); }
    return;
  }
  if (c.arac === "silgi") {
    if (c.silinen.size) sil([...c.silinen]);
    return;
  }
  c.g.remove();
  if (e.type === "pointercancel") return;
  const a = c.pts[0], b = c.pts[c.pts.length - 1];
  if (c.arac === "alan") {
    if (Math.abs(a[0] - b[0]) < 5 || Math.abs(a[1] - b[1]) < 5) return;
    ekle({ t: "box", c: ayar.renk, p: c.yer.p, r: [a[0], a[1], b[0], b[1]] });
    return;
  }
  const hi = !!ayar.kalemHi, w = hi ? ayar.kalemW * 6 + 2 : ayar.kalemW, renk = hi ? ayar.renk : ayar.kalem, pts = sadele(c.pts);
  // Art arda çizilen izler (bir kelime, bir ok) tek işaret olur; geri alma yine çizgi çizgi.
  const son = sonCizim && S.marks.get(sonCizim.id);
  if (son && Date.now() - sonCizim.t < 1400 && son.p === c.yer.p && son.c === renk && son.w === w && !!son.hi === hi) {
    islem([{ ilk: son, son: { ...son, pts: [...son.pts, pts] } }]);
    sonCizim.t = Date.now();
  } else {
    const m = ekle({ t: "ink", c: renk, p: c.yer.p, w, pts: [pts], ...(hi ? { hi: true } : {}) });
    sonCizim = { id: m.id, t: Date.now() };
  }
}
yuzey.addEventListener("pointerup", bitir);
yuzey.addEventListener("pointercancel", bitir);

/** Gereksiz noktaları atar (Douglas–Peucker, 0,35 nokta). */
function sadele(p) {
  if (p.length < 4) return p;
  const keep = new Uint8Array(p.length);
  keep[0] = keep[p.length - 1] = 1;
  const yig = [[0, p.length - 1]];
  while (yig.length) {
    const [a, b] = yig.pop();
    let far = 0, at = -1;
    const dx = p[b][0] - p[a][0], dy = p[b][1] - p[a][1], l = Math.hypot(dx, dy) || 1e-6;
    for (let i = a + 1; i < b; i++) {
      const d = Math.abs((p[i][0] - p[a][0]) * dy - (p[i][1] - p[a][1]) * dx) / l;
      if (d > far) { far = d; at = i; }
    }
    if (far > 0.35) { keep[at] = 1; yig.push([a, at], [at, b]); }
  }
  return p.filter((_, i) => keep[i]);
}

// ---------------------------------------------------------------- kendini dene

const kapali = () => [...S.marks.values()].filter((m) => m.t === "hl" || m.t === "box");
export function dene() {
  if (S.dene) return deneBitir();
  if (!kapali().length) { tost("Önce birkaç yeri vurgula; sonra burada üstleri kapanır.", { simge: "goz" }); return; }
  aracSec("sec");
  S.dene = true;
  katman.open.clear();
  document.body.classList.add("dene");
  emit("dene");
}
export function deneBitir() {
  S.dene = false;
  katman?.open.clear();
  document.body.classList.remove("dene");
  document.querySelectorAll(".mk g.acik").forEach((g) => g.classList.remove("acik"));
  emit("dene");
}
function deneTikla(e) {
  const m = katman.at(e.clientX, e.clientY, 3);
  if (!m || (m.t !== "hl" && m.t !== "box")) return;
  const acik = !katman.open.has(m.id);
  for (const x of grup(m)) {
    acik ? katman.open.add(x.id) : katman.open.delete(x.id);
    document.querySelectorAll(`.mk g[data-id="${x.id}"]`).forEach((g) => g.classList.toggle("acik", acik));
  }
  emit("dene");
}
export function deneHepsi(acik) {
  for (const m of kapali()) acik ? katman.open.add(m.id) : katman.open.delete(m.id);
  document.querySelectorAll(".mk-hl g").forEach((g) => g.classList.toggle("acik", acik));
  emit("dene");
}
export const deneSayi = () => { const k = kapali(); return [k.filter((m) => katman.open.has(m.id)).length, k.length]; };

// ---------------------------------------------------------------- kısayollar

const yaziyor = (t) => t instanceof Element && (/^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName) || t.isContentEditable);

addEventListener("keydown", (e) => {
  if (!S.pdf || pencereVar() || e.isComposing) return;
  if (menuTusu(e)) return;
  const cmd = e.ctrlKey || e.metaKey, k = e.key.length === 1 ? e.key.toLocaleLowerCase("tr") : e.key;
  if (cmd && !e.altKey) {
    const f = { z: () => (e.shiftKey ? ileri() : geri()), y: ileri, s: () => emit("kaydetPenceresi"), f: () => emit("ara", oku()?.text.slice(0, 80) || ""), p: () => emit("yazdir"),
      "+": () => yakin(1), "=": () => yakin(1), "-": () => yakin(-1), 0: () => yakinlikDegeri("auto") }[k];
    if (k === "z" && yaziyor(e.target)) return;
    if (k === "a" && !yaziyor(e.target)) { e.preventDefault(); sayfayiSec(); return; }
    if (k === "c" && !yaziyor(e.target)) { const s = oku(); if (s) { e.preventDefault(); kopya(s.text); } return; }
    if (f) {
      e.preventDefault();
      if (k === "z" || k === "y") kapat();
      f();
    }
    return;
  }
  if (e.key === "Escape") {
    if (acikMi()) kapat();
    else if (S.dene) deneBitir();
    else if (S.arac !== "sec") aracSec("sec");
    else { secimIptal(); katman.select(null); emit("esc"); }
    return;
  }
  if (yaziyor(e.target) || e.altKey) return;
  const sel = S.secim || oku();
  const sm = katman.sel && S.marks.get(katman.sel);
  if (e.key === "ContextMenu" || (e.key === "F10" && e.shiftKey)) { // klavyeden sağ tık
    const r = sel ? sel.rects.at(-1) : sm && katman.rect(sm);
    if (!r) return;
    e.preventDefault();
    klavyede = Date.now();
    if (sel) secimMenusu(r.right, r.bottom + 4, sel);
    else isaretMenusu(r.left, r.bottom + 4, sm);
    menuTusu({ key: "Home", preventDefault() {} });
    return;
  }
  const yap = {
    h: () => (sel ? boya("hl", sel) : sm && TUR[sm.t].metin ? turDegis(sm, "hl") : aracSec("fosfor")),
    u: () => (sel ? boya("ul", sel) : sm && TUR[sm.t].metin ? turDegis(sm, "ul") : aracSec("alt")),
    d: () => (sel ? boya("sq", sel) : sm && TUR[sm.t].metin && turDegis(sm, "sq")),
    s: () => (sel ? boya("st", sel) : sm && TUR[sm.t].metin && turDegis(sm, "st")),
    n: () => (sel ? notluVurgu(sel) : sm ? notKarti(sm) : aracSec("not")),
    v: () => aracSec("sec"), k: () => aracSec("kalem"), a: () => aracSec("alan"), e: () => aracSec("silgi"),
    i: () => emit("panel", "sag"), ı: () => emit("panel", "sag"), g: () => dene(), "?": () => emit("yardim"),
    Delete: () => sm && silSor(sm), Backspace: () => sm && silSor(sm),
    Home: () => git(1), End: () => git(viewer.pagesCount),
    ArrowLeft: () => kap.scrollWidth <= kap.clientWidth + 2 && git(viewer.currentPageNumber - 1),
    ArrowRight: () => kap.scrollWidth <= kap.clientWidth + 2 && git(viewer.currentPageNumber + 1),
  };
  const sayi = "123456".indexOf(k);
  if (sayi >= 0 && k.length === 1) {
    e.preventDefault();
    if (sel) uygula("hl", FOSFOR[sayi], sel);
    else if (sm) degistir(sm, { c: renkListesi(sm)[0][sayi] });
    else { const [key, list] = renkKumesi(); ayarla({ [key]: list[sayi] }); imlecler(); emit("arac"); }
    return;
  }
  if (yap[k]) { e.preventDefault(); yap[k](); }
});

function sayfayiSec() {
  const v = viewer.getPageView(viewer.currentPageNumber - 1), d = v?.textLayer?.div;
  if (!d) return;
  const r = document.createRange();
  r.selectNodeContents(d);
  const s = document.getSelection();
  s.removeAllRanges();
  s.addRange(r);
}

on("belge", () => { sonCizim = null; S.secim = null; kalemli = false; document.body.classList.remove("kalemli"); document.body.dataset.arac = "sec"; imlecler(); });
