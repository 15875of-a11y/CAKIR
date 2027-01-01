// İşaretli PDF: işaretler gerçek PDF notu olarak yazılır (Acrobat, Önizleme, Chrome, GoodNotes görür).
// Dosyanın içine işaretlerin kendisi de konur: dosya ÇAKIR PDF'te yeniden açılınca düzenlenebilir.
import { shapes, bounds, renkOf, RENK, TUR, FOSFOR, CIZGI } from "./draw.js";
import { script } from "./util.js";

const HERE = new URL("../", import.meta.url).href;
const KEY = "CakirIsaret", PAGE = "CakirOzet";

let libs = null;
async function lib() {
  libs ||= script(HERE + "vendor/pdf-lib-2.11.1/pdf-lib.min.js");
  try { await libs; } catch (e) { libs = null; throw e; }
  return window.PDFLib;
}
let kits = null;
async function fontkit() {
  kits ||= script(HERE + "vendor/fontkit-2.0.12/fontkit.umd.min.js");
  try { await kits; } catch (e) { kits = null; throw e; }
  return window.fontkit;
}

const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.substr(i, 2), 16) / 255);
const n2 = (v) => +v.toFixed(3);

function ops(cmds) {
  const O = { M: "m", L: "l", C: "c" };
  return cmds.map((c) => (c[0] === "Z" ? "h" : c.slice(1).map(n2).join(" ") + " " + O[c[0]])).join("\n");
}

/** Görünüm akışı: {icerik, kutu:[x0,y0,x1,y1], carp} */
function look(m) {
  const col = rgb(renkOf(m)).map(n2).join(" "), mul = !!(TUR[m.t].boya || m.hi);
  const s = [];
  let pad = 1;
  if (mul) s.push("/G gs");
  if (m.t === "note") {
    const [x, y] = m.at, r = 10;
    const X = (v) => n2(x - r + (v / 24) * r * 2), Y = (v) => n2(y + r - (v / 24) * r * 2);
    s.push(`${rgb(RENK[m.c].hl).map(n2).join(" ")} rg 0.12 0.14 0.2 RG 0.9 w 1 j 1 J`);
    s.push(`${X(3)} ${Y(5)} m ${X(3)} ${Y(3.2)} ${X(3.2)} ${Y(3)} ${X(5)} ${Y(3)} c ${X(19)} ${Y(3)} l ${X(20.8)} ${Y(3)} ${X(21)} ${Y(3.2)} ${X(21)} ${Y(5)} c ${X(21)} ${Y(15)} l ${X(21)} ${Y(16.8)} ${X(20.8)} ${Y(17)} ${X(19)} ${Y(17)} c ${X(8)} ${Y(17)} l ${X(3)} ${Y(21.5)} l h B`);
    s.push(`${X(7.5)} ${Y(8)} m ${X(16.5)} ${Y(8)} l ${X(7.5)} ${Y(12)} m ${X(13)} ${Y(12)} l S`);
    return { icerik: s.join("\n"), kutu: [x - r - 1, y - r - 1, x + r + 1, y + r + 1], carp: false };
  }
  for (const p of shapes(m)) {
    if (p.fill) {
      s.push(`${col} rg`, ops(p.d), "f");
      if (m.t === "box") s.push(`${rgb(RENK[m.c].ln).map(n2).join(" ")} RG 0.8 w`, ops(p.d), "S");
    } else {
      pad = Math.max(pad, p.w / 2 + 1);
      s.push(`${col} RG ${n2(p.w)} w 1 J 1 j`, ops(p.d), "S");
    }
  }
  const b = bounds(m), h = m.q ? Math.max(...m.q.map((q) => Math.hypot(q[4] - q[0], q[5] - q[1]))) : 0;
  pad += h * 0.16;
  return { icerik: s.join("\n"), kutu: [b[0] - pad, b[1] - pad, b[2] + pad, b[3] + pad], carp: mul };
}

const SUB = { hl: "Highlight", ul: "Underline", st: "StrikeOut", sq: "Squiggly", ink: "Ink", box: "Square", note: "Text" };

