// PDF görüntüleyici: pdf.js'in hazır bileşeni, üstünde işaret katmanı, yakınlık ve sayfa işleri.
import { S, on, emit, sayfada } from "./durum.js";
import { Katman } from "./katman.js";
import { bounds } from "./draw.js";
import { clamp, dokunmatik, sakin } from "./util.js";
import { ayar } from "./store.js";

const PJ = new URL("../vendor/pdfjs-6.5.438/", import.meta.url).href;
export const kap = document.getElementById("kap");
export const yuzey = document.getElementById("viewer");

export let P = null; // pdf.js çekirdeği
let V = null; // görüntüleyici bileşenleri
export let viewer = null, katman = null, bus = null;
let link = null, bulucu = null;
export let notAc = () => {};
export const notAcan = (fn) => { notAc = fn; };

// pdf.js'in çeviri katmanı yerine boş nesne: dil dosyası aramasın.
const dilsiz = {
  getLanguage: () => "tr", getDirection: () => "ltr", get: async (_, __, f) => f || "",
  translate: async () => {}, translateOnce: async () => {}, destroy: async () => {}, pause() {}, resume() {},
};

// Metin katmanı görünmez bir yazıdır ve genel bir yazı tipiyle dizilir; harfler kâğıttaki yerinden
// birkaç nokta kayar. Her parçaya PDF'in kendi yazı tipini verince seçim harfi harfine oturur.
globalThis.FontInspector ||= { enabled: true }; // pdf.js parçalara yazı tipinin adını yazsın
const olcek = document.createElement("canvas").getContext("2d");
function oturt(layer) {
  const en = (font, t) => { olcek.font = "100px " + font; return olcek.measureText(t).width; };
  for (const s of layer?.querySelectorAll("span[data-font-name]") || []) {
    const ad = s.dataset.fontName, genel = s.style.fontFamily, t = s.textContent;
    delete s.dataset.fontName;
    if (!t.trim() || genel.includes(ad)) continue;
    const yeni = `"${ad}", ${genel}`, w0 = en(genel, t), w1 = en(yeni, t);
    if (!(w0 / w1 > 0.2 && w0 / w1 < 5)) continue;
    s.style.fontFamily = yeni;
    const sx = parseFloat(s.style.getPropertyValue("--scale-x"));
    if (!sx) continue;
    // Harfler kendi genişliğinde dursun, farkı kelime araları alsın (iki yana yaslı yazı da böyle dizilir).
    const n = t.match(/[ \u00a0]/g)?.length, bos = n && en(yeni, " "), ara = n && (sx * w0 - w1) / n + bos;
    if (ara > 12 && ara < 60) {
      s.style.setProperty("--scale-x", 1);
      s.style.wordSpacing = (ara - bos) / 100 + "em";
    } else s.style.setProperty("--scale-x", (sx * w0) / w1);
  }
}

/** pdf.js çekirdeğini yükler (ana sayfadaki küçük resimler de kullanır). */
let yuk = null;
export function motor() {
  yuk ||= (async () => {
    P = await import(PJ + "pdf.min.mjs");
    globalThis.pdfjsLib ||= P;
    P.GlobalWorkerOptions.workerSrc = PJ + "pdf.worker.min.mjs";
    V = await import(PJ + "pdf_viewer.mjs");
    kur();
    return P;
  })().catch((e) => { yuk = null; throw e; });
  return yuk;
}

/** PDF'i açar; parola gerekirse sor(yanlis) çağrılır, null dönerse vazgeçilir. */
export async function belgeAc(data, sor, adim) {
  await motor();
  const task = P.getDocument({
    data, standardFontDataUrl: PJ + "standard_fonts/", wasmUrl: PJ + "wasm/", iccUrl: PJ + "iccs/", enableXfa: false,
  });
  let sifre = "";
  task.onPassword = async (ver, neden) => {
    const s = await sor(neden === P.PasswordResponses.INCORRECT_PASSWORD);
    if (s === null || s === undefined) { task.destroy(); return; }
    sifre = s;
    ver(s);
  };
  task.onProgress = (p) => adim?.(p.total ? p.loaded / p.total : 0);
  const pdf = await task.promise;
  return { pdf, sifre };
}

