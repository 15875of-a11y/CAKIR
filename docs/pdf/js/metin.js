// Metin seçimi: tarayıcının seçtiği yazıyı satır satır dörtgenlere çevirir ve imlecin altındaki
// kelimeyi, satırı, cümleyi bulur. Dörtgenler PDF koordinatında saklanır (yakınlıktan bağımsız).

const host = (node) => {
  const e = node.nodeType === 3 ? node.parentElement : node;
  return e && e.closest(".textLayer span:not(.highlight):not(.markedContent)");
};

function angleOf(span, layer) {
  const a = parseFloat(span.style.getPropertyValue("--rotate")) || 0;
  const main = parseFloat(layer.dataset.mainRotation) || 0;
  return ((Math.round((a + main) / 90) * 90) % 360 + 360) % 360;
}

// Yazının okuma yönüne göre eksen: u okuma yönü, v satırdan satıra.
const toUV = (a, r) => a === 90 ? [r.top, r.bottom, -r.right, -r.left]
  : a === 180 ? [-r.right, -r.left, -r.bottom, -r.top]
  : a === 270 ? [-r.bottom, -r.top, r.left, r.right]
  : [r.left, r.right, r.top, r.bottom];
const fromUV = (a, u, v) => (a === 90 ? [-v, u] : a === 180 ? [-u, -v] : a === 270 ? [v, -u] : [u, v]);

/** Düğümün [s,e) aralığı: {u0,u1,v0,v1,a,text}. Baştaki ve sondaki boşluk atılır. */
function piece(node, s, e, layer) {
  const str = node.data;
  while (s < e && /\s/.test(str[s])) s++;
  while (e > s && /\s/.test(str[e - 1])) e--;
  if (s >= e) return null;
  const span = host(node);
  if (!span) return null;
  const r = document.createRange();
  r.setStart(node, s);
  r.setEnd(node, e);
  const t = r.getBoundingClientRect();
  if (!(t.width > 0 || t.height > 0)) return null;
  const a = angleOf(span, layer), b = span.getBoundingClientRect();
  const along = toUV(a, t), box = toUV(a, b);
  return { a, u0: along[0], u1: along[1], v0: box[2], v1: box[3], text: str.slice(s, e), node, s, e };
}

function textNodes(layer, range) {
  const out = [];
  const w = document.createTreeWalker(layer, NodeFilter.SHOW_TEXT, {
    acceptNode: (n) => (n.data.trim() && (!range || range.intersectsNode(n)) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT),
  });
  while (w.nextNode()) out.push(w.currentNode);
  return out;
}

const overlap = (a, b) => Math.min(a.v1, b.v1) - Math.max(a.v0, b.v0);
const high = (x) => x.v1 - x.v0;

/** Parçaları satırlara toplar; araları uzak olan (tablo sütunu, ikinci sütun) ayrı kalır. */
function lines(pieces) {
  const out = [];
  const join = (L, p) => {
    if (L.a !== p.a) return false;
    const h = Math.min(high(L), high(p));
    if (overlap(L, p) < h * 0.5) return false;
    const gap = Math.max(p.u0 - L.u1, L.u0 - p.u1);
    if (gap > Math.max(high(L), high(p)) * 1.6) return false;
    L.u0 = Math.min(L.u0, p.u0); L.u1 = Math.max(L.u1, p.u1);
    L.v0 = Math.min(L.v0, p.v0); L.v1 = Math.max(L.v1, p.v1);
    return true;
  };
  for (const p of pieces) {
    const last = out[out.length - 1];
    if (last && join(last, p)) continue;
    out.push({ a: p.a, u0: p.u0, u1: p.u1, v0: p.v0, v1: p.v1 });
  }
  // Sırası karışık çizilmiş aynı satır parçaları
  for (let i = 0; i < out.length; i++) {
    for (let k = i + 1; k < out.length; k++) {
      if (join(out[i], out[k])) { out.splice(k, 1); k = i; }
    }
  }
  return out;
}

