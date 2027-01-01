// Pencereler: kaydet, renklerin anlamı, nasıl kullanılır, kur, parola, ad.
import { S, hepsi, on, emit, hemenKaydet } from "./durum.js";
import { RENK, FOSFOR } from "./draw.js";
import { store, ayar, ayarla } from "./store.js";
import { etiketOf } from "./araclar.js";
import { pencere, tost } from "./arayuz.js";
import { el, adi, dosyaAdi, tus, dokunmatik, tarif } from "./util.js";
import { icon } from "./icons.js";
import { isaretliPdf } from "./kaydet.js";
import { gomulu } from "./gomulu.js";

// ---------------------------------------------------------------- kaydet

const anahtar = (acik, yap) => {
  const b = el("button.sec", { role: "switch", "aria-checked": String(acik), onclick: () => { const v = b.getAttribute("aria-checked") !== "true"; b.setAttribute("aria-checked", v); yap(v); } });
  return b;
};

async function uret({ ozet, duz, adim }) {
  await hemenKaydet();
  const blob = await store.blob(S.doc.id);
  return isaretliPdf(new Uint8Array(await blob.arrayBuffer()), hepsi(), { ozet, duz, sifre: S.sifre, ad: adi(S.doc.ad), id: S.doc.id, etiket: ayar.etiket, adim });
}

export async function ver(bytes, name) {
  const blob = new Blob([bytes], { type: "application/pdf" });
  if (dokunmatik()) {
    try {
      const f = new File([blob], name, { type: blob.type });
      if (navigator.canShare?.({ files: [f] })) { await navigator.share({ files: [f], title: name }); return "paylas"; }
    } catch (e) { if (e?.name === "AbortError") return "vazgec"; }
  }
  const u = URL.createObjectURL(blob), a = el("a", { href: u, download: name, rel: "noopener" });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(u), 60000);
  return "indir";
}

let acik = false;
export function kaydetPenceresi() {
  if (!S.doc || acik) return;
  const n = S.doc.say || 0;
  if (!n) { tost(`Önce bir yeri işaretle: ${tarif()}.`, { simge: "fosfor" }); return; }
  acik = true;
  let duz = false, sonuc = null;
  const ad = dosyaAdi(S.doc.ad).replace(/\s*\(işaretli\)$/i, "") + " (işaretli).pdf";
  const cubuk = el("i"), ilerleme = el("div.gizli", {}, el("div.cubuk", {}, cubuk));
  const ozet = anahtar(ayar.ozet, (v) => { ayarla({ ozet: v }); sonuc = null; });
  ozet.innerHTML = icon("liste", 22);
  ozet.append(el("div", {}, el("b", {}, "Sona “İşaretlerim” sayfası ekle"), el("small", {}, "Bütün vurguların ve notların sayfa sayfa tek yerde")), el("span.dugme"));
  const gom = anahtar(false, (v) => { duz = v; sonuc = null; });
  gom.innerHTML = icon("damga", 22);
  gom.append(el("div", {}, el("b", {}, "Sayfaya göm"), el("small", {}, "Her telefonda ve yazıcıda görünür; sonradan silinemez")), el("span.dugme"));
  const yap = async (is) => {
    ilerleme.classList.remove("gizli");
    try {
      sonuc ||= await uret({ ozet: ayar.ozet, duz, adim: (v) => { cubuk.style.width = Math.round(v * 100) + "%"; } });
      return await is(sonuc);
    } catch (e) {
      console.error(e);
      tost("PDF hazırlanamadı: " + (e.message || "bilinmeyen hata").slice(0, 90), { kotu: true, sure: 6000 });
      ilerleme.classList.add("gizli");
      return false;
    }
  };
  pencere({
    baslik: "İşaretli PDF'i kaydet", alt: `${n} işaret${S.doc.notlar ? `, ${S.doc.notlar} not` : ""} · ${ad}`, govde: [ozet, gom, ilerleme], onclose: () => { acik = false; },
    dugmeler: [
      "showSaveFilePicker" in window && { ad: "Yerini seç…", yap: () => {
        const sec = window.showSaveFilePicker({ suggestedName: ad, types: [{ description: "PDF", accept: { "application/pdf": [".pdf"] } }] });
        return sec.then((h) => yap(async (b) => { const w = await h.createWritable(); await w.write(b); await w.close(); tost("Kaydedildi: " + h.name); }), () => false);
      } },
      { ad: dokunmatik() ? "Paylaş / kaydet" : "İndir", simge: "indir", ana: true, yap: () => yap(async (b) => {
        const r = await ver(b, ad);
        if (r === "vazgec") return false;
        tost(r === "indir" ? `İndirilenler klasöründe: ${ad}` : "Hazır", { sure: 4500 });
      }) },
    ].filter(Boolean),
  });
}

