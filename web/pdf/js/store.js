// Kayıt: PDF'ler ve işaretler yalnızca bu cihazın tarayıcısında durur (IndexedDB "cakir-pdf").
// ÇAKIR uygulamasının dosyaları ("cakir-files") aynı adreste olduğu için buradan da okunabilir.

function idb(name, version, upgrade) {
  let p = null;
  return () => {
    if (!p) {
      p = new Promise((res, rej) => {
        const r = indexedDB.open(name, version);
        r.onupgradeneeded = () => upgrade(r.result);
        r.onsuccess = () => {
          const d = r.result;
          d.onversionchange = () => { d.close(); p = null; };
          d.onclose = () => { p = null; };
          res(d);
        };
        r.onerror = () => { p = null; rej(r.error); };
        r.onblocked = () => {};
      });
    }
    return p;
  };
}

const mine = idb("cakir-pdf", 1, (d) => {
  d.createObjectStore("docs", { keyPath: "id" });
  d.createObjectStore("blobs");
  d.createObjectStore("anns");
});
// ÇAKIR'daki açılışla birebir aynı olmalı (sürüm 1, anahtarsız "files").
const theirs = idb("cakir-files", 1, (d) => { d.createObjectStore("files"); });

async function run(db, stores, mode, fn) {
  const d = await db();
  return new Promise((res, rej) => {
    const t = d.transaction(stores, mode);
    let out;
    const r = fn(t);
    if (r) r.onsuccess = () => { out = r.result; };
    t.oncomplete = () => res(out);
    t.onerror = () => rej(t.error);
    t.onabort = () => rej(t.error || new Error("iptal"));
  });
}

export const store = {
  docs: () => run(mine, ["docs"], "readonly", (t) => t.objectStore("docs").getAll()),
  doc: (id) => run(mine, ["docs"], "readonly", (t) => t.objectStore("docs").get(id)),
  putDoc: (d) => run(mine, ["docs"], "readwrite", (t) => { t.objectStore("docs").put(d); }),
  blob: (id) => run(mine, ["blobs"], "readonly", (t) => t.objectStore("blobs").get(id)),
  putBlob: (id, b) => run(mine, ["blobs"], "readwrite", (t) => { t.objectStore("blobs").put(b, id); }),
  anns: (id) => run(mine, ["anns"], "readonly", (t) => t.objectStore("anns").get(id)),
  putAnns: (id, v) => run(mine, ["anns"], "readwrite", (t) => { t.objectStore("anns").put(v, id); }),
  remove: (id) => run(mine, ["docs", "blobs", "anns"], "readwrite", (t) => {
    t.objectStore("docs").delete(id);
    t.objectStore("blobs").delete(id);
    t.objectStore("anns").delete(id);
  }),
};

export const cakir = {
  file: (key) => run(theirs, ["files"], "readonly", (t) => t.objectStore("files").get(key)),
  keys: () => run(theirs, ["files"], "readonly", (t) => t.objectStore("files").getAllKeys()),

  /** Uygulamadaki denemelerden, bu cihazda PDF'i olanlar: {key, ad, tur, gun, dosya} */
  async exams() {
    try {
      const raw = localStorage.getItem("flutter.cakir_state_v1");
      if (!raw) return [];
      let s = JSON.parse(raw);
      if (typeof s === "string") s = JSON.parse(s);
      const have = new Set((await this.keys()) || []);
      return (s.exams || [])
        .filter((e) => e && e.pk && have.has(e.pk))
        .map((e) => ({ key: e.pk, ad: e.n || `${e.k} Denemesi`, tur: e.k || "", gun: Date.parse(e.d) || 0, dosya: e.pf || "" }))
        .sort((a, b) => b.gun - a.gun);
    } catch {
      return [];
    }
  },
};

// Küçük ayarlar (localStorage).
const AYAR = "cakir-pdf-ayar";
const ilk = { kagit: "beyaz", mini: true, renk: "sari", cizgi: "kirmizi", kalem: "kirmizi", kalemW: 2, etiket: {}, ozet: true, sag: false, sol: false, gordu: false };
export const ayar = (() => {
  let v = { ...ilk };
  try { v = { ...v, ...JSON.parse(localStorage.getItem(AYAR) || "{}") }; } catch {}
  return v;
})();
export function ayarla(p) {
  Object.assign(ayar, p);
  try { localStorage.setItem(AYAR, JSON.stringify(ayar)); } catch {}
}
