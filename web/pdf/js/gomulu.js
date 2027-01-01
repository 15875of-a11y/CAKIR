// ÇAKIR'ın içinde tam ekran bir bölüm olarak mı, kendi sayfasında mı çalışıyor?
// İçerideyse dosya doğrudan ÇAKIR'dan gelir, "geri" ÇAKIR'a döner.
let ust = null;
try { if (parent !== window && parent.cakirPdf?.al) ust = parent.cakirPdf; } catch {}
export const gomulu = !!ust;

/** ÇAKIR uygulamasının adresi: yayında /CAKIR/pdf/ → /CAKIR/cakir/, bilgisayarda denerken /pdf/ → /. */
const CAKIR = (location.pathname.match(/\/cakir(?=\/)/gi) || []).length === 1 ? "../cakir/" : "../";

/** ÇAKIR'ın verdiği dosya: {blob, name} | {key} | null */
export const cakirdanAl = () => ust?.al() || null;
export const cakiraDon = () => { if (ust) ust.close(); else location.href = CAKIR; };

// Çentikli ekranda boşluk ölçüsü çerçevenin içine gelmez; ÇAKIR'ın sayfasından alınır.
if (gomulu) {
  const olc = () => {
    const d = parent.document.createElement("div");
    d.style.cssText = "position:fixed;visibility:hidden;padding:env(safe-area-inset-top,0px) 0 env(safe-area-inset-bottom,0px)";
    parent.document.documentElement.append(d);
    const c = parent.getComputedStyle(d), k = document.documentElement.style;
    k.setProperty("--sat", c.paddingTop);
    k.setProperty("--sab", c.paddingBottom);
    d.remove();
  };
  olc();
  addEventListener("resize", olc);
  document.documentElement.classList.add("gomulu");
}