/** Parçaları okunur tek metne çevirir: satır sonu tiresini birleştirir. */
function textOf(pieces) {
  let s = "";
  pieces.forEach((p, i) => {
    const q = pieces[i - 1];
    if (q) {
      const same = q.a === p.a && overlap(q, p) > Math.min(high(q), high(p)) * 0.5;
      const gap = p.u0 - q.u1;
      if (same) { if (gap > high(p) * 0.12 || gap < -high(p)) s += " "; }
      else if (/[\p{L}]-$/u.test(s) && /^\p{Ll}/u.test(p.text)) s = s.slice(0, -1);
      else s += " ";
    }
    s += p.text;
  });
  return s.replace(/\u00ad/g, "").replace(/\s+/g, " ").normalize("NFC").trim();
}

function quads(view, pieces) {
  const box = view.div.getBoundingClientRect(), vp = view.viewport;
  const ox = box.left + view.div.clientLeft, oy = box.top + view.div.clientTop;
  const kx = vp.width / view.div.clientWidth, ky = vp.height / view.div.clientHeight;
  const r2 = (n) => Math.round(n * 100) / 100;
  return lines(pieces).map((L) => {
    const q = [];
    for (const [u, v] of [[L.u0, L.v0], [L.u1, L.v0], [L.u0, L.v1], [L.u1, L.v1]]) {
      const [x, y] = fromUV(L.a, u, v);
      q.push(...vp.convertToPdfPoint((x - ox) * kx, (y - oy) * ky).map(r2));
    }
    return q;
  });
}

const layerOf = (view) => view.textLayer?.div || null;

/**
 * Şu anki seçim: {parts: [{p, q, s}], text, rects: [ekran dikdörtgenleri]} ya da null.
 * views: görünür/çizilmiş sayfalar (PDFPageView).
 */
export function readSelection(views) {
  const sel = document.getSelection();
  if (!sel || sel.isCollapsed || !sel.rangeCount) return null;
  const parts = [], rects = [];
  for (const view of views) {
    const layer = layerOf(view);
    if (!layer) continue;
    const pieces = [];
    for (let i = 0; i < sel.rangeCount; i++) {
      const range = sel.getRangeAt(i);
      if (!range.intersectsNode(layer)) continue;
      for (const n of textNodes(layer, range)) {
        const s = n === range.startContainer ? range.startOffset : 0;
        const e = n === range.endContainer ? range.endOffset : n.data.length;
        const p = piece(n, s, e, layer);
        if (p) pieces.push(p);
      }
    }
    if (!pieces.length) continue;
    for (const L of lines(pieces)) {
      const [x0, y0] = fromUV(L.a, L.u0, L.v0), [x1, y1] = fromUV(L.a, L.u1, L.v1);
      rects.push({ left: Math.min(x0, x1), right: Math.max(x0, x1), top: Math.min(y0, y1), bottom: Math.max(y0, y1) });
    }
    parts.push({ p: view.id - 1, q: quads(view, pieces), s: textOf(pieces) });
  }
  return parts.length ? { parts, rects, text: parts.map((x) => x.s).join(" ") } : null;
}

function caret(x, y) {
  if (document.caretPositionFromPoint) {
    const c = document.caretPositionFromPoint(x, y);
    if (c) return { node: c.offsetNode, offset: c.offset };
  }
  if (document.caretRangeFromPoint) {
    const r = document.caretRangeFromPoint(x, y);
    if (r) return { node: r.startContainer, offset: r.startOffset };
  }
  return null;
}

const KISALT = /(?:^|[\s(])(?:dr|prof|doç|vb|vs|vd|örn|bkz|yy|no|sf|s|mad|cad|sok|apt|av|st|ort|max|min|dk|sn)$/iu;
const MADDE = /^(?:[•●▪■◦–—✓✔✗→*]|\d{1,2}[.)]\s|[a-zçğıöşü][)]\s)/iu;

/**
 * İmlecin altındaki yazı: {kelime, satir, cumle} her biri {q, s}; yazı yoksa null.
 */
