// ÇAKIR PDF çevrimdışı çalışsın: uygulama dosyaları önce ağdan (yenisi gelsin), ağ yoksa önbellekten.
// Sürümü yolunda yazan kitaplıklar ve yazı tipleri değişmez: önce önbellekten.
const AD = "cakir-pdf-1";
const ILK = [
  "./", "app.css", "manifest.json", "alistirma.pdf", "icons/favicon.png", "icons/Icon-192.png",
  ...["theme", "app", "durum", "gorunum", "araclar", "paneller", "ev", "pencereler", "anlat", "arayuz", "katman", "metin", "draw", "kaydet", "store", "util", "icons", "gomulu"].map((n) => `js/${n}.js`),
  ...[400, 500, 600, 700, 800].map((w) => `fonts/Jakarta-${w}.ttf`),
  ...["pdf.min.mjs", "pdf.worker.min.mjs", "pdf_viewer.mjs", "pdf_viewer.css"].map((n) => "vendor/pdfjs-6.5.438/" + n),
  "vendor/pdf-lib-2.11.1/pdf-lib.min.js", "vendor/fontkit-2.0.12/fontkit.umd.min.js",
];

self.addEventListener("install", (e) => {
  self.skipWaiting();
  e.waitUntil(caches.open(AD).then((c) => Promise.allSettled(ILK.map((u) => c.add(new Request(u, { cache: "reload" }))))));
});
self.addEventListener("activate", (e) => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith("cakir-pdf-") && k !== AD) await caches.delete(k);
  await self.clients.claim();
})()));

self.addEventListener("fetch", (e) => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== "GET" || u.origin !== location.origin || !r.url.startsWith(self.registration.scope)) return;
  const sabit = /\/(vendor|fonts)\//.test(u.pathname);
  // Adresteki ?kur gibi ekler önbellekte ayrı sayfa olmasın.
  const anahtar = r.mode === "navigate" ? self.registration.scope : r.url;
  e.respondWith((async () => {
    const c = await caches.open(AD);
    if (sabit) { const h = await c.match(anahtar); if (h) return h; }
    try {
      const y = await fetch(r.mode === "navigate" ? r : new Request(r, { cache: "no-cache" }));
      if (y.ok && y.status === 200) c.put(anahtar, y.clone());
      return y;
    } catch (err) {
      const h = await c.match(anahtar);
      if (h) return h;
      throw err;
    }
  })());
});
