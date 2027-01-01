// Açılır menü, küçük çubuk, pencere, ileti.
import { el, clamp } from "./util.js";
import { icon } from "./icons.js";

const layer = () => document.getElementById("katman");
let open = null; // {node, close, sticky}

/** Açık menüyü/çubuğu kapatır. */
export function kapat(kind) {
  if (!open || (kind && open.kind !== kind)) return;
  const o = open;
  open = null;
  o.node.remove();
  o.onclose?.();
}
export const acikMi = (kind) => !!open && (!kind || open.kind === kind);

document.addEventListener("pointerdown", (e) => { if (open && !open.node.contains(e.target)) kapat(); }, true);
window.addEventListener("blur", () => { if (open && open.kind === "menu") kapat(); });
window.addEventListener("resize", () => kapat());

/** Gerçek boy: açılış hareketi kutuyu küçük gösterirken getBoundingClientRect yanıltır. */
const olc = (n) => ({ width: n.offsetWidth, height: n.offsetHeight });

/** Kutuyu ekranda tutarak yerleştirir. */
function place(node, x, y) {
  const r = olc(node), W = innerWidth, H = innerHeight;
  const left = clamp(x, 8, Math.max(8, W - r.width - 8)), top = clamp(y, 8, Math.max(8, H - r.height - 8));
  node.style.left = left + "px";
  node.style.top = top + "px";
}

function show(node, kind, onclose) {
  kapat();
  layer().append(node);
  open = { node, kind, onclose };
  // Düğmeye basınca metin seçimi kaybolmasın.
  node.addEventListener("pointerdown", (e) => { if (!/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) e.preventDefault(); });
  node.addEventListener("mousedown", (e) => { if (!/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) e.preventDefault(); });
  node.addEventListener("contextmenu", (e) => e.preventDefault());
}

/** Renk noktaları. kind: 'hl' yuvarlak, 'ln' çizgi. */
export function renkler(list, RENK, kind, active, onpick, label) {
  return list.map((c) => el("button.ren" + (kind === "ln" ? ".cz" : "") + (c === active ? ".acik" : ""), {
    style: { "--r": RENK[c][kind] }, title: label(c), "aria-label": label(c), onclick: (e) => { e.stopPropagation(); onpick(c); },
  }, el("i")));
}

/**
 * Sağ tık menüsü. items: {simge, ad, tus, yap, iri, tehlike, sec} | 'cizgi' | DOM düğümü | null
 * yukari: y menünün alt kenarıdır (alttaki düğmelerden açılanlar).
 */
export function menu(x, y, items, { alinti, onclose, yukari } = {}) {
  const box = el("div.menu", { role: "menu" });
  if (alinti) box.append(el("div.alinti", {}, "“" + alinti + "”"));
  const rows = [];
  for (const it of items) {
    if (!it) continue;
    if (it === "cizgi") { box.append(el("hr")); continue; }
    if (it instanceof Node) { box.append(it); continue; }
    const b = el("button.mi" + (it.iri ? ".iri" : "") + (it.tehlike ? ".tehlike" : ""), {
      role: "menuitem", tabindex: "-1",
      onclick: () => { kapat(); it.yap(); },
      onpointerenter: () => focus(rows.indexOf(b)),
      html: icon(it.simge, 19),
    }, el("span", {}, it.ad), it.sec ? el("span.tik", { style: "flex:none", html: icon("tik", 17, 2.6) }) : it.tus ? el("kbd", {}, it.tus) : null);
    b.yap = it.yap;
    rows.push(b);
    box.append(b);
  }
  let cur = -1;
  function focus(i) {
    rows[cur]?.classList.remove("uzeri");
    cur = i;
    rows[cur]?.classList.add("uzeri");
    rows[cur]?.scrollIntoView({ block: "nearest" });
  }
  show(box, "menu", onclose);
  const r = olc(box);
  const left = x + r.width + 8 > innerWidth ? x - r.width : x;
  const top = yukari ? y - r.height : y + r.height + 8 > innerHeight ? Math.max(8, innerHeight - r.height - 8) : y;
  box.style.setProperty("--mx", left < x ? "100%" : "0");
  box.style.setProperty("--my", clamp(y - top, 0, r.height) + "px");
  place(box, left, top);
  open.keys = (e) => {
    if (e.key === "ArrowDown" || e.key === "ArrowUp") focus((cur + (e.key === "ArrowDown" ? 1 : rows.length - 1 + (cur < 0 ? 1 : 0))) % rows.length);
    else if (e.key === "Home") focus(0);
    else if (e.key === "End") focus(rows.length - 1);
    else if ((e.key === "Enter" || e.key === " ") && cur >= 0) rows[cur].click();
    else if (e.key === "Tab") { /* menü içinde kal */ }
    else return false;
    e.preventDefault();
    return true;
  };
  return box;
}
/** Açık menüye tuş ver; menü kullandıysa true. */
export const menuTusu = (e) => !!open?.keys?.(e);