function kur() {
  bus = new V.EventBus();
  link = new V.PDFLinkService({ eventBus: bus, externalLinkTarget: V.LinkTarget.BLANK, externalLinkRel: "noopener noreferrer nofollow" });
  bulucu = new V.PDFFindController({ eventBus: bus, linkService: link });
  viewer = new V.PDFViewer({
    container: kap, viewer: yuzey, eventBus: bus, linkService: link, findController: bulucu, l10n: dilsiz,
    textLayerMode: 1, annotationMode: P.AnnotationMode.ENABLE, annotationEditorMode: P.AnnotationEditorType.DISABLE,
    enableAutoLinking: false, maxCanvasPixels: dokunmatik() ? 2 ** 23 : 2 ** 25,
  });
  link.setViewer(viewer);
  katman = new Katman(viewer, sayfada, { note: (id, dugme) => notAc(id, dugme) });
  bus.on("pagerendered", (e) => katman.paint(e.pageNumber - 1));
  bus.on("textlayerrendered", (e) => { oturt(viewer.getPageView(e.pageNumber - 1)?.textLayer?.div); katman.paint(e.pageNumber - 1); });
  bus.on("rotationchanging", () => requestAnimationFrame(hepsiniCiz));
  bus.on("pagechanging", (e) => emit("sayfa", e.pageNumber));
  bus.on("scalechanging", (e) => emit("olcek", e.scale));
  bus.on("updateviewarea", ({ location: l }) => {
    if (!S.doc || !l) return;
    S.doc.yer = { p: l.pageNumber, s: viewer.currentScaleValue, t: l.top, l: l.left, r: viewer.pagesRotation };
    emit("yer");
  });
  bus.on("updatefindmatchescount", (e) => emit("bul", e.matchesCount, null));
  bus.on("updatefindcontrolstate", (e) => emit("bul", e.matchesCount, e.state));
  bus.on("pagesinit", () => {
    const y = S.doc?.yer;
    if (y?.r) viewer.pagesRotation = y.r;
    viewer.currentScaleValue = y?.s || (innerWidth < 760 ? "page-width" : "auto");
    if (y?.p && y.p <= viewer.pagesCount) {
      viewer.scrollPageIntoView({ pageNumber: y.p, destArray: [null, { name: "XYZ" }, y.l ?? null, y.t ?? null, null], allowNegativeOffset: true });
    } else kap.scrollTop = 0;
    emit("hazir");
  });
}

const hepsiniCiz = () => { for (let p = 0; p < viewer.pagesCount; p++) if (katman.pages.has(p)) katman.paint(p); };

on("isaret", ({ sayfalar, yeni, hepsi } = {}) => {
  if (!katman || !S.pdf) return;
  if (hepsi) for (let p = 0; p < viewer.pagesCount; p++) katman.paint(p);
  else for (const p of sayfalar) katman.paint(p, yeni);
});

export function goster(pdf) {
  katman.reset();
  viewer.setDocument(pdf);
  link.setDocument(pdf, null);
}
export function bosalt() {
  if (!viewer) return;
  katman.reset();
  viewer.setDocument(null);
  link.setDocument(null, null);
}

// ---------------------------------------------------------------- sayfa ve yakınlık

export const gorunenler = () => [...viewer.getCachedPageViews()].filter((v) => v.textLayer?.div?.isConnected).sort((a, b) => a.id - b.id);

export function git(n) {
  n = clamp(Math.round(n) || 1, 1, viewer.pagesCount);
  viewer.scrollPageIntoView({ pageNumber: n });
}
export const yakin = (steps, origin) => viewer.updateScale({ steps, drawingDelay: 300, origin });
export function yakinlikDegeri(v) { viewer.currentScaleValue = v; }
export function dondur() { viewer.pagesRotation = (viewer.pagesRotation + 90) % 360; }
export const basliklar = () => S.pdf.getOutline().catch(() => null);
export const basligaGit = (dest) => link.goToDestination(dest);

// Bağlantılar fareyi tutmaz (yoksa üstlerinden yazı seçilemezdi); yerlerini buradan buluruz.
const bagYer = new WeakMap(); // katman düğümü → {aci, list}
/** Ekran noktasının altındaki bağlantı düğümü; yoksa null. */
export function baglanti(x, y) {
  const view = katman?.locate(x, y)?.view, d = view?.div.querySelector(".annotationLayer");
  if (!d || d.hidden) return null;
  const r = view.div.getBoundingClientRect(), aci = view.viewport.rotation;
  let k = bagYer.get(d);
  if (!k || k.aci !== aci || k.say !== d.childElementCount) {
    const list = [...d.querySelectorAll(".linkAnnotation > a")].map((a) => {
      const b = a.getBoundingClientRect();
      return { a, l: (b.left - r.left) / r.width, r: (b.right - r.left) / r.width, t: (b.top - r.top) / r.height, b: (b.bottom - r.top) / r.height };
    });
    bagYer.set(d, (k = { aci, say: d.childElementCount, list }));
  }
  const u = (x - r.left) / r.width, v = (y - r.top) / r.height;
  let en = null;
  for (const b of k.list) if (u >= b.l && u <= b.r && v >= b.t && v <= b.b && (!en || (b.r - b.l) * (b.b - b.t) < (en.r - en.l) * (en.b - en.t))) en = b;
  return en?.a.isConnected ? en.a : null;
}