/**
 * İşaretli PDF'i üretir.
 * marks: işaretler · ozet: sona "İşaretlerim" sayfası · duz: sayfaya göm (her yerde görünür, silinemez)
 */
export async function isaretliPdf(bytes, marks, { ozet, duz, sifre, ad, id, etiket, adim } = {}) {
  const L = await lib();
  const { PDFDocument, PDFName, PDFString, PDFHexString, PDFNumber } = L;
  const doc = await PDFDocument.load(bytes, { password: sifre || "", updateMetadata: false, throwOnInvalidObject: false });
  const ctx = doc.context, pages = doc.getPages(), N = (v) => PDFName.of(v);
  const when = PDFString.fromDate(new Date());
  const list = marks.filter((m) => m.p < pages.length).sort((a, b) => a.p - b.p || (TUR[b.t].boya ? 1 : 0) - (TUR[a.t].boya ? 1 : 0) || a.z - b.z);
  adim?.(0.25);

  for (const m of list) {
    const page = pages[m.p], g = look(m), rot = ((page.getRotation().angle % 360) + 360) % 360;
    const k = g.kutu.map(n2);
    const form = {
      Type: "XObject", Subtype: "Form", FormType: 1, BBox: k,
      Resources: g.carp ? { ExtGState: { G: { Type: "ExtGState", BM: "Multiply", ca: 1, CA: 1 } } } : {},
    };
    if (m.t === "note" && rot) {
      const a = (rot * Math.PI) / 180, c = Math.round(Math.cos(a)), s = Math.round(Math.sin(a));
      form.Matrix = [c, s, -s, c, 0, 0];
    }
    const ap = ctx.register(ctx.flateStream(g.icerik, form));
    if (duz) {
      const name = page.node.newXObject("Ck", ap);
      page.pushOperators(L.pushGraphicsState(), ...(form.Matrix ? [L.concatTransformationMatrix(...turn(form.Matrix, k))] : []), L.drawObject(name), L.popGraphicsState());
      continue;
    }
    const d = {
      Type: "Annot", Subtype: SUB[m.t], Rect: k, F: 4, C: rgb(renkOf(m)).map(n2), CA: 1, P: page.ref,
      NM: PDFString.of("cakir-" + m.id), T: PDFHexString.fromText("ÇAKIR"), M: when, CreationDate: PDFString.fromDate(new Date(m.z || Date.now())),
      AP: { N: ap }, Border: [0, 0, 0],
    };
    if (m.n) d.Contents = PDFHexString.fromText(m.n);
    if (m.q) d.QuadPoints = m.q.flat().map(n2);
    if (m.t === "ink") { d.InkList = m.pts.map((s) => s.flat().map(n2)); d.BS = { W: n2(m.w), S: "S" }; }
    if (m.t === "box") { d.IC = rgb(renkOf(m)).map(n2); d.BS = { W: 1, S: "S" }; }
    if (m.t === "note") { d.Name = "Comment"; d.Open = false; }
    if (m.c && !duz) d.Subj = PDFHexString.fromText(TUR[m.t].ad);
    page.node.addAnnot(ctx.register(ctx.obj(d)));
  }
  adim?.(0.55);

  if (ozet && list.length) await summary(L, doc, list, { ad, etiket, N });
  adim?.(0.8);

  if (!duz) {
    const json = JSON.stringify({ v: 1, id, ad, etiket: etiket || {}, marks });
    doc.catalog.set(N(KEY), ctx.register(ctx.flateStream(new TextEncoder().encode(json), { Type: KEY })));
  }
  const out = await doc.save({ useObjectStreams: false, addDefaultPage: false, updateFieldAppearances: false });
  adim?.(1);
  return out;
}

// Gömülü notta simgeyi sayfa yönüne göre çevirmek için: kutunun ortası etrafında dönüş.
function turn([c, s, t, u], k) {
  const x = (k[0] + k[2]) / 2, y = (k[1] + k[3]) / 2;
  // Form kendi Matrix'ini zaten uygular; burada yalnızca yerine geri taşınır.
  return [1, 0, 0, 1, x - (c * x + t * y), y - (s * x + u * y)];
}