export async function yazdir() {
  if (!S.doc) return;
  const t = tost("Yazdırmaya hazırlanıyor…", { simge: "yazdir", sure: 20000 });
  try {
    const b = await uret({ ozet: false, duz: true });
    if (dokunmatik()) { t.remove(); await ver(b, dosyaAdi(S.doc.ad) + ".pdf"); return; } // paylaşım menüsünde "Yazdır" var
    const u = URL.createObjectURL(new Blob([b], { type: "application/pdf" }));
    document.getElementById("yazici")?.remove();
    const f = el("iframe", { id: "yazici", style: "position:fixed;width:0;height:0;border:0;right:0;bottom:0", title: "Yazdır" });
    f.onload = () => { t.remove(); try { f.contentWindow.focus(); f.contentWindow.print(); } catch { window.open(u, "_blank"); } };
    f.src = u;
    document.body.append(f);
    setTimeout(() => URL.revokeObjectURL(u), 600000);
  } catch (e) {
    console.error(e);
    t.remove();
    tost("Yazdırma hazırlanamadı.", { kotu: true });
  }
}

// ---------------------------------------------------------------- diğerleri

export function etiketler() {
  const v = {};
  const rows = el("div.alanlar", {}, FOSFOR.map((c) => {
    const i = el("input", { maxlength: "28", placeholder: RENK[c].etiket, "aria-label": RENK[c].ad, oninput: () => { v[c] = i.value.trim(); } });
    i.value = etiketOf(c);
    return el("label", { style: { "--r": RENK[c].hl } }, el("i"), i);
  }));
  pencere({ baslik: "Renklerin anlamı", alt: "Her renge bir iş ver; listede ve kaydedilen PDF'in sonunda bu adlarla görünür.", govde: rows, dugmeler: [
    { ad: "İlk hâline dön", yap: () => { ayarla({ etiket: {} }); emit("isaret", { sayfalar: new Set() }); emit("arac"); } },
    { ad: "Tamam", ana: true, yap: () => { const e = { ...ayar.etiket }; for (const c in v) v[c] && v[c] !== RENK[c].etiket ? (e[c] = v[c]) : delete e[c]; ayarla({ etiket: e }); emit("isaret", { sayfalar: new Set() }); emit("arac"); } },
  ] });
}

export function yardim() {
  if (dokunmatik()) {
    pencere({ baslik: "Nasıl kullanılır", alt: "Parmakla, kalemle ya da klavyeyle çalışır.", govde: el("div.adimlar.dik", {}, [
      ["Vurgula", "Yazıya basılı tut, tutamaçlarla ayarla, çubuktan renge dokun."], ["Hızlı boya", "Alttan fosforlu kalemi seç, sonra yalnızca yazıyı seç."],
      ["Kalemle çiz", "Alttan kalemi seç. Apple Pencil çizerken parmağın sayfayı kaydırır."], ["Not", "Alttan nota dokun, sonra sayfada istediğin yere dokun."],
      ["Düzelt", "İşarete dokun: rengini değiştir, not yaz ya da sil."], ["Kaydet", "Üstteki mavi düğme işaretli PDF'i hazırlar."],
    ].map(([b, t], i) => el("span", {}, el("i", {}, String(i + 1)), el("div", {}, el("b", {}, b), el("small", {}, t))))),
      dugmeler: [{ ad: "Anladım", ana: true }] });
    return;
  }
  const k = (ad, ...t) => el("div", {}, el("span", {}, ad), el("span", {}, t.map((x) => el("kbd", {}, tus(x)))));
  pencere({ genis: true, baslik: "Nasıl kullanılır", alt: "Yazıyı fareyle seç, üstüne sağ tıkla, Vurgula ya da Altını çiz de. Hiç seçmeden sağ tıklarsan bulunduğun cümleyi ya da satırı tek tıkla boyarsın.", govde: [
    el("div.kisa", {}, k("Vurgula", "H"), k("Altını çiz", "U"), k("Üstünü çiz", "S"), k("Dalgalı çiz", "D"), k("Not ekle", "N"), k("Renk seç", "1", "…", "6"), k("Geri al", "Ctrl+Z"), k("Yinele", "Ctrl+Y"), k("İşareti sil", "Del"), k("Belgede ara", "Ctrl+F"), k("PDF olarak kaydet", "Ctrl+S"), k("Yazdır", "Ctrl+P"), k("Kalem", "K"), k("Alan boya", "A"), k("Silgi", "E"), k("İşaretlerim", "I"), k("Kendini dene", "G"), k("Yakınlaştır", "Ctrl+Tekerlek")),
    el("p", { style: "color:var(--muted);font-size:13px;margin:16px 0 0" }, "İşaretlerin kendiliğinden kaydedilir ve yalnızca bu cihazda durur. Aynı PDF'i yeniden açınca yerlerinde olurlar. Fotoğraftan yapılmış (taranmış) PDF'te yazı seçilemez; orada Alan ya da Kalem kullan. Tarayıcının kendi menüsü için Shift ile sağ tıkla."),
  ], dugmeler: [{ ad: "Anladım", ana: true }] });
}

