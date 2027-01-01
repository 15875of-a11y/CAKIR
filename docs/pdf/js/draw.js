// İşaretlerin çizimi: ekrandaki katman da, kaydedilen PDF de aynı yolları kullanır.
// Ölçü birimi PDF noktasıdır; yollar [komut, x, y, ...] dizisi olarak üretilir.
import { zar, clamp } from "./util.js";

// hl: fosforlu (çarpma ile boyanır, yazı okunur kalır) · ln: çizgi ve kalem
export const RENK = {
  sari: { ad: "Sarı", hl: "#FFEE43", ln: "#D69A00", etiket: "Önemli" },
  yesil: { ad: "Yeşil", hl: "#A4F588", ln: "#16A34A", etiket: "Güçlü yanım" },
  mavi: { ad: "Mavi", hl: "#98E1FF", ln: "#2563EB", etiket: "Bilgi" },
  pembe: { ad: "Pembe", hl: "#FFACDC", ln: "#DB2777", etiket: "Eksiğim" },
  turuncu: { ad: "Turuncu", hl: "#FFC879", ln: "#EA580C", etiket: "Tekrar et" },
  mor: { ad: "Mor", hl: "#D9C2FF", ln: "#7C3AED", etiket: "Hocaya sor" },
  kirmizi: { ad: "Kırmızı", hl: "#FFB1A8", ln: "#DC2626", etiket: "Dikkat" },
  siyah: { ad: "Siyah", hl: "#D9DEE8", ln: "#1F2937", etiket: "Not" },
};
export const FOSFOR = ["sari", "yesil", "mavi", "pembe", "turuncu", "mor"];
export const CIZGI = ["kirmizi", "mavi", "yesil", "turuncu", "mor", "siyah"];

// tür: ad, fosforlu mu (çarpma katmanı), metne mi bağlı
export const TUR = {
  hl: { ad: "Vurgu", yap: "Vurgula", simge: "fosfor", boya: true, metin: true },
  ul: { ad: "Altı çizili", yap: "Altını çiz", simge: "alt", metin: true },
  sq: { ad: "Dalgalı", yap: "Dalgalı çiz", simge: "dalga", metin: true },
  st: { ad: "Üstü çizili", yap: "Üstünü çiz", simge: "ust", metin: true },
  ink: { ad: "Kalem", simge: "kalem" },
  box: { ad: "Alan", simge: "alan", boya: true },
  note: { ad: "Not", simge: "not" },
};
/** İşaretin ekrandaki rengi. */
export const renkOf = (m) => (RENK[m.c] || RENK.sari)[TUR[m.t].boya || (m.t === "ink" && m.hi) ? "hl" : "ln"];

/** q = [sol üst, sağ üst, sol alt, sağ alt] köşeleri (x,y ardışık). Metin yönüne göre yerel eksen. */
export function frame(q) {
  const ux = q[2] - q[0], uy = q[3] - q[1], vx = q[4] - q[0], vy = q[5] - q[1];
  const w = Math.hypot(ux, uy) || 0.01, h = Math.hypot(vx, vy) || 0.01;
  return { w, h, at: (x, y) => [q[0] + (ux / w) * x + (vx / h) * y, q[1] + (uy / w) * x + (vy / h) * y] };
}

/** Fosforlu kalem izi: köşeleri yumuşak, kenarları çok hafif oynak. */
function marker(w, h, r01) {
  const pad = h * 0.1, r = Math.min(h * 0.26, 3.6, (w + 2 * pad) / 2.2);
  const j = (k) => (r01() - 0.5) * h * k;
  const x0 = -pad, x1 = w + pad, t0 = h * -0.045 + j(0.05), t1 = h * -0.045 + j(0.05), b0 = h * 1.075 + j(0.05), b1 = h * 1.075 + j(0.05);
  const L = x1 - x0, m1 = j(0.07), m2 = j(0.07), m3 = j(0.07), m4 = j(0.07), s = r * 0.45;
  return [
    ["M", x0 + r, t0],
    ["C", x0 + L * 0.35, t0 + m1, x0 + L * 0.65, t1 + m2, x1 - r, t1],
    ["C", x1 - s, t1, x1, t1 + s, x1, t1 + r],
    ["L", x1 - j(0.03), b1 - r],
    ["C", x1, b1 - s, x1 - s, b1, x1 - r, b1],
    ["C", x0 + L * 0.65, b1 + m3, x0 + L * 0.35, b0 + m4, x0 + r, b0],
    ["C", x0 + s, b0, x0, b0 - s, x0, b0 - r],
    ["L", x0 + j(0.03), t0 + r],
    ["C", x0, t0 + s, x0 + s, t0, x0 + r, t0],
    ["Z"],
  ];
}