/** İşaretin olduğu yere kayar ve onu parlatır. */
export function isareteGit(m) {
  const view = viewer.getPageView(m.p);
  if (!view) return;
  const b = bounds(m), vp = view.viewport;
  const c = [vp.convertToViewportPoint(b[0], b[1]), vp.convertToViewportPoint(b[2], b[3])];
  const y = Math.min(c[0][1], c[1][1]), x0 = Math.min(c[0][0], c[1][0]), x1 = Math.max(c[0][0], c[1][0]);
  const d = view.div, r = d.getBoundingClientRect(), k = kap.getBoundingClientRect();
  const top = kap.scrollTop + (r.top - k.top) + y - kap.clientHeight * 0.3;
  const sx = r.left - k.left + x0, ex = r.left - k.left + x1;
  const left = sx < 20 || ex > kap.clientWidth - 20 ? kap.scrollLeft + sx - 40 : kap.scrollLeft;
  const far = Math.abs(top - kap.scrollTop) > kap.clientHeight * 2.5;
  kap.scrollTo({ top, left, behavior: far || sakin() ? "auto" : "smooth" });
  setTimeout(() => katman.flash(m.id), far ? 260 : 380);
}

// Ctrl + tekerlek ve iki parmakla yakınlaştırma
let birikim = 1;
kap.addEventListener("wheel", (e) => {
  if (!e.ctrlKey && !e.metaKey) return;
  e.preventDefault();
  if (!S.pdf) return;
  const d = e.deltaMode === 1 ? e.deltaY * 30 : e.deltaMode === 2 ? e.deltaY * 200 : e.deltaY;
  birikim *= Math.exp(-clamp(d, -60, 60) / 260);
  if (Math.abs(birikim - 1) < 0.015) return;
  viewer.updateScale({ scaleFactor: birikim, drawingDelay: 300, origin: [e.clientX, e.clientY] });
  birikim = 1;
}, { passive: false });

let tut = null;
kap.addEventListener("touchstart", (e) => {
  if (e.touches.length !== 2) return;
  const [a, b] = e.touches;
  tut = { d: Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY), x: (a.clientX + b.clientX) / 2, y: (a.clientY + b.clientY) / 2 };
}, { passive: true });
kap.addEventListener("touchmove", (e) => {
  if (!tut || e.touches.length !== 2) return;
  e.preventDefault();
  const [a, b] = e.touches, d = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
  const x = (a.clientX + b.clientX) / 2, y = (a.clientY + b.clientY) / 2, k = d / tut.d;
  if (Math.abs(k - 1) > 0.02) {
    viewer.updateScale({ scaleFactor: k, drawingDelay: 300, origin: [x, y] });
    tut.d = d;
  }
  kap.scrollLeft -= x - tut.x;
  kap.scrollTop -= y - tut.y;
  tut.x = x; tut.y = y;
}, { passive: false });
for (const t of ["touchend", "touchcancel"]) kap.addEventListener(t, (e) => { if (e.touches.length < 2) tut = null; }, { passive: true });

// ---------------------------------------------------------------- belgede ara

export function ara(query, { again, back } = {}) {
  bus.dispatch("find", {
    source: null, type: again ? "again" : "", query, caseSensitive: false, entireWord: false, highlightAll: true, findPrevious: !!back, matchDiacritics: false,
  });
}
export const aramayiKapat = () => bus?.dispatch("findbarclose", { source: null });

/** Sayfayı küçük tuvale çizer. */
export async function kucukResim(pdf, n, width) {
  const page = await pdf.getPage(n), v = page.getViewport({ scale: 1 });
  const vp = page.getViewport({ scale: width / v.width });
  const c = document.createElement("canvas");
  c.width = Math.round(vp.width);
  c.height = Math.round(vp.height);
  await page.render({ canvas: c, viewport: vp, annotationMode: P.AnnotationMode.ENABLE, background: "#fff" }).promise;
  return { canvas: c, vp: v };
}
export const kagitUygula = () => { document.body.dataset.kagit = ayar.kagit; };