let istem = null;
addEventListener("beforeinstallprompt", (e) => { e.preventDefault(); istem = e; });
const kurulu = () => matchMedia("(display-mode: standalone)").matches || navigator.standalone;
const KUR = () => "Kendi penceresinde açılır; internet yokken de çalışır." + (dokunmatik() ? "" : " Windows'ta bir PDF'e sağ tıklayıp “Birlikte aç” ile de açabilirsin.");
/** basildi: kullanıcı düğmeye bastı (tarayıcı kurulum penceresini ancak o zaman gösterir). */
export async function kurPenceresi(basildi = true) {
  if (gomulu) { open(location.pathname + "?kur", "_blank"); return; } // kurulum kendi sayfasında yapılır
  if (kurulu()) { tost("Zaten uygulama olarak açık."); return; }
  if (istem && !basildi) { pencere({ baslik: "Bilgisayara kur", alt: KUR(), dugmeler: [{ ad: "Sonra" }, { ad: "Kur", simge: "kur", ana: true, yap: () => { kurPenceresi(); } }] }); return; }
  if (istem) {
    const p = istem;
    istem = null;
    p.prompt();
    if ((await p.userChoice).outcome === "accepted") tost("Kuruldu. Artık masaüstünden ÇAKIR PDF diye açabilirsin.", { sure: 5000 });
    return;
  }
  const safari = /Safari/.test(navigator.userAgent) && !/Chrome|Chromium|Edg/.test(navigator.userAgent), edge = /Edg\//.test(navigator.userAgent);
  const adim = dokunmatik() ? ["Paylaş düğmesine dokun", "“Ana Ekrana Ekle”yi seç"] : safari ? ["Üst menüden Dosya'yı aç", "“Dock'a Ekle”yi seç"]
    : edge ? ["Sağ üstteki ••• menüsünü aç", "Uygulamalar → “Bu siteyi uygulama olarak yükle”yi seç"] : ["Sağ üstteki ⋮ menüsünü aç", "“Yayınla, kaydet ve paylaş” → “Sayfayı uygulama olarak yükle”yi seç"];
  pencere({ baslik: dokunmatik() ? "Ana ekrana ekle" : "Bilgisayara kur", alt: KUR(), govde: el("div.adimlar.dik", {}, adim.map((t, i) => el("span", {}, el("i", {}, String(i + 1)), t))), dugmeler: [{ ad: "Tamam", ana: true }] });
}

/** Parola sorar; vazgeçilirse null. */
export const parolaSor = (yanlis) => new Promise((res) => {
  let v = null;
  const i = el("input", { type: "password", autofocus: true, autocomplete: "off", "aria-label": "Parola", onkeydown: (e) => { if (e.key === "Enter") { v = i.value; bit(); } } });
  const bit = pencere({ baslik: "Bu PDF parolalı", alt: yanlis ? "Parola tutmadı, yeniden dene." : "Açmak için parolasını yaz. Parola saklanmaz.", govde: el("div.alanlar", {}, el("label", { html: icon("kilit", 18) }, i)), onclose: () => res(v), dugmeler: [{ ad: "Vazgeç" }, { ad: "Aç", ana: true, yap: () => { v = i.value; } }] });
});

export function adlandir(d, bitti) {
  const i = el("input", { autofocus: true, maxlength: "120", "aria-label": "Ad", onkeydown: (e) => { if (e.key === "Enter") { kaydet(); bit(); } } });
  i.value = adi(d.ad);
  const kaydet = async () => { const v = i.value.trim(); if (v) { d.ad = v; await store.putDoc(d); bitti(); } };
  const bit = pencere({ baslik: "Adını değiştir", govde: el("div.alanlar", {}, el("label", { html: icon("dosya", 18) }, i)), dugmeler: [{ ad: "Vazgeç" }, { ad: "Kaydet", ana: true, yap: kaydet }] });
  i.select();
}

on("kaydetPenceresi", kaydetPenceresi);
on("yazdir", yazdir);
on("etiketler", etiketler);
on("yardim", yardim);
on("kur", () => kurPenceresi());