function stroke(w, h, y, r01) {
  const a = (r01() - 0.5) * h * 0.06, b = (r01() - 0.5) * h * 0.06, e = h * 0.03;
  return [["M", -e, y + a * 0.4], ["C", w * 0.33, y + a, w * 0.66, y + b, w + e, y + b * 0.4]];
}

function wave(w, h, y) {
  const amp = clamp(h * 0.085, 0.8, 2), half = amp * 2.3, n = Math.max(2, Math.round(w / half)), d = w / n;
  const c = [["M", 0, y]];
  for (let i = 0; i < n; i++) {
    const s = i % 2 ? amp : -amp;
    c.push(["C", d * (i + 0.36), y + s * 1.25, d * (i + 0.64), y + s * 1.25, d * (i + 1), y]);
  }
  return c;
}

/** Kalem izini yumuşatır: noktaların ortalarından geçen eğri. */
export function inkPath(p) {
  const c = [["M", p[0][0], p[0][1]]];
  if (p.length === 1) return [...c, ["L", p[0][0] + 0.01, p[0][1]]];
  if (p.length === 2) return [...c, ["L", p[1][0], p[1][1]]];
  let [px, py] = p[0];
  for (let i = 1; i < p.length - 1; i++) {
    const [x, y] = p[i], mx = (x + p[i + 1][0]) / 2, my = (y + p[i + 1][1]) / 2;
    c.push(["C", px + (x - px) * 2 / 3, py + (y - py) * 2 / 3, mx + (x - mx) * 2 / 3, my + (y - my) * 2 / 3, mx, my]);
    px = mx; py = my;
  }
  const e = p[p.length - 1];
  c.push(["L", e[0], e[1]]);
  return c;
}

const KAPPA = 0.5523;
function roundRect(x0, y0, x1, y1, r) {
  r = Math.min(r, (x1 - x0) / 2, (y1 - y0) / 2);
  const k = r * (1 - KAPPA);
  return [
    ["M", x0 + r, y0], ["L", x1 - r, y0], ["C", x1 - k, y0, x1, y0 + k, x1, y0 + r],
    ["L", x1, y1 - r], ["C", x1, y1 - k, x1 - k, y1, x1 - r, y1],
    ["L", x0 + r, y1], ["C", x0 + k, y1, x0, y1 - k, x0, y1 - r],
    ["L", x0, y0 + r], ["C", x0, y0 + k, x0 + k, y0, x0 + r, y0], ["Z"],
  ];
}

const move = (cmds, at) => cmds.map((c) => {
  const o = [c[0]];
  for (let i = 1; i < c.length; i += 2) o.push(...at(c[i], c[i + 1]));
  return o;
});

/**
 * Bir işaretin parçaları, PDF koordinatında: [{d, fill?, w?}] (w: çizgi kalınlığı).
 * Vurguda satır başına bir parça olur (ekranda satır satır boyanır).
 */
export function shapes(m) {
  const out = [];
  if (m.t === "ink") {
    for (const s of m.pts) out.push({ d: inkPath(s), w: m.w });
  } else if (m.t === "box") {
    const [a, b, c, d] = m.r;
    out.push({ d: roundRect(Math.min(a, c), Math.min(b, d), Math.max(a, c), Math.max(b, d), 3), fill: true });
  } else if (m.q) {
    m.q.forEach((q, i) => {
      const f = frame(q), r01 = zar(m.id + i);
      const k = clamp(f.h * 0.085, 0.8, 2.6);
      if (m.t === "hl") out.push({ d: move(marker(f.w, f.h, r01), f.at), fill: true });
      else if (m.t === "ul") out.push({ d: move(stroke(f.w, f.h, f.h * 0.97, r01), f.at), w: k * 1.15 });
      else if (m.t === "st") out.push({ d: move(stroke(f.w, f.h, f.h * 0.56, r01), f.at), w: k });
      else if (m.t === "sq") out.push({ d: move(wave(f.w, f.h, f.h * 1.0), f.at), w: k * 0.85 });
    });
  }
  return out;
}