/** Dosya ÇAKIR PDF'te kaydedilmiş mi? (hızlı bakış) */
export function bizden(bytes) {
  const k = [...("/" + KEY)].map((c) => c.charCodeAt(0));
  for (let i = bytes.indexOf(k[0]); i >= 0 && i < bytes.length; i = bytes.indexOf(k[0], i + 1)) {
    let j = 1;
    while (j < k.length && bytes[i + j] === k[j]) j++;
    if (j === k.length) return true;
  }
  return false;
}

/** ÇAKIR PDF'te kaydedilmiş dosyayı temiz PDF + düzenlenebilir işaretlere ayırır. */
export async function ayikla(bytes, sifre) {
  const L = await lib();
  const { PDFDocument, PDFName, PDFDict, PDFRawStream, decodePDFRawStream } = L;
  const doc = await PDFDocument.load(bytes, { password: sifre || "", updateMetadata: false, throwOnInvalidObject: false });
  const ctx = doc.context, N = (v) => PDFName.of(v);
  const st = ctx.lookup(doc.catalog.get(N(KEY)));
  if (!(st instanceof PDFRawStream)) return null;
  const data = JSON.parse(new TextDecoder().decode(decodePDFRawStream(st).decode()));
  if (!data || !Array.isArray(data.marks)) return null;
  const pages = doc.getPages();
  for (let i = pages.length - 1; i >= 0; i--) if (pages[i].node.get(N(PAGE))) doc.removePage(i);
  for (const p of doc.getPages()) {
    const an = p.node.Annots();
    if (!an) continue;
    for (let i = an.size() - 1; i >= 0; i--) {
      const a = an.lookup(i);
      if (!(a instanceof PDFDict)) continue;
      const nm = a.lookup(N("NM"));
      if (nm && nm.decodeText && nm.decodeText().startsWith("cakir-")) an.remove(i);
    }
    if (!an.size()) p.node.delete(N("Annots"));
  }
  doc.catalog.delete(N(KEY));
  const out = await doc.save({ useObjectStreams: false, addDefaultPage: false, updateFieldAppearances: false });
  return { bytes: out, ...data };
}

// ---------------------------------------------------------------- "İşaretlerim" sayfası

