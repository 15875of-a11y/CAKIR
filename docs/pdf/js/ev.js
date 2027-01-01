// Ana sayfa: PDF seç, kaldığın yerden devam et, ÇAKIR'daki dosyalarını aç.
import { emit } from "./durum.js";
import { store, cakir, ayar } from "./store.js";
import { el, adi, neZaman, tarih, sakin, dokunmatik } from "./util.js";
import { icon } from "./icons.js";
import { menu, tost } from "./arayuz.js";
import { logo } from "./paneller.js";
import { gomulu, cakiraDon } from "./gomulu.js";

const kok = document.getElementById("evim");
const IMLEC = `<svg class="im" viewBox="0 0 24 24"><path d="M5 2.5v16.4l4.3-4 2.6 6.1 2.9-1.2-2.6-6h6z" fill="#fff" stroke="#111827" stroke-width="1.6" stroke-linejoin="round"/></svg>`;

let adresler = [];
export async function evCiz() {
  const [docs, sinav] = await Promise.all([store.docs().catch(() => []), cakir.exams()]);
  docs.sort((a, b) => b.acildi - a.acildi);
  adresler.forEach((u) => URL.revokeObjectURL(u));
  adresler = [];
  const ilk = !docs.length;
  kok.replaceChildren(el("div.evic", {},
    el("div.evbas", {}, el("span", { html: logo("e", 42) }), el("span.soz", {}, "ÇAKIR ", el("b", {}, "PDF")),
      gomulu && dokunmatik() ? null : el("button.dg", { title: dokunmatik() ? "Ana ekrana ekle" : "Bilgisayara kur", html: icon("kur", 17), onclick: () => emit("kur") }, el("span.gizle", {}, dokunmatik() ? "Ana ekrana ekle" : "Bilgisayara kur")),
      el("button.dg", { title: "ÇAKIR'a dön", html: icon("okgeri", 17), onclick: () => emit("cakira") }, el("span.gizle", {}, "ÇAKIR'a dön"))),
    el("section.kahraman", {},
      el("div", {},
        el("h1", { html: `Seç, ${dokunmatik() ? "dokun" : "sağ tıkla"}, <mark>vurgula</mark> ya da <u>altını çiz</u>.` }),
        el("p.alt-yazi", {}, "Analiz PDF'lerini ve ders notlarını fosforlu kalemle çalış. Not ekle, renklere anlam ver, işaretli hâlini PDF olarak kaydet."),
        el("div.dusur", {}, el("button.dg.ana.buyuk", { html: icon("yukle", 20, 2.3), onclick: () => emit("sec") }, "PDF seç"), dokunmatik() ? el("small", {}, "Dosyalar'dan ya da iCloud'dan") : el("small", {}, "ya da dosyayı buraya sürükleyip bırak")),
        el("div.adimlar", {}, (dokunmatik() ? ["Yazıya basılı tut", "Yeri ayarla", "Renge dokun"] : ["Yazıyı fareyle seç", "Sağ tıkla", "Vurgula de"]).map((t, i) => el("span", {}, el("i", {}, String(i + 1)), t))),
        ilk ? el("button.dg.yazi", { style: "margin-top:14px;padding-left:4px", html: icon("isilti", 17), onclick: () => emit("alistirma") }, "Dosyan yanında değil mi? Alıştırma sayfasında dene") : null),
      ornek()),
    sinav.length ? [baslik("ÇAKIR'daki PDF'lerin", "denemelerine eklediğin kitapçıklar"), el("div.sirali", {}, sinav.slice(0, 12).map((x) => el("button.sec", { html: icon("dosya", 22), onclick: () => emit("cakirdan", x.key) },
      el("div", {}, el("b", {}, x.ad), el("small", {}, [tarih(x.gun), adi(x.dosya)].filter(Boolean).join(" · "))), el("span.rozet" + (x.tur === "AYT" ? ".ayt" : ""), {}, x.tur))))] : null,
    docs.length ? [baslik("Kaldığın yerden", `${docs.length} belge bu cihazda`), el("div.belgeler", {}, docs.map(kart))] : null,
  ));
}
const baslik = (b, s) => el("div.evb", {}, el("h2", {}, b), el("small", {}, s));