/** Seçimin ya da işaretin üstünde duran küçük çubuk. r: ekran dikdörtgeni. */
export function mini(r, kids, { below, kind = "mini", onclose } = {}) {
  const box = el("div.mini", { role: "toolbar" }, kids);
  show(box, kind, onclose);
  const b = olc(box), mid = (r.left + r.right) / 2;
  const up = r.top - b.height - 10, down = r.bottom + 12;
  const y = (below && down + b.height < innerHeight - 8) || up < 66 ? Math.min(down, innerHeight - b.height - 8) : up;
  place(box, mid - b.width / 2, y);
  return box;
}

/** Serbest kutu (not kartı). */
export function kutu(r, node, { kind = "kutu", onclose } = {}) {
  show(node, kind, onclose);
  const b = olc(node);
  const right = r.right + 12 + b.width < innerWidth - 8;
  const y = right ? r.top - 8 : r.bottom + 12 + b.height < innerHeight - 8 ? r.bottom + 12 : r.top - b.height - 12;
  place(node, right ? r.right + 12 : (r.left + r.right) / 2 - b.width / 2, y);
  return node;
}

let tip = null;
export function ipucu(r, text) {
  tip?.remove();
  tip = null;
  if (!text) return;
  tip = el("div.ipucu", {}, text);
  layer().append(tip);
  const b = olc(tip);
  place(tip, (r.left + r.right) / 2 - b.width / 2, r.top - b.height - 10 > 64 ? r.top - b.height - 10 : r.bottom + 10);
}

/** Pencere. Dönüş: kapatma işlevi. */
let sonPencere = null;
/** Açık pencereyi ya da menüyü kapatır; bir şey kapandıysa true. */
export function pencereKapat() {
  if (pencereVar() && sonPencere) { sonPencere(); return true; }
  if (acikMi()) { kapat(); return true; }
  return false;
}
export function pencere({ baslik, alt, govde, dugmeler, genis, onclose }) {
  kapat();
  document.getElementById("tost").replaceChildren();
  const geri = document.activeElement;
  const box = el("div.pencere" + (genis ? ".genis" : ""), { role: "dialog", "aria-modal": "true", "aria-label": baslik });
  const perde = el("div.perde", { onpointerdown: (e) => { if (e.target === perde) bitir(); } }, box);
  function bitir(v) {
    if (!perde.isConnected) return;
    perde.remove();
    removeEventListener("keydown", tuslar, true);
    onclose?.(v);
    geri?.focus?.({ preventScroll: true });
  }
  function tuslar(e) {
    if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); bitir(); }
    else if (e.key === "Tab") {
      const f = [...box.querySelectorAll("button:not(:disabled), input, textarea, [tabindex='0']")];
      if (!f.length) return;
      const i = f.indexOf(document.activeElement);
      if (e.shiftKey && i <= 0) { e.preventDefault(); f[f.length - 1].focus(); }
      else if (!e.shiftKey && i === f.length - 1) { e.preventDefault(); f[0].focus(); }
    } else if (!/^(INPUT|TEXTAREA)$/.test(e.target.tagName) && e.key !== "Enter" && e.key !== " ") e.stopPropagation();
  }
  box.append(el("h2", {}, baslik));
  if (alt) box.append(el("p", {}, alt));
  if (govde) box.append(...[govde].flat());
  if (dugmeler) {
    box.append(el("div.dugmeler", {}, dugmeler.map((d) => el("button.dg" + (d.ana ? ".ana" : "") + (d.tehlike ? ".tehlike" : ""), {
      onclick: async () => { const r = d.yap ? await d.yap() : undefined; if (r !== false) bitir(r); }, html: d.simge ? icon(d.simge, 18) : undefined,
    }, el("span", {}, d.ad)))));
  }
  layer().append(perde);
  addEventListener("keydown", tuslar, true);
  (box.querySelector("[autofocus]") || box.querySelector(".dg.ana") || box.querySelector("button, input"))?.focus({ preventScroll: true });
  sonPencere = bitir;
  return bitir;
}
export const pencereVar = () => !!document.querySelector(".perde");

/** Alttan çıkan kısa ileti. */
export function tost(text, { eylem, yap, kotu, sure, simge } = {}) {
  const root = document.getElementById("tost");
  while (root.children.length > 1) root.firstChild.remove();
  const box = el("div" + (kotu ? ".kotu" : ""), { html: icon(simge || (kotu ? "uyari" : "tik"), 18, 2.4) }, el("span", {}, text));
  const son = () => { box.classList.add("git"); setTimeout(() => box.remove(), 220); };
  if (eylem) box.append(el("button", { onclick: () => { son(); yap(); } }, eylem));
  root.append(box);
  setTimeout(son, sure || (eylem ? 6000 : 2800));
  return box;
}