/** SVG "d" yazısı; at: PDF noktasını ekran katmanına çevirir. */
export function svgPath(cmds, at) {
  let s = "";
  for (const c of cmds) {
    s += c[0];
    for (let i = 1; i < c.length; i += 2) {
      const [x, y] = at(c[i], c[i + 1]);
      s += (i > 1 ? " " : "") + x.toFixed(2) + " " + y.toFixed(2);
    }
  }
  return s;
}

/** İşareti çevreleyen kutu (PDF koordinatı): [x0, y0, x1, y1]. */
export function bounds(m) {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  const put = (x, y) => { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); };
  if (m.q) for (const q of m.q) for (let i = 0; i < 8; i += 2) put(q[i], q[i + 1]);
  if (m.pts) for (const s of m.pts) for (const p of s) put(p[0], p[1]);
  if (m.r) { put(m.r[0], m.r[1]); put(m.r[2], m.r[3]); }
  if (m.at) { put(m.at[0], m.at[1]); }
  return [x0, y0, x1, y1];
}

function inQuad(q, x, y, tol) {
  const f = frame(q), dx = x - q[0], dy = y - q[1];
  const ux = (q[2] - q[0]) / f.w, uy = (q[3] - q[1]) / f.w, vx = (q[4] - q[0]) / f.h, vy = (q[5] - q[1]) / f.h;
  const u = dx * ux + dy * uy, v = dx * vx + dy * vy;
  return u >= -tol && u <= f.w + tol && v >= -tol && v <= f.h + tol;
}
function segDist(px, py, a, b) {
  const dx = b[0] - a[0], dy = b[1] - a[1], l = dx * dx + dy * dy;
  const t = l ? clamp(((px - a[0]) * dx + (py - a[1]) * dy) / l, 0, 1) : 0;
  return Math.hypot(px - a[0] - t * dx, py - a[1] - t * dy);
}
/** (x,y) PDF noktası işaretin üstünde mi? tol: hoşgörü (PDF noktası). */
export function hit(m, x, y, tol = 2) {
  if (m.q) return m.q.some((q) => inQuad(q, x, y, tol));
  if (m.r) return x >= Math.min(m.r[0], m.r[2]) - tol && x <= Math.max(m.r[0], m.r[2]) + tol && y >= Math.min(m.r[1], m.r[3]) - tol && y <= Math.max(m.r[1], m.r[3]) + tol;
  if (m.pts) {
    const lim = m.w / 2 + tol * 1.6;
    return m.pts.some((s) => s.length === 1 ? Math.hypot(s[0][0] - x, s[0][1] - y) <= lim : s.some((p, i) => i && segDist(x, y, s[i - 1], p) <= lim));
  }
  if (m.at) return Math.abs(x - m.at[0]) <= 11 + tol && Math.abs(y - m.at[1]) <= 11 + tol;
  return false;
}
/** Küçük olan üstte sayılsın diye alan. */
export function area(m) {
  if (m.q) return m.q.reduce((a, q) => { const f = frame(q); return a + f.w * f.h; }, 0);
  const b = bounds(m);
  return m.t === "note" ? 1 : (b[2] - b[0]) * (b[3] - b[1]);
}

/** a'nın ne kadarı b'nin içinde (0–1), metin işaretleri için yaklaşık. */
export function coverage(a, b) {
  if (!a.q || !b.q || a.p !== b.p) return 0;
  let all = 0, inside = 0;
  for (const q of a.q) {
    const f = frame(q), n = Math.max(3, Math.ceil(f.w / 4));
    for (let i = 0; i < n; i++) {
      const [x, y] = f.at(((i + 0.5) / n) * f.w, f.h / 2);
      all++;
      if (b.q.some((k) => inQuad(k, x, y, 0.5))) inside++;
    }
  }
  return all ? inside / all : 0;
}