function kart(d) {
  const on = el("div.on", {}, d.say ? el("span.kac", { html: icon("fosfor", 13, 2.4) }, `${d.say} işaret`) : null);
  if (d.resim) { const u = URL.createObjectURL(d.resim); adresler.push(u); on.style.backgroundImage = `url(${u})`; } else on.innerHTML += icon("dosya", 40, 1.4);
  const k = el("div.belge", { role: "button", tabindex: "0", title: adi(d.ad), onclick: () => emit("ac", d.id), onkeydown: (e) => { if (e.key === "Enter" && e.target === k) emit("ac", d.id); } },
    on, el("div.yz", {}, el("b", {}, adi(d.ad)), el("small", {}, [d.yer?.p > 1 ? `${d.yer.p}. sayfada kaldın` : `${d.sayfa} sayfa`, neZaman(d.acildi)].join(" · "))),
    el("button.ik", { title: "Seçenekler", "aria-label": "Seçenekler", html: icon("nokta3", 18), onclick: (e) => {
      e.stopPropagation();
      const b = e.currentTarget.getBoundingClientRect();
      menu(b.left, b.bottom + 4, [{ simge: "ac", ad: "Aç", yap: () => emit("ac", d.id) }, { simge: "duzenle", ad: "Adını değiştir", yap: () => emit("adlandir", d) }, "cizgi", { simge: "cop", ad: "Listeden kaldır", tehlike: true, yap: () => kaldir(d) }]);
    } }));
  return k;
}

async function kaldir(d) {
  const [blob, anns] = await Promise.all([store.blob(d.id), store.anns(d.id)]);
  await store.remove(d.id);
  evCiz();
  tost(`${adi(d.ad).slice(0, 40)} kaldırıldı${d.say ? ` (${d.say} işaretiyle)` : ""}`, { simge: "cop", eylem: "Geri al", yap: async () => {
    await store.putBlob(d.id, blob);
    if (anns) await store.putAnns(d.id, anns);
    await store.putDoc(d);
    evCiz();
  } });
}

/** Küçük canlı örnek: seç → sağ tık → Vurgula, seç → sağ tık → Altını çiz. */
function ornek() {
  const box = el("div.ornek", { "aria-hidden": "true" });
  const mn = (i) => `<div${i === 0 ? ' class="bas"' : ""}>${icon("fosfor", 18)}Vurgula</div><div${i === 1 ? ' class="bas"' : ""}>${icon("alt", 18)}Altını çiz</div><div>${icon("not", 18)}Not ekle</div>`;
  box.innerHTML = `<div class="kagit"><h3>Bugüne kadarki analiz</h3>En çok emeği matematiğe verdin.<br><span class="s1">Akşam 20.00–22.00 arası<i></i></span> en verimli<br>saatin. Zor konuyu buraya koy.<br>Geometride <span class="s2">üçgenler tekrar istiyor<i></i></span>,<br>12 günlük planında ilk sırada.<br>Deneme sonrası yanlışlarına bak.<br>Küçük adım, her gün.</div>
    <div class="mn">${mn(0)}</div><div class="mn iki">${mn(1)}</div>${IMLEC}`;
  if (!sakin()) requestAnimationFrame(() => yurut(box));
  return box;
}
/** İmleci örnekteki gerçek yerlere göre gezdirir. */
function yurut(box) {
  const im = box.querySelector(".im"), k = box.getBoundingClientRect();
  if (!k.width || !im) return;
  const r = (s) => box.querySelector(s).getBoundingClientRect(), nk = (x, y) => `translate(${(x - k.left).toFixed(1)}px,${(y - k.top).toFixed(1)}px)`;
  const a = r(".s1"), b = r(".s2");
  const [m1, m2] = [...box.querySelectorAll(".mn")];
  // Menü kutusu ölçekli başladığı için yerini offset ile al.
  const yer = (m, i) => { const d = m.children[i]; return [k.left + m.offsetLeft + d.offsetLeft + d.offsetWidth * 0.3, k.top + m.offsetTop + d.offsetTop + d.offsetHeight * 0.55]; };
  m1.style.left = a.right - k.left - a.width * 0.16 + "px"; m1.style.top = a.top - k.top + a.height * 0.72 + "px";
  m2.style.left = Math.min(b.right - k.left - b.width * 0.3, k.width * 0.55) + "px"; m2.style.top = b.top - k.top + b.height * 0.72 + "px";
  const c = nk(a.left, a.top + a.height * 0.5), d = nk(a.right - 2, a.top + a.height * 0.62), e = nk(...yer(m1, 0)), f = nk(b.left, b.top + b.height * 0.5), g = nk(b.right - 2, b.top + b.height * 0.62), h = nk(...yer(m2, 1));
  im.style.animation = "none";
  im.animate([
    { transform: c, offset: 0 }, { transform: c, offset: 0.05 }, { transform: d, offset: 0.14 }, { transform: d, offset: 0.2 }, { transform: e, offset: 0.26 }, { transform: e, offset: 0.33 },
    { transform: f, offset: 0.43 }, { transform: f, offset: 0.46 }, { transform: g, offset: 0.55 }, { transform: g, offset: 0.61 }, { transform: h, offset: 0.67 }, { transform: h, offset: 0.76 }, { transform: c, offset: 0.97 }, { transform: c, offset: 1 },
  ], { duration: 9000, iterations: Infinity, easing: "linear" });
}
addEventListener("resize", () => { const b = kok.querySelector(".ornek"); if (b && document.body.classList.contains("ev") && !sakin()) { b.querySelector(".im").getAnimations().forEach((a) => a.cancel()); yurut(b); } });
