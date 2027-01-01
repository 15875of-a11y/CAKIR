// Sayfa üstündeki işaret katmanı: fosforlular çarpma ile boyanır (yazı okunur kalır),
// çizgiler ve notlar onun üstünde durur. Sayfa yeniden çizilince katman kendiliğinden geri takılır.
import { shapes, svgPath, bounds, renkOf, TUR, RENK, hit, area } from "./draw.js";
import { icon } from "./icons.js";
import { el } from "./util.js";

const NS = "http://www.w3.org/2000/svg";
const svg = (cls) => { const s = document.createElementNS(NS, "svg"); s.setAttribute("class", "mk " + cls); s.setAttribute("preserveAspectRatio", "none"); return s; };

/** İşaretleri iki SVG'ye yazar (ekran katmanı ve küçük sayfa resimleri kullanır). */
export function fill(hl, ln, marks, vp, fresh) {
  const at = (x, y) => vp.convertToViewportPoint(x, y);
  let a = "", b = "";
  for (const m of marks) {
    if (m.t === "note") continue;
    const color = renkOf(m), isNew = fresh && fresh.has(m.id);
    let g = `<g data-id="${m.id}" data-t="${m.t}">`;
    shapes(m).forEach((s, i) => {
      const d = svgPath(s.d, at), c = isNew ? ` class="yeni" style="animation-delay:${i * 90}ms"` : "";
      g += s.fill
        ? `<path d="${d}" fill="${color}"${m.t === "box" ? ` stroke="${RENK[m.c].ln}" stroke-opacity=".55" stroke-width="1"` : ""}${c}/>`
        : `<path d="${d}" fill="none" stroke="${color}" stroke-width="${s.w.toFixed(2)}" stroke-linecap="round" stroke-linejoin="round"${isNew && m.t !== "ink" ? ' pathLength="1"' + c : ""}/>`;
    });
    g += "</g>";
    if (TUR[m.t].boya || m.hi) a += g; else b += g;
  }
  hl.innerHTML = a;
  ln.innerHTML = b;
  for (const s of [hl, ln]) s.setAttribute("viewBox", `0 0 ${vp.width} ${vp.height}`);
}

export class Katman {
  /** viewer: PDFViewer, of(p): o sayfanın işaretleri, on: {note(id, düğme)} */
  constructor(viewer, of, on) {
    this.viewer = viewer;
    this.of = of;
    this.on = on;
    this.pages = new Map();
    this.sel = null;
    this.open = new Set(); // "kendini dene"de açılanlar
  }

  reset() {
    for (const o of this.pages.values()) { o.mo.disconnect(); o.nodes.forEach((n) => n.remove()); }
    this.pages.clear();
    this.sel = null;
    this.open.clear();
  }

  /** Sayfada katman yoksa kurar. */
  ensure(p) {
    const view = this.viewer.getPageView(p);
    if (!view || !view.pdfPage) return null;
    let o = this.pages.get(p);
    if (o && o.div !== view.div) { o.mo.disconnect(); o = null; }
    if (!o) {
      const hl = svg("mk-hl"), ln = svg("mk-ln"), ui = el("div.mk.mk-ui");
      o = { div: view.div, hl, ln, ui, nodes: [hl, ln, ui] };
      // pdf.js sayfayı yenilerken tanımadığı düğümleri siler: aynı anda geri tak.
      o.mo = new MutationObserver(() => {
        if (o.nodes.some((n) => n.parentNode !== view.div) && view.div.querySelector(".canvasWrapper")) view.div.append(...o.nodes);
      });
      o.mo.observe(view.div, { childList: true });
      view.div.append(...o.nodes);
      this.pages.set(p, o);
    } else if (o.nodes.some((n) => n.parentNode !== view.div)) view.div.append(...o.nodes);
    return o;
  }

  vp(p) {
    const view = this.viewer.getPageView(p);
    return view ? view.viewport.clone({ scale: 1 }) : null;
  }

  /** p sayfasını yeniden çizer; fresh: yeni eklenen işaretlerin kimlikleri (boyanma hareketi). */
  paint(p, fresh) {
    const list = this.of(p);
    if (!list.length && !this.pages.has(p)) return;
    const o = this.ensure(p);
    if (!o) return;
    const vp = this.vp(p);
    fill(o.hl, o.ln, list, vp, fresh);
    for (const id of this.open) o.hl.querySelector(`g[data-id="${id}"]`)?.classList.add("acik");
    o.ui.textContent = "";
    for (const m of list) {
      const note = m.t === "note";
      if (!note && !m.n) continue;
      let x, y;
      if (note) [x, y] = vp.convertToViewportPoint(...m.at);
      else { const c = this.corner(m, vp); x = c[0]; y = c[1]; }
      const b = el("button" + (note ? ".nb" : ".nb.kucuk") + (fresh?.has(m.id) ? ".yeni" : ""), {
        style: { left: (x / vp.width) * 100 + "%", top: (y / vp.height) * 100 + "%", "--r": RENK[m.c].hl },
        "aria-label": "Not: " + (m.n || "boş"), data: { id: m.id }, html: icon("yorum", note ? 15 : 11, 2.3),
        onclick: (e) => { e.stopPropagation(); this.on.note(m.id, b); },
      });
      o.ui.append(b);
    }
    this.frame(p, o, vp);
  }