async function summary(L, doc, marks, { ad, etiket, N }) {
  const kit = await fontkit();
  doc.registerFontkit(kit);
  const get = async (p) => new Uint8Array(await (await fetch(HERE + p)).arrayBuffer());
  const F = {};
  for (const [k, w] of [["n", 500], ["b", 700], ["x", 800]]) F[k] = await doc.embedFont(await get(`fonts/Jakarta-${w}.ttf`), { subset: true });
  const own = new Set(F.n.getCharacterSet());
  let extra = null; // Jakarta'da olmayan simgeler (√, ∫, α…) için
  const clean = (s) => s.replace(/[\u0000-\u001f\u200b-\u200f\u2028-\u202f\ufeff]/g, " ").replace(/\s+/g, " ").trim();
  const need = marks.some((m) => [...clean((m.s || "") + (m.n || "") + (ad || ""))].some((c) => !own.has(c.codePointAt(0))));
  let more = new Set();
  if (need) {
    extra = await doc.embedFont(await get("vendor/pdfjs-6.5.438/standard_fonts/LiberationSans-Regular.ttf"), { subset: true });
    more = new Set(extra.getCharacterSet());
  }
  const { rgb: col } = L;
  const C = { ink: col(0.055, 0.07, 0.133), muted: col(0.39, 0.42, 0.51), line: col(0.88, 0.9, 0.94), soft: col(0.955, 0.965, 0.985), acc: col(0.145, 0.388, 0.922) };
  const hex = (h) => col(...rgb(h));

  // Yazıyı yazı tipine göre parçalara böl.
  const runs = (s, f) => {
    const out = [];
    for (const ch of s) {
      const c = ch.codePointAt(0), t = own.has(c) ? f : extra && more.has(c) ? extra : null;
      if (!t) continue;
      const last = out[out.length - 1];
      if (last && last.f === t) last.s += ch;
      else out.push({ f: t, s: ch });
    }
    return out;
  };
  const width = (s, f, z) => runs(s, f).reduce((a, r) => a + r.f.widthOfTextAtSize(r.s, z), 0);
  const wrap = (s, f, z, w, max) => {
    const lines = [];
    for (const par of s.split("\n")) {
      let cur = "";
      for (let word of clean(par).split(" ")) {
        while (width(word, f, z) > w) { // tek başına sığmayan uzun kelime
          let k = word.length - 1;
          while (k > 1 && width(word.slice(0, k), f, z) > w) k--;
          if (cur) { lines.push(cur); cur = ""; }
          lines.push(word.slice(0, k));
          word = word.slice(k);
        }
        const t = cur ? cur + " " + word : word;
        if (width(t, f, z) <= w) cur = t;
        else { lines.push(cur); cur = word; }
      }
      lines.push(cur);
    }
    if (max && lines.length > max) {
      lines.length = max;
      let l = lines[max - 1];
      while (l && width(l + "…", f, z) > w) l = l.slice(0, -1);
      lines[max - 1] = l.trimEnd() + "…";
    }
    return lines;
  };

  const W = 595.28, H = 841.89, M = 48, pages = doc.getPages();
  let page = null, y = 0, count = 0;
  const text = (s, x, yy, f, z, c) => {
    for (const r of runs(s, f)) {
      page.drawText(r.s, { x, y: yy, size: z, font: r.f, color: c });
      x += r.f.widthOfTextAtSize(r.s, z);
    }
    return x;
  };
  const label = (c) => (FOSFOR.includes(c) ? etiket?.[c] || RENK[c].etiket : RENK[c].ad);
  const fresh = () => {
    page = doc.addPage([W, H]);
    page.node.set(N(PAGE), L.PDFBool.True);
    count++;
    if (count === 1) {
      page.drawRectangle({ x: 0, y: H - 126, width: W, height: 126, color: col(0.04, 0.07, 0.16) });
      page.drawRectangle({ x: 0, y: H - 129, width: W, height: 3, color: hex("#FFEE43") });
      text("ÇAKIR PDF", M, H - 44, F.x, 10.5, hex("#98E1FF"));
      text("İşaretlerim", M, H - 76, F.x, 27, col(1, 1, 1));
      const sub = wrap(ad || "", F.n, 11, W - 2 * M, 1)[0] || "";
      text(sub, M, H - 98, F.n, 11, col(0.78, 0.83, 0.93));
      y = H - 154;
      // Renklerin anlamı ve sayısı
      let x = M;
      for (const c of [...new Set([...FOSFOR, ...CIZGI])]) {
        const k = marks.filter((m) => m.c === c).length;
        if (!k) continue;
        const t = `${label(c)} · ${k}`, w = width(t, F.b, 9.5) + 32;
        if (x + w > W - M) { x = M; y -= 26; }
        page.drawRectangle({ x, y: y - 6, width: w, height: 20, color: C.soft, borderColor: C.line, borderWidth: 0.7 });
        page.drawRectangle({ x: x + 7, y: y - 1, width: 10, height: 10, color: hex(RENK[c].hl), borderColor: hex(RENK[c].ln), borderWidth: 0.5 });
        text(t, x + 23, y + 0.6, F.b, 9.5, C.ink);
        x += w + 7;
      }
      y -= 34;
    } else y = H - 56;
  };
  const goTo = (rect, target) => page.node.addAnnot(doc.context.register(doc.context.obj({
    Type: "Annot", Subtype: "Link", Rect: rect, Border: [0, 0, 0], Dest: [target.ref, "XYZ", null, null, null],
  })));

  fresh();
  // Aynı seçimin iki sayfaya taşan parçaları tek satır olsun.
  const seen = new Set(), rows = [];
  for (const m of [...marks].sort((a, b) => a.p - b.p || top(b) - top(a))) {
    if (m.g) { if (seen.has(m.g)) continue; seen.add(m.g); }
    const parts = m.g ? marks.filter((x) => x.g === m.g).sort((a, b) => a.p - b.p) : [m];
    rows.push({ m, s: parts.map((x) => x.s || "").join(" ").trim(), n: parts.map((x) => x.n).find(Boolean) || "" });
  }
  let last = -1;
  const baslik = (p, devam) => {
    const end = text(`Sayfa ${p + 1}`, M, y - 11, F.x, 13, C.acc);
    goTo([M - 2, y - 15, end + 2, y + 3], pages[p]);
    const x = devam ? text("devamı", end + 7, y - 11, F.n, 9.5, C.muted) : end;
    page.drawLine({ start: { x: x + 10, y: y - 7 }, end: { x: W - M, y: y - 7 }, thickness: 0.8, color: C.line });
    y -= 34;
  };
  for (const { m, s, n } of rows) {
    const bw = W - 2 * M - 16, yeni = m.p !== last;
    const body = s ? wrap(s, F.n, 11, bw, 7) : [{ ink: "Kalemle çizim", box: "İşaretli alan", note: "Sayfaya not" }[m.t] || TUR[m.t].ad];
    const note = n ? wrap(n, F.b, 10.5, bw - 26, 12) : [], nh = note.length ? note.length * 15 + 13 : 0;
    const h = body.length * 16 + (nh ? nh + 5 : 0);
    if (y - h - (yeni ? 34 : 0) < 54) { fresh(); if (!yeni) baslik(m.p, true); }
    if (yeni) { baslik(m.p); last = m.p; }
    page.drawRectangle({ x: M, y: y - h + 1, width: 4, height: h + 1, color: hex(TUR[m.t].boya || m.hi || m.t === "note" ? RENK[m.c].hl : RENK[m.c].ln) });
    for (const l of body) { text(l, M + 16, y - 10, F.n, 11, C.ink); y -= 16; }
    if (nh) {
      y -= 5;
      page.drawRectangle({ x: M + 16, y: y - nh, width: bw, height: nh, color: C.soft });
      page.drawRectangle({ x: M + 16, y: y - nh, width: 2, height: nh, color: C.acc });
      note.forEach((l, i) => text(l, M + 30, y - 17 - i * 15, F.b, 10.5, C.ink));
      y -= nh;
    }
    y -= 15;
  }
  doc.getPages().slice(-count).forEach((p, i) => {
    page = p;
    const t = count > 1 ? `İşaretlerim · ${i + 1} / ${count}` : "İşaretlerim";
    text(t, W - M - width(t, F.b, 9), 28, F.b, 9, C.muted);
    text("Sayfa adına dokununca o sayfaya gidersin.", M, 28, F.n, 9, C.muted);
  });
}
const top = (m) => bounds(m)[3];

/** Panodan her yere yapıştırılabilen düz metin. */
export function ozetMetni(marks, ad, etiket) {
  const rows = [...marks].sort((a, b) => a.p - b.p || top(b) - top(a)), out = [ad, ""], seen = new Set();
  let last = -1;
  for (const m of rows) {
    if (m.g) { if (seen.has(m.g)) continue; seen.add(m.g); }
    const parts = m.g ? rows.filter((x) => x.g === m.g) : [m];
    const s = parts.map((x) => x.s || "").join(" ").trim(), n = parts.map((x) => x.n).find(Boolean);
    if (!s && !n) continue;
    if (m.p !== last) { out.push((last < 0 ? "" : "\n") + `Sayfa ${m.p + 1}`); last = m.p; }
    out.push(`• ${s || "(not)"}${TUR[m.t].boya ? ` [${etiket?.[m.c] || RENK[m.c].etiket}]` : ""}${n ? `\n   Not: ${n}` : ""}`);
  }
  return out.join("\n").trim() + "\n";
}
