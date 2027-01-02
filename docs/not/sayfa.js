const H = (hex, a = 1) => { const v = parseInt(hex, 16); return `rgba(${v >> 16 & 255},${v >> 8 & 255},${v & 255},${a})`; };
const METAL = [[0, '6E7684'], [.2, 'F4F6FA'], [.46, 'C6CBD5'], [.74, '8B92A0'], [1, '5C6371']];
const GOLD = [[0, '8C6213'], [.22, 'FFEBB0'], [.48, 'E3B03C'], [.76, 'B3801C'], [1, '7C5610']];
const WOOD = [[0, 'C79A62'], [.26, 'F6DDB3'], [.6, 'E5C08A'], [1, 'B78750']];
const DARK = [[0, '0D1017'], [.22, '5E6676'], [.5, '2C323E'], [1, '0B0D13']];
const BAMBOO = [[0, 'A67C3C'], [.24, 'F2DDA6'], [.55, 'DDBB74'], [1, '94692C']];
const PAPER = [[0, 'C9CCD6'], [.24, 'FFFFFF'], [.6, 'EEF0F5'], [1, 'BFC3CF']];
const GLOSS = [[0, '000000', .32], [.13, '000000', .08], [.25, 'FFFFFF', .46], [.38, 'FFFFFF', .1], [.56, '000000', 0], [.82, '000000', .15], [1, '000000', .34]];

