// Açık belgenin durumu: işaretler, geri al / yinele, kendiliğinden kayıt.
import { store } from "./store.js";
import { uid, debounce } from "./util.js";
import { coverage } from "./draw.js";

export const S = {
  doc: null, // {id, ad, boy, sayfa, acildi, say, notlar, yer, resim}
  pdf: null, // pdf.js belgesi
  sifre: "",
  marks: new Map(),
  arac: "sec",
  dene: false,
  undo: [],
  redo: [],
};

const dinle = {};
export const on = (ev, fn) => { (dinle[ev] ||= []).push(fn); };
export const emit = (ev, ...a) => { for (const fn of dinle[ev] || []) fn(...a); };

export const sayfada = (p) => [...S.marks.values()].filter((m) => m.p === p).sort((a, b) => a.z - b.z);
export const hepsi = () => [...S.marks.values()];
/** Aynı seçimin öbür sayfadaki parçaları dahil. */
export const grup = (m) => (m.g ? hepsi().filter((x) => x.g === m.g) : [m]);

// ---------------------------------------------------------------- kayıt

const kanal = "BroadcastChannel" in window ? new BroadcastChannel("cakir-pdf") : null;
const ben = uid();
kanal?.addEventListener("message", (e) => {
  const v = e.data;
  if (!v || v.ben === ben || !S.doc || v.id !== S.doc.id) return;
  // Aynı belge başka sekmede işaretlendi: burada da görünsün.
  yukle(v.marks);
  emit("isaret", { hepsi: true });
});

async function yaz() {
  const d = S.doc;
  if (!d) return;
  const marks = hepsi();
  d.say = marks.length ? new Set(marks.map((m) => m.g || m.id)).size : 0;
  d.notlar = marks.filter((m) => m.n).length;
  try {
    await store.putAnns(d.id, { marks, z: Date.now() });
    await store.putDoc(d);
    kanal?.postMessage({ ben, id: d.id, marks });
    emit("kayit", true);
  } catch (e) {
    console.error(e);
    emit("kayit", false, e);
  }
}
export const kaydet = debounce(yaz, 280);
/** Bekleyen kayıt varsa hemen yaz. */
export const hemenKaydet = () => kaydet.flush();

export function yukle(list) {
  S.marks = new Map();
  for (const m of list || []) if (m && m.id) S.marks.set(m.id, m);
}

// ---------------------------------------------------------------- değişiklikler

function uygula(list, key) {
  const pages = new Set();
  for (const d of list) {
    const now = d[key], old = d[key === "son" ? "ilk" : "son"];
    const id = (now || old).id;
    if (old) pages.add(old.p);
    if (now) { pages.add(now.p); S.marks.set(id, now); } else S.marks.delete(id);
  }
  return pages;
}

/** list: [{ilk, son}] (ilk yoksa ekleme, son yoksa silme). Tek adımda geri alınır. */
export function islem(list, { yeni, sessiz } = {}) {
  if (!list.length) return;
  const pages = uygula(list, "son");
  S.undo.push(list);
  if (S.undo.length > 200) S.undo.shift();
  S.redo.length = 0;
  emit("isaret", { sayfalar: pages, yeni: yeni ? new Set(list.filter((d) => !d.ilk).map((d) => d.son.id)) : null, sessiz });
  kaydet();
}

export function geri() {
  const l = S.undo.pop();
  if (!l) return false;
  const pages = uygula(l, "ilk");
  S.redo.push(l);
  emit("isaret", { sayfalar: pages });
  kaydet();
  return true;
}
export function ileri() {
  const l = S.redo.pop();
  if (!l) return false;
  const pages = uygula(l, "son");
  S.undo.push(l);
  emit("isaret", { sayfalar: pages });
  kaydet();
  return true;
}

/** Seçimin parçalarından işaret üretir. Aynı yerdeki aynı tür işaretin yerine geçer, notu taşınır. */
export function isaretle(parts, t, c) {
  const g = parts.length > 1 ? uid() : undefined, z = Date.now();
  const yeni = parts.map((x, i) => ({ id: uid(), t, c, p: x.p, q: x.q, s: x.s, z: z + i, ...(g ? { g } : {}) }));
  const list = [];
  for (const m of hepsi()) {
    if (m.t !== t) continue;
    if (yeni.some((n) => n.p === m.p && coverage(m, n) > 0.9)) {
      list.push({ ilk: m, son: null });
      if (m.n && !yeni[0].n) yeni[0].n = m.n;
    }
  }
  islem([...list, ...yeni.map((son) => ({ ilk: null, son }))], { yeni: true });
  return yeni;
}

export function ekle(m) {
  const son = { id: uid(), z: Date.now(), ...m };
  islem([{ ilk: null, son }], { yeni: true });
  return son;
}

export function degistir(m, patch, opt) {
  const list = grup(m).map((x) => {
    const p = { ...x, ...patch, zz: Date.now() };
    if ("n" in patch) { if (x.id === m.id && patch.n) p.n = patch.n; else delete p.n; }
    return { ilk: x, son: p };
  });
  islem(list, opt);
  return S.marks.get(m.id);
}

export function sil(marks) {
  const all = new Set(marks.flatMap(grup));
  islem([...all].map((m) => ({ ilk: m, son: null })));
  return all.size;
}