  /** İşaretin son satırının sağ üst köşesi (not rozetinin yeri). */
  corner(m, vp) {
    if (m.q) {
      const q = m.q[m.q.length - 1], a = [0, 2, 4, 6].map((i) => vp.convertToViewportPoint(q[i], q[i + 1]));
      return [Math.max(...a.map((v) => v[0])), Math.min(...a.map((v) => v[1]))];
    }
    const b = bounds(m), a = [vp.convertToViewportPoint(b[0], b[1]), vp.convertToViewportPoint(b[2], b[3])];
    return [Math.max(a[0][0], a[1][0]), Math.min(a[0][1], a[1][1])];
  }

  frame(p, o = this.pages.get(p), vp = this.vp(p)) {
    if (!o) return;
    o.ui.querySelectorAll(".cerceve").forEach((n) => n.remove());
    if (!this.sel) return;
    for (const m of this.of(p)) {
      if (m.id !== this.sel && !(m.g && m.g === this.selG)) continue;
      if (m.t === "note") continue;
      const list = m.q ? m.q.map((q) => ({ q: [q] })) : [m];
      for (const x of list) {
        const b = bounds(x), pad = m.pts ? m.w / 2 + 3 : 2.5;
        const c = [vp.convertToViewportPoint(b[0] - pad, b[1] - pad), vp.convertToViewportPoint(b[2] + pad, b[3] + pad)];
        const l = Math.min(c[0][0], c[1][0]), t = Math.min(c[0][1], c[1][1]), w = Math.abs(c[0][0] - c[1][0]), h = Math.abs(c[0][1] - c[1][1]);
        o.ui.append(el("div.cerceve", { style: `left:${(l / vp.width) * 100}%;top:${(t / vp.height) * 100}%;width:${(w / vp.width) * 100}%;height:${(h / vp.height) * 100}%` }));
      }
    }
  }

  /** Seçili işaret (kesik çerçeve). */
  select(m) {
    const old = [...this.pages.keys()];
    this.sel = m ? m.id : null;
    this.selG = m ? m.g : null;
    for (const p of old) this.frame(p);
  }

  flash(id) {
    for (const o of this.pages.values()) {
      for (const g of o.nodes.flatMap((n) => [...n.querySelectorAll(`g[data-id="${id}"]`)])) {
        g.classList.remove("parla");
        g.getBoundingClientRect();
        g.classList.add("parla");
      }
      const b = o.ui.querySelector(`.nb[data-id="${id}"]`);
      if (b) { b.classList.remove("yeni"); b.getBoundingClientRect(); b.classList.add("yeni"); }
    }
  }

  /** Ekran noktası → {p, x, y (PDF), view, k (ölçek)}; sayfa dışındaysa null. */
  locate(cx, cy, loose) {
    for (let p = 0; p < this.viewer.pagesCount; p++) {
      const view = this.viewer.getPageView(p), d = view.div;
      const r = d.getBoundingClientRect();
      if (r.bottom < cy - 4 || r.top > cy + 4) continue;
      const tol = loose ? 1e4 : 0;
      if (cx < r.left - tol || cx > r.right + tol || cy < r.top || cy > r.bottom) continue;
      const vp = view.viewport, kx = vp.width / r.width;
      const [x, y] = vp.convertToPdfPoint((cx - r.left) * kx, (cy - r.top) * kx);
      return { p, x, y, view, k: vp.scale / kx };
    }
    return null;
  }

  /** İmlecin altındaki işaret (küçük olan önce). */
  at(cx, cy, tolPx = 4) {
    const l = this.locate(cx, cy);
    if (!l) return null;
    const tol = tolPx / l.k;
    const all = this.of(l.p).filter((m) => hit(m, l.x, l.y, tol));
    all.sort((a, b) => area(a) - area(b));
    return all[0] || null;
  }

  /** İşaretin ekrandaki dikdörtgeni. */
  rect(m) {
    const view = this.viewer.getPageView(m.p);
    if (!view?.pdfPage) return null;
    const r = view.div.getBoundingClientRect(), vp = view.viewport, k = r.width / vp.width, b = bounds(m);
    const c = [vp.convertToViewportPoint(b[0], b[1]), vp.convertToViewportPoint(b[2], b[3])];
    const pad = m.t === "note" ? 12 : 0;
    return {
      left: r.left + Math.min(c[0][0], c[1][0]) * k - pad, right: r.left + Math.max(c[0][0], c[1][0]) * k + pad,
      top: r.top + Math.min(c[0][1], c[1][1]) * k - pad, bottom: r.top + Math.max(c[0][1], c[1][1]) * k + pad,
    };
  }
}