function draw(ctx, kind, ink, size, o = {}) {
  const scale = o.scale || 1.25, night = !!o.night;
  ctx.save();
  ctx.scale(scale, scale);
  const mid = size.width / 2 / scale, foot = size.height / scale + 4;
  const edge = night ? 'rgba(255,255,255,.34)' : 'rgba(14,18,34,.42)';
  const P = f => { const p = new Path2D(); f(p); return p; };
  const span = (w, t, b, r = 0) => P(p => p.roundRect(mid - w / 2, t, w, b - t, r));
  const outline = c => P(p => { c.forEach(([x, y], i) => i ? p.lineTo(mid + x, y) : p.moveTo(mid + x, y)); p.closePath(); });
  const taper = (a, t, b, e) => outline([[-a / 2, t], [a / 2, t], [b / 2, e], [-b / 2, e]]);
  const across = (stops, w) => { const g = ctx.createLinearGradient(mid - w / 2, 0, mid + w / 2, 0); stops.forEach(([at, c, a]) => g.addColorStop(at, H(c, a ?? 1))); return g; };
  const fill = (path, paint) => { ctx.fillStyle = paint; ctx.fill(path); };
  const line = (path, paint, w) => { ctx.strokeStyle = paint; ctx.lineWidth = w; ctx.stroke(path); };
  const solid = (path, stops, w) => { fill(path, across(stops, w)); line(path, edge, .5); };
  const inked = (path, w) => { fill(path, ink); fill(path, across(GLOSS, w)); line(path, edge, .5); };
  const rect = (x, y, w, h, c) => { ctx.fillStyle = c; ctx.fillRect(mid + x, y, w, h); };

  if (kind === 'pencil') {
    const half = 7, facet = 3.1, top = 17.5, low = 21.5;
    const barrel = P(p => {
      p.moveTo(mid - half, low);
      p.quadraticCurveTo(mid - (half + facet) / 2, top - .6, mid - facet, low);
      p.quadraticCurveTo(mid, top - 3.4, mid + facet, low);
      p.quadraticCurveTo(mid + (half + facet) / 2, top - .6, mid + half, low);
      p.lineTo(mid + half, foot); p.lineTo(mid - half, foot); p.closePath();
    });
    const cone = outline([[-1.7, 6.2], [1.7, 6.2], [7, 21.5], [7, 22], [-7, 22], [-7, 21.5]]);
    solid(cone, WOOD, 13);
    // The grain.
    ctx.save(); ctx.clip(cone);
    for (const [a, b] of [[-.6, -3.4], [.5, 1.6], [1, 4.4]]) { const p = new Path2D(); p.moveTo(mid + a, 7); p.quadraticCurveTo(mid + (a + b) / 2 + .5, 14, mid + b, 22); line(p, 'rgba(120,78,34,.28)', .5); }
    ctx.restore();
    fill(barrel, ink);
    ctx.save(); ctx.clip(barrel);
    rect(-half, 0, half - facet, foot, 'rgba(255,255,255,.22)');
    rect(facet, 0, half - facet, foot, 'rgba(0,0,0,.28)');
    const g = ctx.createLinearGradient(mid - facet, 0, mid + facet, 0); g.addColorStop(0, 'rgba(255,255,255,.34)'); g.addColorStop(.5, 'rgba(255,255,255,.06)'); g.addColorStop(1, 'rgba(0,0,0,.1)');
    ctx.fillStyle = g; ctx.fillRect(mid - facet, 0, facet * 2, foot);
    rect(-facet - .25, 0, .5, foot, 'rgba(255,255,255,.35)');
    ctx.restore();
    line(barrel, edge, .5);
    const lead = P(p => { p.moveTo(mid - .5, 1.2); p.quadraticCurveTo(mid, .5, mid + .5, 1.2); p.lineTo(mid + 2, 6.9); p.quadraticCurveTo(mid, 8, mid - 2, 6.9); p.closePath(); });
    fill(lead, ink); fill(lead, across([[0, '000000', .1], [.35, 'FFFFFF', .4], [.6, 'FFFFFF', .05], [1, '000000', .3]], 4)); line(lead, edge, .5);
  } else if (kind === 'pen') {
    inked(P(p => p.ellipse(mid, 1.9, 1.3, 1.3, 0, 0, 7)), 2.6);
    solid(taper(2.2, 2.4, 6.6, 10.5), METAL, 6);
    solid(span(8.6, 10.5, 12.6, .6), GOLD, 8.6);
    inked(taper(9, 12.6, 14, 19), 13);
    inked(span(14, 19, foot, 1), 14);
    for (const y of [21.5, 24, 26.5]) rect(-7, y, 14, .8, 'rgba(0,0,0,.24)');
  } else if (kind === 'monoline') {
    fill(span(1.7, .8, 4, .8), ink);
    solid(span(2.3, 3, 7, .4), METAL, 2.3);
    inked(taper(4, 7, 10.4, 16), 9);
    solid(span(11.4, 16, 18.2, .5), METAL, 11.4);
    solid(span(12, 18.2, foot, 1), night ? [[0, '9AA3B8'], [.24, 'FFFFFF'], [.6, 'DCE2EF'], [1, '8D96AC']] : PAPER, 12);
    inked(span(12, 21.5, 24.5), 12);
  } else if (kind === 'fountainPen') {
    const nib = P(p => { p.moveTo(mid, .8); p.bezierCurveTo(mid + 1.4, 4.4, mid + 5.4, 7, mid + 5, 11.5); p.quadraticCurveTo(mid + 4.6, 14.6, mid + 3.5, 16); p.lineTo(mid - 3.5, 16); p.quadraticCurveTo(mid - 4.6, 14.6, mid - 5, 11.5); p.bezierCurveTo(mid - 5.4, 7, mid - 1.4, 4.4, mid, .8); p.closePath(); });
    solid(nib, GOLD, 10);
    const slit = new Path2D(); slit.moveTo(mid, 2); slit.lineTo(mid, 10); line(slit, 'rgba(70,44,4,.85)', .7);
    fill(P(p => p.ellipse(mid, 10.6, 1.15, 1.15, 0, 0, 7)), 'rgba(50,30,2,.9)');
    fill(P(p => p.ellipse(mid, 1.5, .9, 1, 0, 0, 7)), ink);
    solid(taper(7.8, 15.4, 11.4, 22), DARK, 11);
    solid(span(13, 22, 24, .5), GOLD, 13);
    inked(span(14, 24, foot, 1), 14);
  } else if (kind === 'marker') {
    const tip = outline([[-3.8, 1.4], [3.8, 5.2], [3.8, 10.5], [-3.8, 10.5]]);
    fill(tip, ink); fill(tip, across([[0, '000000', .08], [.3, 'FFFFFF', .3], [1, '000000', .18]], 8)); line(tip, edge, .5);
    solid(span(10, 9.6, 13, .8), DARK, 10);
    solid(taper(11, 13, 19, 20), DARK, 18);
    inked(span(19, 20, foot, 1), 19);
    rect(-9.5, 22.4, 19, 1.2, 'rgba(255,255,255,.5)');
  } else if (kind === 'crayon') {
    const wax = P(p => { p.moveTo(mid - 2.3, 3); p.quadraticCurveTo(mid, .4, mid + 2.3, 3); p.lineTo(mid + 5.3, 12.5); p.lineTo(mid + 6.4, 13); p.lineTo(mid + 6.4, 18); p.lineTo(mid - 6.4, 18); p.lineTo(mid - 6.4, 13); p.lineTo(mid - 5.3, 12.5); p.closePath(); });
    inked(wax, 12);
    inked(span(14, 16, foot, .6), 14);
    rect(-7, 16, 14, foot, 'rgba(255,255,255,.2)');
    const wave = y => P(p => { p.moveTo(mid - 7, y); for (let i = 0; i < 4; i++) p.quadraticCurveTo(mid - 7 + 3.5 * i + 1.75, y + (i % 2 ? 2 : -2), mid - 7 + 3.5 * (i + 1), y); });
    line(wave(20), 'rgba(0,0,0,.42)', 1); line(wave(23), 'rgba(0,0,0,.42)', 1);
  } else if (kind === 'watercolor') {
    const hair = P(p => { p.moveTo(mid, .6); p.bezierCurveTo(mid + 1, 4.5, mid + 5.2, 6.5, mid + 4.6, 11); p.quadraticCurveTo(mid + 4.2, 14, mid + 3.6, 16); p.lineTo(mid - 3.6, 16); p.quadraticCurveTo(mid - 4.2, 14, mid - 4.6, 11); p.bezierCurveTo(mid - 5.2, 6.5, mid - 1, 4.5, mid, .6); p.closePath(); });
    fill(hair, H('8A6B4B'));
    ctx.save(); ctx.clip(hair);
    const d = ctx.createLinearGradient(0, 0, 0, 16); 
    ctx.fillStyle = ink; ctx.fillRect(mid - 6, 0, 12, 11.4);
    for (const x of [-2.4, -.8, .9, 2.5]) { const p = new Path2D(); p.moveTo(mid + x * .3, 2); p.quadraticCurveTo(mid + x * 1.4, 8, mid + x, 16); line(p, 'rgba(255,255,255,.22)', .6); }
    ctx.restore(); line(hair, edge, .5);
    solid(taper(7.8, 15.4, 7.2, 24), METAL, 7.6);
    for (const y of [17.6, 21]) rect(-3.9, y, 7.8, .9, 'rgba(60,66,80,.6)');
    inked(taper(7.4, 24, 9.6, foot), 9);
  } else if (kind === 'eraser') {
    const rub = span(18, 2, foot, 4.5);
    solid(rub, [[0, 'E9A3AE'], [.25, 'FFE1E6'], [.6, 'F8C3CC'], [1, 'D98795']], 18);
    solid(span(19.4, 15, foot, 1), [[0, '153E9E'], [.24, '6E9BFF'], [.55, '2563EB'], [1, '173F9C']], 19.4);
    rect(-9.7, 19, 19.4, 2, 'rgba(255,255,255,.85)');
  } else {
    const reed = P(p => { p.moveTo(mid - 4.6, 1.4); p.lineTo(mid + 4.6, 4.4); p.quadraticCurveTo(mid + 4.4, 11, mid + 6, 17); p.lineTo(mid + 6, foot); p.lineTo(mid - 6, foot); p.lineTo(mid - 6, 17); p.quadraticCurveTo(mid - 4.4, 11, mid - 4.6, 1.4); p.closePath(); });
    solid(reed, BAMBOO, 12);
    const s = new Path2D(); s.moveTo(mid, 3.4); s.lineTo(mid, 11); line(s, 'rgba(70,44,4,.7)', .6);
    fill(outline([[-4.6, 1.4], [4.6, 4.4], [4.55, 7], [-4.6, 4.2]]), ink);
    inked(span(12.4, 20.5, 24), 12.4);
  }
  // A dark line's worth of depth where the barrel goes down into the tray.
  if (o.foot) {
    ctx.globalCompositeOperation = 'source-atop';
    const g = ctx.createLinearGradient(0, o.foot - 9, 0, o.foot); g.addColorStop(0, 'rgba(6,10,28,0)'); g.addColorStop(1, 'rgba(6,10,28,.34)');
    ctx.fillStyle = g; ctx.fillRect(mid - 12, o.foot - 9, 24, 9);
    ctx.globalCompositeOperation = 'source-over';
  }
  if (o.mark !== undefined && o.mark !== null) {
    // The size of the pen, or a pencil's grade, on its barrel.
    const y = o.markAt ?? 31, v = parseInt((ink || '#fff').slice(1), 16), bright = ((v >> 16 & 255) * .299 + (v >> 8 & 255) * .587 + (v & 255) * .114) / 255;
    const pale = kind === 'monoline' || kind === 'reed';
    const mark = pale ? ink : bright > .62 ? 'rgba(20,26,44,.86)' : 'rgba(255,255,255,.96)';
    if (typeof o.mark === 'string') {
      ctx.fillStyle = mark; ctx.font = '700 5.6px Inter, Helvetica, Arial'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(o.mark, mid, y);
    } else {
      const d = .8 + 2.2 * o.mark;
      fill(P(p => p.ellipse(mid, y, d, d, 0, 0, 7)), mark);
    }
  }
  ctx.restore();
}
// ÇAKIR Not tanıtım sayfası: kaydırdıkça yazan kalem, kement, etiket.
(() => {
const Y = window.YAZI, ROOT = document.documentElement;
const azalt = matchMedia('(prefers-reduced-motion: reduce)');
const kis = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const ara = (p, a, b) => kis((p - a) / (b - a));
const yum = t => t * t * (3 - 2 * t);
const kar = (a, b, t) => a + (b - a) * t;
const tuval = (w, h) => { const c = document.createElement('canvas'); c.width = Math.max(1, Math.ceil(w)); c.height = Math.max(1, Math.ceil(h)); return c; };
const yogunluk = () => Math.min(2, window.devicePixelRatio || 1);
// Aynı sayı dizisi her açılışta aynı kâğıt dokusunu verir.
let tohum = 7; const rast = () => (tohum = (tohum * 16807) % 2147483647) / 2147483647;

// Kâğıdın dişi: kurşun kalem çukurlara değmez.
const dis = (() => {
  const n = 220, c = tuval(n, n), x = c.getContext('2d'), im = x.createImageData(n, n), r = Array.from({ length: n * n }, rast);
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const at = (a, b) => r[((b + n) % n) * n + (a + n) % n];
    const v = (at(i, j) * 2 + at(i + 1, j) + at(i, j + 1) + at(i - 1, j) + at(i, j - 1)) / 6;
    im.data[(j * n + i) * 4 + 3] = 255 * kis((v - .44) * 3.4) * .74;
  }
  x.putImageData(im, 0, 0); return c;
})();

// Her küme için çizgilerin boyu; kalemin havada geçtiği yol da sayılır, yoksa harften harfe sıçrar.
function hazirla(g) {
  if (g.toplam) return g;
  let boy = 0, son = null;
  g.iz = g.s.map(s => {
    const q = []; for (let i = 0; i < s.p.length; i += 2) q.push([s.p[i] / 10, s.p[i + 1] / 10]);
    const hava = son ? Math.hypot(q[0][0] - son[0], q[0][1] - son[1]) * .45 : 0, bas = boy + hava, kum = [0];
    for (let i = 1; i < q.length; i++) kum.push(kum[i - 1] + Math.hypot(q[i][0] - q[i - 1][0], q[i][1] - q[i - 1][1]));
    boy = bas + kum[kum.length - 1]; const once = son; son = q[q.length - 1];
    return { q, kum, bas, son: boy, once, w: s.w, f: s.f };
  });
  g.toplam = boy; return g;
}

// Kümeyi k kadar yazar, kalemin ucunu (küme birimiyle) döndürür.
function izler(ctx, g, k, renk, kalin = 1) {
  hazirla(g); const nereye = g.toplam * k; let uc = [g.iz[0].q[0][0], g.iz[0].q[0][1]], yerde = true;
  ctx.strokeStyle = renk; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (const z of g.iz) {
    if (nereye <= z.bas) {
      const t = z.once ? kis(1 - (z.bas - nereye) / Math.max(z.bas - (z.bas - Math.hypot(z.q[0][0] - z.once[0], z.q[0][1] - z.once[1]) * .45), .01)) : 1;
      if (z.once && t > 0) { uc = [kar(z.once[0], z.q[0][0], t), kar(z.once[1], z.q[0][1], t) - Math.sin(Math.PI * t) * 3]; yerde = false; }
      break;
    }
    const yol = nereye - z.bas, hepsi = z.kum[z.kum.length - 1] || .01; yerde = true;
    for (let i = 1; i < z.q.length; i++) {
      if (z.kum[i - 1] > yol) break;
      const a = z.q[i - 1], b = z.q[i], t = kis((yol - z.kum[i - 1]) / Math.max(z.kum[i] - z.kum[i - 1], .001)), son = [kar(a[0], b[0], t), kar(a[1], b[1], t)];
      const o = z.kum[i] / hepsi, bas = .8 + .34 * Math.sin(Math.PI * kis(o)) + .09 * Math.sin(i * 2.7 + z.bas);
      ctx.lineWidth = z.w * z.f * bas * kalin; ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(son[0], son[1]); ctx.stroke(); uc = son;
    }
  }
  return { x: uc[0], y: uc[1], yerde };
}

// Kurşun kalem çizgisi: önce ayrı bir katmana, sonra kâğıdın dişi düşülmüş olarak sayfaya.
const biten = new Map();
function yaz(ctx, ad, k, x, y, s, renk, alfa = 1) {
  const g = Y[ad], d = ctx.getTransform().a, pay = 8, boya = d * s, w = (g.w + pay * 2) * boya, h = (g.h + pay * 2) * boya;
  if (k <= 0) { hazirla(g); return { x: x + g.iz[0].q[0][0] * s, y: y + g.iz[0].q[0][1] * s, yerde: false }; }
  const anahtar = `${ad}|${renk}|${Math.round(boya * 100)}`; let kat = k >= 1 && biten.get(anahtar), uc;
  if (!kat) {
    const c = tuval(w, h), q = c.getContext('2d');
    q.setTransform(boya, 0, 0, boya, pay * boya, pay * boya); uc = izler(q, g, k, renk);
    q.setTransform(1, 0, 0, 1, 0, 0); q.globalCompositeOperation = 'destination-out'; q.fillStyle = q.createPattern(dis, 'repeat'); q.fillRect(0, 0, c.width, c.height);
    kat = { c, uc }; if (k >= 1) { if (biten.size > 40) biten.clear(); biten.set(anahtar, kat); }
  }
  ctx.save(); ctx.globalAlpha *= alfa; ctx.drawImage(kat.c, x - pay * s, y - pay * s, kat.c.width / d, kat.c.height / d); ctx.restore();
  return { x: x + kat.uc.x * s, y: y + kat.uc.y * s, yerde: kat.uc.yerde };
}

// Kalemin kendisi, ucu (0, 0) noktasında. Bir kez çizilir.
const kalemler = new Map();
function kalemResmi(tur, renk, boy, olcek, mark) {
  const ad = [tur, renk, boy, olcek, mark].join('|'); if (kalemler.has(ad)) return kalemler.get(ad);
  const d = yogunluk(), w = 26 * olcek, c = tuval(w * d, boy * d), x = c.getContext('2d'); x.scale(d, d);
  draw(x, tur, renk, { width: w, height: boy }, { scale: olcek, mark, markAt: 34 });
  const r = { c, w, h: boy, uc: olcek }; kalemler.set(ad, r); return r;
}
function kalemKoy(ctx, x, y, aci, olcek, boy, yukari = 0) {
  const r = kalemResmi('pencil', '#1F2430', boy, olcek);
  ctx.save(); ctx.translate(x + yukari * .35, y - yukari); ctx.rotate(aci);
  ctx.shadowColor = 'rgba(14,18,34,.28)'; ctx.shadowBlur = (10 + yukari * .5) * ctx.getTransform().a; ctx.shadowOffsetX = (10 + yukari * .6) * yogunluk(); ctx.shadowOffsetY = (14 + yukari) * yogunluk();
  ctx.drawImage(r.c, -r.w / 2, -r.uc, r.w, r.h); ctx.restore();
}

const kutu = (ctx, x, y, w, h, r) => { ctx.beginPath(); ctx.roundRect(x, y, w, h, r); };
function yaprak(ctx, x, y, w, h) {
  ctx.save(); ctx.shadowColor = 'rgba(28,44,92,.17)'; ctx.shadowBlur = 44 * yogunluk(); ctx.shadowOffsetY = 18 * yogunluk();
  ctx.fillStyle = '#fff'; kutu(ctx, x, y, w, h, 14); ctx.fill(); ctx.restore();
}
function cizgili(ctx, x, y, w, h, ilk, ara, kenar) {
  ctx.lineWidth = 1.2; ctx.strokeStyle = '#C9DAF0'; ctx.beginPath();
  for (let q = y + ilk; q < y + h; q += ara) { ctx.moveTo(x, q); ctx.lineTo(x + w, q); } ctx.stroke();
  ctx.strokeStyle = '#EFB5B5'; ctx.beginPath(); ctx.moveTo(x + kenar, y); ctx.lineTo(x + kenar, y + h); ctx.stroke();
}
function satirla(ctx, metin, x, y, w, aralik) {
  let satir = ''; for (const s of metin.split(' ')) { const t = satir ? satir + ' ' + s : s; if (ctx.measureText(t).width > w && satir) { ctx.fillText(satir, x, y); y += aralik; satir = s; } else satir = t; }
  if (satir) ctx.fillText(satir, x, y); return y + aralik;
}

// Yazının etrafındaki kâğıt: koyu kart, yazı beyaz.
const KOYU = '#141B2E';
function etiket(ctx, ad, cx, cy, s, aci, { zemin = KOYU, renk = '#FFFFFF', pay = 24, kalk = 0, olcek = 1 } = {}) {
  const g = Y[ad], w = g.w * s + pay * 2, h = g.h * s + pay * 2;
  ctx.save(); ctx.translate(cx, cy - kalk * 26); ctx.rotate(aci); ctx.scale(olcek, olcek);
  ctx.save(); ctx.shadowColor = `rgba(14,18,34,${.24 - kalk * .05})`; ctx.shadowBlur = (12 + kalk * 46) * yogunluk(); ctx.shadowOffsetY = (5 + kalk * 40) * yogunluk();
  ctx.fillStyle = zemin; kutu(ctx, -w / 2, -h / 2, w, h, 16); ctx.fill(); ctx.restore();
  ctx.strokeStyle = zemin === KOYU ? 'rgba(255,255,255,.14)' : 'rgba(14,18,34,.1)'; ctx.lineWidth = 1; kutu(ctx, -w / 2 + .5, -h / 2 + .5, w - 1, h - 1, 15.5); ctx.stroke();
  yaz(ctx, ad, 1, -w / 2 + pay, -h / 2 + pay, s, renk); ctx.restore();
}

// Kementin ilmiği.
function ilmik(cx, cy, rx, ry, k) {
  const n = 90, q = []; for (let i = 0; i <= n * k; i++) { const t = -2.5 + i / n * Math.PI * 2.03; q.push([cx + rx * Math.cos(t) * (1 + .018 * Math.sin(i * .31)), cy + ry * Math.sin(t) * (1 + .07 * Math.sin(i * .23 + 1))]); }
  return q;
}

/* Büyük sahne: p = 0…1 */
const RESIM = { dar: 790, genis: 590 }; // Hareketsiz sahnenin boyu, sahnenin kendi biriminde.
function sahne(ctx, W, H, p, dik, durgun) {
  const U = durgun ? H / (dik ? RESIM.dar : RESIM.genis) : dik ? Math.min(W / 560, H * .7 / 720) : Math.min(W / 1240, H / 780), ust = durgun ? 24 * U : H * (dik ? .3 : .31);
  const gen = dik ? 524 : 1080, boy = (H - ust) / U + (durgun ? -50 : 60), aralik = gen + (dik ? 46 : 150);
  const kamera = aralik * (yum(ara(p, .52, .63)) + yum(ara(p, .69, .78)));
  const d = yogunluk();
  ctx.setTransform(d, 0, 0, d, 0, 0); ctx.clearRect(0, 0, W, H);
  ctx.setTransform(d * U, 0, 0, d * U, d * (W / 2 - kamera * U), d * ust);
  const gorunur = x => Math.abs(x - kamera) < (W / U + gen) / 2 + 40;
  const fs = dik ? .92 : 1.45, f = Y.formul, pay = dik ? 20 : 28;
  const A = { x: 0, y: dik ? 250 : 246 }, B = aralik, C = aralik * 2;
  const yer = dik ? { x: B, y: 470 } : { x: B + 228, y: 330 }, kB = dik ? .84 : .5;
  const son = dik ? { x: C, y: 500 } : { x: C + 262, y: 96 }, kC = dik ? .84 : .56;

  // 1. Çizgili kâğıt
  if (gorunur(0)) {
    const x = -gen / 2, a = dik ? 52 : 64; yaprak(ctx, x, 0, gen, boy); ctx.save(); kutu(ctx, x, 0, gen, boy, 14); ctx.clip(); cizgili(ctx, x, 0, gen, boy, dik ? 68 : 92, a, dik ? 34 : 96); ctx.restore();
    yaz(ctx, 'baslik', 1, dik ? x + 50 : x + 124, dik ? 86 : 66, dik ? .9 : 1.05, '#20242E');
  }
  // 2. Etiket defterinin sayfası
  if (gorunur(B)) {
    const x = B - gen / 2; yaprak(ctx, x, 0, gen, boy);
    ctx.fillStyle = '#E8EFFF'; kutu(ctx, x + (dik ? 26 : 56), dik ? 26 : 40, dik ? 190 : 236, dik ? 62 : 74, 12); ctx.fill();
    yaz(ctx, 'geo', 1, x + (dik ? 52 : 88), dik ? 40 : 58, dik ? 1.0 : 1.24, '#20242E');
    if (dik) {
      etiket(ctx, 'ucgen', B - 138, 196, 1.15, -.03, { pay: 20 }); etiket(ctx, 'cember', B + 122, 190, 1.2, .025, { zemin: '#FFF1A8', renk: '#20242E', pay: 22 });
      etiket(ctx, 'alan', B - 40, 350, 1.25, .015, { zemin: '#FFFFFF', renk: '#20242E', pay: 22 }); etiket(ctx, 'oklid', B + 90, 610, 1.25, -.03, { zemin: '#DDF4E4', renk: '#20242E', pay: 20 });
    } else {
      etiket(ctx, 'ucgen', B - 372, 262, 1.5, -.03, { pay: 26 }); etiket(ctx, 'cember', B - 130, 250, 1.4, .025, { zemin: '#FFF1A8', renk: '#20242E', pay: 28 });
      etiket(ctx, 'alan', B - 262, 470, 1.5, .012, { zemin: '#FFFFFF', renk: '#20242E', pay: 26 }); etiket(ctx, 'oklid', B + 196, 480, 1.5, -.025, { zemin: '#DDF4E4', renk: '#20242E', pay: 24 });
    }
    // Yeni etiketin yeri
    const w = (f.w * fs + pay * 2) * kB, h = (f.h * fs + pay * 2) * kB;
    ctx.save(); ctx.globalAlpha = 1 - ara(p, .6, .64); ctx.setLineDash([9, 8]); ctx.lineWidth = 1.6; ctx.strokeStyle = '#9DB2DA'; kutu(ctx, yer.x - w / 2, yer.y - h / 2, w, h, 12); ctx.stroke(); ctx.restore();
  }
  // 3. Soru
  let sik = null;
  if (gorunur(C)) {
    const x = C - gen / 2; yaprak(ctx, x, 0, gen, boy);
    const sol = x + (dik ? 34 : 60), en = dik ? gen - 68 : 420, z = dik ? 23 : 23; let y = dik ? 54 : 66;
    ctx.fillStyle = '#151A28'; ctx.textBaseline = 'alphabetic'; ctx.textAlign = 'left'; ctx.font = `700 ${z}px Archivo, sans-serif`; ctx.fillText('27.', sol, y);
    ctx.font = `450 ${z}px Archivo, sans-serif`; y = satirla(ctx, 'ABC üçgeninde |AC|\u00a0=\u00a05\u00a0cm, |AB|\u00a0=\u00a08\u00a0cm ve A\u00a0açısı 60° olduğuna göre, |BC|\u00a0=\u00a0a kaç cm’dir?', sol + 38, y, en - 38, z * 1.42);
    const t = dik ? { x: sol + 96, y: y + 4, k: .86 } : { x: sol + 84, y: y + 22, k: 1.12 }, P = (a, b) => [t.x + a * t.k, t.y + b * t.k], a0 = P(0, 150), b0 = P(240, 150), c0 = P(75, 20);
    ctx.lineWidth = 2; ctx.strokeStyle = '#151A28'; ctx.lineJoin = 'round'; ctx.beginPath(); ctx.moveTo(...a0); ctx.lineTo(...b0); ctx.lineTo(...c0); ctx.closePath(); ctx.stroke();
    ctx.beginPath(); ctx.arc(a0[0], a0[1], 30 * t.k, -Math.PI / 3, 0); ctx.stroke();
    ctx.font = `600 ${z * .92}px Archivo, sans-serif`; ctx.textAlign = 'center';
    for (const [s, a, b] of [['A', -14, 158], ['B', 256, 158], ['C', 70, 10], ['8', 120, 174], ['5', 22, 84], ['a', 172, 80], ['60°', 50, 138]]) ctx.fillText(s, ...P(a, b));
    ctx.textAlign = 'left'; ctx.font = `500 ${z}px Archivo, sans-serif`; const sy = P(0, dik ? 222 : 226)[1], adim = en / 5;
    ['A) 6', 'B) 7', 'C) 8', 'D) 9', 'E) 10'].forEach((s, i) => ctx.fillText(s, sol + adim * i, sy)); sik = { x: sol + adim + 24, y: sy - 8 };
    if (!dik) { ctx.strokeStyle = '#E3E8F2'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.moveTo(C - 20, 40); ctx.lineTo(C - 20, boy - (durgun ? 40 : 0)); ctx.stroke(); }
  }

  // Kalem ve formül
  const ucus = yum(ara(p, .53, .64)), ikinci = yum(ara(p, .7, .795)), koyul = yum(ara(p, .445, .5)), dogdu = koyul > 0;
  const fx = A.x - f.w * fs / 2, fy = A.y - f.h * fs / 2, yazilan = kar(.17, 1, ara(p, .02, .29)); let uc = null;
  if (gorunur(0)) {
    if (!dogdu || ucus === 0) uc = yaz(ctx, 'formul', yazilan, fx, fy, fs, '#20242E', 1 - koyul);
    else yaz(ctx, 'formul', 1, fx, fy, fs, '#20242E', .13);
    const il = ara(p, .32, .445); if (il > 0 && koyul < 1) {
      const q = ilmik(A.x, A.y, f.w * fs / 2 + (dik ? 20 : 54), f.h * fs / 2 + (dik ? 34 : 50), il);
      ctx.save(); ctx.globalAlpha = 1 - koyul; ctx.lineWidth = dik ? 2.6 : 3.2; ctx.lineCap = 'round'; ctx.strokeStyle = '#2563EB'; ctx.setLineDash([dik ? 9 : 12, dik ? 8 : 10]); ctx.beginPath(); q.forEach((a, i) => i ? ctx.lineTo(...a) : ctx.moveTo(...a)); ctx.stroke();
      ctx.setLineDash([]); const s = q[q.length - 1]; if (il < 1) { ctx.fillStyle = '#2563EB'; ctx.beginPath(); ctx.arc(s[0], s[1], dik ? 5 : 7, 0, 7); ctx.fill(); } ctx.restore();
    }
  }
  if (dogdu) {
    if (koyul < 1) { // Kart yazının ortasından dışa doğru açılır.
      const w = f.w * fs + pay * 2, h = f.h * fs + pay * 2; ctx.save(); ctx.beginPath(); ctx.ellipse(A.x, A.y, w * .78 * koyul, h * 1.1 * koyul, 0, 0, 7); ctx.clip(); etiket(ctx, 'formul', A.x, A.y, fs, 0, { pay }); ctx.restore();
    } else {
      const kalkis = yum(ara(p, .5, .53)), orta = { x: kar(A.x, yer.x, ucus), y: kar(A.y, yer.y, ucus) };
      if (ikinci > 0) etiket(ctx, 'formul', yer.x, yer.y, fs, .02, { pay, olcek: kB });
      const inis = ikinci > 0 ? Math.sin(Math.PI * ikinci) : Math.max(Math.sin(Math.PI * ucus), ucus < 1 ? kalkis * (1 - ucus) : 0);
      const aci = ikinci > 0 ? kar(.02, -.035, ikinci) + .05 * Math.sin(Math.PI * ikinci) : kar(0, .02, ucus) - .05 * Math.sin(Math.PI * Math.max(ucus, kalkis * .2));
      const olcek = ikinci > 0 ? kar(kB, kC, ikinci) * (1 + .1 * inis) : kar(1, kB, ucus) * (1 + .05 * inis);
      etiket(ctx, 'formul', kar(orta.x, son.x, ikinci), kar(orta.y, son.y, ikinci), fs, aci, { pay, kalk: inis, olcek });
    }
  }
  // Çözüm
  const cz = dik ? [[C - 210, 560, 1.12], [C - 210, 612, 1.12], [C - 210, 664, 1.12]] : [[C + 40, 196, 1.5], [C + 40, 268, 1.5], [C + 40, 340, 1.5]], adimlar = [['cozum1', .815, .87], ['cozum2', .875, .897], ['cozum3', .902, .92]];
  adimlar.forEach(([ad, a, b], i) => { const k = ara(p, a, b); if (k > 0 && gorunur(C)) { const u = yaz(ctx, ad, k, cz[i][0], cz[i][1], cz[i][2], '#20242E'); uc = u; } });
  const hk = ara(p, .93, .953); if (hk > 0 && sik) { const h = Y.halka, s = dik ? .8 : .86; uc = yaz(ctx, 'halka', hk, sik.x - h.w * s / 2, sik.y - h.h * s / 2, s, '#20242E'); }

  // Kalem yazarken iner, işi bitince kadrajdan çıkar.
  const os = dik ? 2.1 : 3, kb = dik ? 760 : 900;
  if (p < .36 && uc) { const g = yum(ara(p, .292, .36)); kalemKoy(ctx, uc.x + g * 520, uc.y - g * 120, -.62 - g * .25, os, kb, (uc.yerde ? 0 : 5) + g * 60); }
  const gel = yum(ara(p, .782, .814)); if (gel > 0) {
    const hedef = uc || { x: cz[0][0], y: cz[0][1] + 20, yerde: false }, cik = yum(ara(p, .955, .985));
    kalemKoy(ctx, hedef.x + (1 - gel) * 560 + cik * 720, hedef.y + (1 - gel) * 240 + cik * 380, -.62, os, kb, (hedef.yerde ? 0 : 5) + (1 - gel) * 40 + cik * 40);
  }
}

/* Sayfadaki bölümler */
const secim = (s, k = document) => [...k.querySelectorAll(s)];
const perde = document.querySelector('.perde'), pc = perde.querySelector('canvas'), px = pc.getContext('2d'), sozler = secim('.soz', perde), esik = [.3, .5, .69, 1.01];
const kutuBolum = document.querySelector('.kutu'), ray = kutuBolum.querySelector('.ray'), gozler = secim('.goz', ray);
const katlar = secim('[data-hiz]'), deste = secim('.deste > li');
let W = 0, H = 0, hedefP = 0, simdiP = -1, bekliyor = false, dar = false;

function olc() {
  W = ROOT.clientWidth; H = window.innerHeight; const d = yogunluk();
  const k = perde.querySelector('.sahne'), w = k.clientWidth; dar = azalt.matches ? w < 700 : w < k.clientHeight * .9;
  const h = !azalt.matches ? k.clientHeight : Math.round(dar ? w / 560 * RESIM.dar : Math.min(w / 1240, 1.15) * RESIM.genis); pc.width = w * d; pc.height = h * d; pc.style.width = w + 'px'; pc.style.height = h + 'px';
  biten.clear(); simdiP = -1;
  gozler.forEach(g => gozCiz(g)); arkaCiz(); iste();
}
const ilerleme = b => { const r = b.getBoundingClientRect(), yol = r.height - H; return yol > 4 ? kis(-r.top / yol) : 0; };

function kare() {
  bekliyor = false; const y = window.scrollY;
  for (const k of katlar) { const ust = k.parentElement.closest('section').offsetTop; if (azalt.matches) k.style.transform = ''; else if (y < ust + H * 2.2) k.style.transform = `translate3d(0,${((y - ust) * Number(k.dataset.hiz)).toFixed(1)}px,0)`; }
  // Büyük sahne
  const r = perde.getBoundingClientRect(), yakin = r.top < H * 1.2 && r.bottom > -H * .2; hedefP = azalt.matches ? 1 : ilerleme(perde);
  if (yakin || simdiP < 0) {
    simdiP = simdiP < 0 || azalt.matches ? hedefP : simdiP + (hedefP - simdiP) * .22; if (Math.abs(hedefP - simdiP) < .0006) simdiP = hedefP;
    sahne(px, pc.width / yogunluk(), pc.height / yogunluk(), simdiP, dar, azalt.matches);
    const kacinci = esik.findIndex(e => simdiP < e); sozler.forEach((s, i) => s.classList.toggle('acik', i === kacinci)); if (simdiP !== hedefP) iste();
  }
  // Kalem kutusu yana kayar, ortaya gelen kalem yükselir.
  if (!azalt.matches) {
    const kp = ilerleme(kutuBolum), yol = Math.max(0, ray.scrollWidth - W); ray.style.transform = `translate3d(${(-yol * kp).toFixed(1)}px,0,0)`;
    for (const g of gozler) { const b = g.getBoundingClientRect(), u = Math.abs((b.left + b.width / 2) / W - .5) * 2; g.style.setProperty('--yuksel', yum(kis(1.25 - u)).toFixed(3)); }
    deste.forEach((li, i) => { const sonra = deste[i + 1]; if (!sonra) return; const t = kis(1 - (sonra.getBoundingClientRect().top - 40) / H); li.style.setProperty('--geri', t.toFixed(3)); });
  }
}
function iste() { if (!bekliyor) { bekliyor = true; requestAnimationFrame(kare); } }

// Kalem kutusunun bir gözü: kalem ve yazdığı çizgi.
function gozCiz(g) {
  const d = yogunluk(), { tur, renk, mark, en, koyu } = g.dataset, kt = g.querySelector('.kalem'), ct = g.querySelector('.iz'), kw = kt.clientWidth, kh = kt.clientHeight;
  kt.width = kw * d; kt.height = kh * d; const k = kt.getContext('2d'); k.scale(d, d); const olcek = kw / 26; k.translate((kw - 26 * olcek) / 2, 0); draw(k, tur, renk, { width: 26 * olcek, height: kh }, { scale: olcek, mark: mark || undefined, markAt: 31 });
  const w = ct.clientWidth, h = ct.clientHeight; ct.width = w * d; ct.height = h * d; const c = ct.getContext('2d'); c.scale(d, d); c.lineCap = 'round'; c.strokeStyle = renk; c.globalAlpha = Number(koyu);
  const q = []; for (let i = 0; i <= 90; i++) { const t = i / 90; q.push([12 + (w - 24) * t, h / 2 - Math.sin(t * Math.PI * 5) * h * .27 * (1 - .35 * t)]); }
  if (tur === 'marker') { c.lineWidth = Number(en); c.lineJoin = 'round'; c.beginPath(); q.forEach((a, i) => i ? c.lineTo(...a) : c.moveTo(...a)); c.stroke(); return; }
  const s = tuval(ct.width, ct.height), x = s.getContext('2d'); x.scale(d, d); x.lineCap = 'round'; x.strokeStyle = renk;
  for (let i = 1; i < q.length; i++) { const aci = Math.atan2(q[i][1] - q[i - 1][1], q[i][0] - q[i - 1][0]), t = i / 90; x.lineWidth = Number(en) * (tur === 'fountainPen' ? .45 + .9 * Math.abs(Math.sin(aci + .8)) : .82 + .3 * Math.sin(Math.PI * t) + .1 * Math.sin(i * 1.9)); x.beginPath(); x.moveTo(...q[i - 1]); x.lineTo(...q[i]); x.stroke(); }
  if (tur === 'pencil' || tur === 'crayon') { x.setTransform(1, 0, 0, 1, 0, 0); x.globalCompositeOperation = 'destination-out'; x.fillStyle = x.createPattern(dis, 'repeat'); x.fillRect(0, 0, s.width, s.height); }
  c.drawImage(s, 0, 0, w, h);
}

// Girişin arkasındaki soluk notlar ve öndeki kalem.
function arkaCiz() {
  const c = document.querySelector('.arka'), d = yogunluk(), w = c.clientWidth, h = c.clientHeight; if (!w) return; c.width = w * d; c.height = h * d; const x = c.getContext('2d'); x.setTransform(d, 0, 0, d, 0, 0);
  const s = w < 900 ? .8 : 1.25, yerler = w < 900 ? [[.05, .9], [.62, .5], [.05, .955]] : [[.05, .15], [.33, .1], [.6, .05], [.84, .07], [.04, .84], [.28, .92], null, [.55, .93], [.84, .92]];
  yerler.forEach((q, i) => q && yaz(x, 'arka' + i, 1, q[0] * w, q[1] * h, s, '#20242E', .15));
  const o = document.querySelector('.on-kalem'), ow = o.clientWidth, oh = o.clientHeight; o.width = ow * d; o.height = oh * d; const q = o.getContext('2d'); q.scale(d, d); kalemSonlu(q, ow, oh);
}

// Arkası görünen bir kurşun kalem: gövdenin sonunda iki halka ve yuvarlak lake uç.
function kalemSonlu(x, w, h) {
  const k = w / 26, m = w / 2, e = 7 * k, son = h - 15 * k, parlak = (renkler) => { const g = x.createLinearGradient(m - e, 0, m + e, 0); renkler.forEach(([t, c]) => g.addColorStop(t, c)); return g; };
  x.save(); x.beginPath(); x.rect(0, 0, w, son); x.clip(); draw(x, 'pencil', '#1F2430', { width: w, height: h }, { scale: k, mark: '2B', markAt: 36 }); x.restore();
  x.fillStyle = parlak([[0, '#8E7A3C'], [.3, '#F3E2A0'], [.55, '#D9BE66'], [1, '#7C6930']]); x.fillRect(m - e, son, e * 2, 2.2 * k);
  x.fillStyle = parlak([[0, '#16348F'], [.3, '#6E97F7'], [.55, '#2F63E6'], [1, '#122A74']]); x.beginPath(); x.roundRect(m - e, son + 2.2 * k, e * 2, 11.5 * k, [0, 0, 5.4 * k, 5.4 * k]); x.fill();
}

// Yüklenemeyen ekran görüntüsünün çerçevesi boş kalmasın.
document.querySelectorAll('.cihaz img').forEach(r => { const gizle = () => { r.closest('.cihaz').hidden = true; }; if (r.complete && !r.naturalWidth) gizle(); else r.addEventListener('error', gizle); });

const kopya = document.querySelector('[data-kopya]');
if (kopya) kopya.addEventListener('click', async () => { const once = kopya.textContent; try { await navigator.clipboard.writeText(kopya.dataset.kopya); kopya.textContent = 'Kopyalandı'; } catch { kopya.textContent = kopya.dataset.kopya; } setTimeout(() => { kopya.textContent = once; }, 2400); });

const bitis = document.querySelector('.bitis canvas');
if (bitis) new IntersectionObserver((e, o) => {
  if (!e[0].isIntersecting) return; o.disconnect(); const d = yogunluk(), w = bitis.clientWidth, h = bitis.clientHeight, x = bitis.getContext('2d'); bitis.width = w * d; bitis.height = h * d;
  const s = Math.min(w / (Y.bitis.w + 24), h / (Y.bitis.h + 20)), bas = performance.now(), sure = azalt.matches ? 1 : 2600;
  const ciz = t => { const k = kis((t - bas) / sure); x.setTransform(d, 0, 0, d, 0, 0); x.clearRect(0, 0, w, h); yaz(x, 'bitis', azalt.matches ? 1 : .02 + .98 * yum(k), (w - Y.bitis.w * s) / 2, (h - Y.bitis.h * s) / 2, s, '#20242E'); if (k < 1) requestAnimationFrame(ciz); }; requestAnimationFrame(ciz);
}, { threshold: .6 }).observe(bitis);

const kurBolum = document.querySelector('.kur'), kurBag = document.querySelector('.ust-kur');
if (kurBolum && kurBag) new IntersectionObserver(e => kurBag.classList.toggle('sakla', e[0].isIntersecting || e[0].boundingClientRect.top < 0), { rootMargin: '0px 0px -30% 0px' }).observe(kurBolum);

addEventListener('scroll', iste, { passive: true }); addEventListener('resize', olc); azalt.addEventListener('change', olc);
(document.fonts ? document.fonts.load('500 20px Archivo').catch(() => 0).then(() => document.fonts.ready) : Promise.resolve()).then(olc); olc();
ROOT.classList.add('hazir');
window.__sahne = p => { simdiP = hedefP = p; sahne(px, pc.width / yogunluk(), pc.height / yogunluk(), p, dar, azalt.matches); };
})();