export function textAt(view, x, y) {
  const layer = layerOf(view);
  if (!layer) return null;
  const c = caret(x, y);
  if (!c || c.node.nodeType !== 3 || !layer.contains(c.node)) return null;
  const span = host(c.node), sb = span && span.getBoundingClientRect();
  if (!sb || x < sb.left - 5 || x > sb.right + 5 || y < sb.top - 5 || y > sb.bottom + 5) return null;

  const all = textNodes(layer).map((n) => piece(n, 0, n.data.length, layer)).filter(Boolean);
  const at = all.findIndex((p) => p.node === c.node);
  if (at < 0) return null;
  const me = all[at];
  // Aynı paragraf: satır aralığı ve yazı boyu uyan komşular.
  const near = (a, b) => {
    if (a.a !== b.a) return false;
    const h = Math.max(high(a), high(b)), m = Math.min(high(a), high(b));
    if (overlap(a, b) > m * 0.5) return b.u0 - a.u1 < h * 1.6 && b.u0 - a.u1 > -h; // aynı satır
    const gap = b.v0 - a.v1;
    return h / m < 1.25 && gap < h * 0.95 && gap > -h * 0.6 && !MADDE.test(b.text);
  };
  let i0 = at, i1 = at;
  while (i0 > 0 && near(all[i0 - 1], all[i0]) && !(MADDE.test(all[i0].text) && !sameLine(all[i0 - 1], all[i0]))) i0--;
  while (i1 < all.length - 1 && near(all[i1], all[i1 + 1])) i1++;

  // Paragrafı tek yazı yap, her harfin hangi parçada olduğunu tut.
  let str = "", pos = 0;
  const map = [];
  for (let i = i0; i <= i1; i++) {
    const p = all[i], q = i > i0 ? all[i - 1] : null;
    if (q && (!sameLine(q, p) || p.u0 - q.u1 > high(p) * 0.12)) { str += " "; map.push(null); }
    if (i === at) pos = str.length + Math.min(Math.max(0, c.offset - p.s), p.text.length - 1);
    for (let k = 0; k < p.text.length; k++) map.push([p, p.s + k]);
    str += p.text;
  }
  const cut = (a, b) => {
    const ps = [];
    for (let i = a; i < b; i++) {
      const m = map[i];
      if (!m) continue;
      const last = ps[ps.length - 1];
      if (last && last.p === m[0] && last.e === m[1]) last.e++;
      else ps.push({ p: m[0], s: m[1], e: m[1] + 1 });
    }
    const pieces = ps.map((x) => piece(x.p.node, x.s, x.e, layer)).filter(Boolean);
    return pieces.length ? { q: quads(view, pieces), s: textOf(pieces) } : null;
  };

  const W = /[\p{L}\p{N}'’]/u;
  let a = pos, b = pos;
  if (W.test(str[pos] || "")) {
    while (a > 0 && W.test(str[a - 1])) a--;
    while (b < str.length && W.test(str[b])) b++;
  } else b = Math.min(str.length, pos + 1);
  const kelime = cut(a, b);

  const row = all.slice(i0, i1 + 1).filter((p) => sameLine(p, me));
  const satir = { q: quads(view, row), s: textOf(row) };

  const ends = [];
  const re = /([.!?…]+["'”’)\]]*)(\s+)(?=["'“‘(]?[\p{Lu}\d•])/gu;
  for (let m; (m = re.exec(str));) {
    const before = str.slice(0, m.index);
    if (m[1] === "." && (/(?:^|\s)\d{1,3}$/.test(before) || KISALT.test(before) || /(?:^|\s)\p{Lu}$/u.test(before))) continue;
    ends.push(m.index + m[1].length);
  }
  const from = Math.max(0, ...ends.filter((e) => e <= pos)), to = Math.min(str.length, ...ends.filter((e) => e > pos));
  return { kelime, satir, cumle: cut(from, to) };
}
const sameLine = (a, b) => a.a === b.a && overlap(a, b) > Math.min(high(a), high(b)) * 0.5;
