// ÇAKIR — Video çözüm: senaryo (JSON) + ses → 1280×720 MP4.
// Görünüm: krem zemin, bordo çizgiler, kırmızı/mavi vurgu; şekil yavaşça çizilir, formüller yazılarak gelir.
// Kodlama: WebCodecs (H.264 + AAC/Opus) ile hızlı; olmazsa MediaRecorder ile gerçek zamanlı kayıt.
import { Muxer, ArrayBufferTarget } from "./lib/mp4-muxer.mjs";

const W = 1280, H = 720, FPS = 30, RATE = 48000;
const C = {
  bg: "#ece7dc", ink: "#3a3634", bordo: "#8a4e44", red: "#d5433c", blue: "#3d74c5",
  grey: "#9a928a", soft: "#6d6660", card: "#ffffff",
};
const SERIF = '"Times New Roman", Times, Georgia, serif';
const SANS = '-apple-system, "Segoe UI", Roboto, Helvetica, Arial, sans-serif';

const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
const ease = (x) => { x = clamp(x); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const easeOut = (x) => 1 - Math.pow(1 - clamp(x), 3);
const lerp = (a, b, t) => a + (b - a) * t;

// ------------------------------------------------------------------ zaman çizelgesi

const LEAD = 0.2; // her bölümün başında sessizlik

// lines: [{key, pcm: Float32Array}] → segment listesi ve tek parça ses
function timeline(scene, pcm) {
  const segs = [];
  let t = 0;
  const add = (kind, key, extra = {}, gapAfter = 0.45, minDur = 0) => {
    const a = pcm[key];
    const len = a ? a.length / RATE : 0;
    const d = Math.max(minDur, LEAD + len + gapAfter);
    segs.push({ kind, key, t0: t, t1: t + d, say: extra.say ?? "", ...extra });
    t += d;
  };
  add("hook", "hook", { say: scene.hook.say }, 0.5, 3.5);
  add("question", "question", { say: scene.question.say }, 2.2, 4.5); // düşünme payı
  if (scene.figure) add("figure", "figure", { say: scene.figure.say || "" }, 0.6, 3.2);
  scene.steps.forEach((s, i) => add("step", "step" + i, { say: s.say, i }, 0.55, 2.2));
  add("answer", "answer", { say: scene.answer.say }, 0.8, 2.8);
  if (scene.rule && scene.rule.text) add("rule", "rule", { say: scene.rule.say }, 0.9, 3.2);
  add("end", "-", {}, 0, 1.4);
  const total = t;
  const audio = new Float32Array(Math.ceil(total * RATE) + RATE);
  for (const s of segs) {
    const a = pcm[s.key];
    if (a) audio.set(a, Math.round((s.t0 + LEAD) * RATE));
  }
  return { segs, total, audio };
}

// ------------------------------------------------------------------ çizim yardımcıları

function wrap(ctx, text, maxW) {
  const words = String(text).split(/\s+/);
  const lines = [];
  let cur = "";
  for (const w of words) {
    const tryL = cur ? cur + " " + w : w;
    if (ctx.measureText(tryL).width > maxW && cur) { lines.push(cur); cur = w; } else cur = tryL;
  }
  if (cur) lines.push(cur);
  return lines;
}

function fitFont(ctx, text, family, size, min, maxW, weight = "") {
  let s = size;
  for (; s > min; s -= 2) {
    ctx.font = `${weight} ${s}px ${family}`;
    if (ctx.measureText(text).width <= maxW) break;
  }
  ctx.font = `${weight} ${s}px ${family}`;
  return s;
}

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

// Metni soldan sağa "yazılarak" gösterir (p: 0..1)
function revealText(ctx, text, x, y, p, align = "left") {
  const w = ctx.measureText(text).width;
  const x0 = align === "center" ? x - w / 2 : x;
  ctx.save();
  ctx.beginPath();
  ctx.rect(x0 - 4, y - 80, (w + 8) * easeOut(p), 120);
  ctx.clip();
  ctx.textAlign = "left";
  ctx.fillText(text, x0, y);
  ctx.restore();
  // kalem ucu
  if (p > 0 && p < 1) {
    ctx.save();
    ctx.globalAlpha = 0.5;
    ctx.fillRect(x0 + w * easeOut(p), y - 28, 2, 34);
    ctx.restore();
  }
}

// ------------------------------------------------------------------ şekil

function prepFigure(fig) {
  if (!fig || !fig.points) return null;
  const names = Object.keys(fig.points).filter((k) => Array.isArray(fig.points[k]) && fig.points[k].length >= 2);
  if (names.length < 2) return null;
  let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
  const consider = (x, y) => { minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y); };
  for (const n of names) consider(+fig.points[n][0], +fig.points[n][1]);
  for (const c of fig.circles || []) {
    const o = fig.points[c.c];
    if (o) { consider(o[0] - c.r, o[1] - c.r); consider(o[0] + c.r, o[1] + c.r); }
  }
  const box = { x: 70, y: 86, w: 540, h: 470 };
  const sw = Math.max(1e-6, maxX - minX), sh = Math.max(1e-6, maxY - minY);
  const k = Math.min(box.w / sw, box.h / sh);
  const ox = box.x + (box.w - sw * k) / 2, oy = box.y + (box.h - sh * k) / 2;
  const P = {};
  for (const n of names) P[n] = [ox + (+fig.points[n][0] - minX) * k, oy + (maxY - +fig.points[n][1]) * k];
  let cx = 0, cy = 0;
  for (const n of names) { cx += P[n][0]; cy += P[n][1]; }
  cx /= names.length; cy /= names.length;
  const segs = (fig.segments || []).filter(([a, b]) => P[a] && P[b]);
  // Nokta adı: o noktaya gelen çizgiler arasındaki en geniş boşluğa yazılır (çizgilerin üstüne binmesin)
  const labelDir = {};
  for (const n of names) {
    const angs = [];
    for (const [a, b] of segs) {
      if (a === n || b === n) {
        const o = P[a === n ? b : a];
        angs.push(Math.atan2(o[1] - P[n][1], o[0] - P[n][0]));
      }
    }
    if (!angs.length) {
      labelDir[n] = norm([P[n][0] - cx, P[n][1] - cy], [0, -1]);
      continue;
    }
    angs.sort((p, q) => p - q);
    let best = -1, at = 0;
    for (let i = 0; i < angs.length; i++) {
      const a0 = angs[i], a1 = i + 1 < angs.length ? angs[i + 1] : angs[0] + 2 * Math.PI;
      if (a1 - a0 > best) { best = a1 - a0; at = (a0 + a1) / 2; }
    }
    labelDir[n] = [Math.cos(at), Math.sin(at)];
  }
  return {
    labelDir,
    P, names, cx, cy, k, segs,
    labels: (fig.labels || []).filter((l) => P[l.a] && P[l.b]),
    right: (fig.right || []).filter((r) => r.length === 3 && r.every((n) => P[n])),
    circles: (fig.circles || []).filter((c) => P[c.c]).map((c) => ({ ...c, R: c.r * k })),
  };
}

function strokeSeg(ctx, a, b, p) {
  ctx.beginPath();
  ctx.moveTo(a[0], a[1]);
  ctx.lineTo(lerp(a[0], b[0], p), lerp(a[1], b[1], p));
  ctx.stroke();
}

function drawFigure(ctx, F, p, alpha = 1) {
  // p: 0..1 çizim ilerlemesi (kenarlar sırayla, sonra çember, etiketler)
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  const n = F.segs.length + F.circles.length;
  const per = n ? 0.75 / n : 0.75;
  ctx.strokeStyle = C.bordo;
  ctx.lineWidth = 4;
  F.segs.forEach(([a, b], i) => {
    const q = clamp((p - i * per) / per);
    if (q > 0) strokeSeg(ctx, F.P[a], F.P[b], ease(q));
  });
  F.circles.forEach((c, j) => {
    const i = F.segs.length + j;
    const q = clamp((p - i * per) / per);
    if (q <= 0) return;
    const o = F.P[c.c];
    ctx.beginPath();
    ctx.arc(o[0], o[1], c.R, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * ease(q));
    ctx.stroke();
  });
  // dik açı işaretleri
  const qa = clamp((p - 0.7) / 0.2);
  if (qa > 0) {
    ctx.globalAlpha = alpha * qa;
    ctx.lineWidth = 2.5;
    for (const [a, o, b] of F.right) {
      const O = F.P[o], A = F.P[a], B = F.P[b];
      const u = norm([A[0] - O[0], A[1] - O[1]]), v = norm([B[0] - O[0], B[1] - O[1]]);
      const s = 18;
      ctx.beginPath();
      ctx.moveTo(O[0] + u[0] * s, O[1] + u[1] * s);
      ctx.lineTo(O[0] + u[0] * s + v[0] * s, O[1] + u[1] * s + v[1] * s);
      ctx.lineTo(O[0] + v[0] * s, O[1] + v[1] * s);
      ctx.stroke();
    }
  }
  // noktalar ve adları
  const ql = clamp((p - 0.15) / 0.5);
  if (ql > 0) {
    ctx.globalAlpha = alpha * ql;
    ctx.fillStyle = C.ink;
    ctx.font = `italic 30px ${SERIF}`;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    for (const nme of F.names) {
      const [x, y] = F.P[nme];
      ctx.beginPath();
      ctx.arc(x, y, 4.5, 0, Math.PI * 2);
      ctx.fill();
      const d = F.labelDir[nme];
      const r = F.right.some((q) => q[1] === nme) ? 34 : 24; // dik açı işareti varsa biraz daha uzağa
      ctx.fillText(nme, x + d[0] * r, y + d[1] * r);
    }
  }
  // uzunluk etiketleri
  const qt = clamp((p - 0.75) / 0.25);
  if (qt > 0) {
    ctx.globalAlpha = alpha * qt;
    ctx.fillStyle = C.bordo;
    ctx.font = `600 26px ${SERIF}`;
    for (const l of F.labels) {
      const A = F.P[l.a], B = F.P[l.b];
      const m = [(A[0] + B[0]) / 2, (A[1] + B[1]) / 2];
      let nrm = norm([-(B[1] - A[1]), B[0] - A[0]]);
      if ((m[0] - F.cx) * nrm[0] + (m[1] - F.cy) * nrm[1] < 0) nrm = [-nrm[0], -nrm[1]];
      ctx.fillText(l.text, m[0] + nrm[0] * 22, m[1] + nrm[1] * 22);
    }
  }
  ctx.restore();
}

function norm(v, fallback = [1, 0]) {
  const l = Math.hypot(v[0], v[1]);
  return l < 1e-6 ? fallback : [v[0] / l, v[1] / l];
}

function drawHighlight(ctx, F, step, p, alpha) {
  if (!F || !step) return;
  const col = step.color === "blue" ? C.blue : C.red;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.lineCap = "round";
  ctx.strokeStyle = col;
  for (const [a, b] of step.hl || []) {
    if (!F.P[a] || !F.P[b]) continue;
    ctx.lineWidth = 12;
    ctx.globalAlpha = alpha * 0.18;
    strokeSeg(ctx, F.P[a], F.P[b], ease(p));
    ctx.lineWidth = 5;
    ctx.globalAlpha = alpha;
    strokeSeg(ctx, F.P[a], F.P[b], ease(p));
  }
  for (const n of step.pts || []) {
    const P = F.P[n];
    if (!P) continue;
    ctx.globalAlpha = alpha * (0.6 + 0.4 * Math.sin(p * Math.PI));
    ctx.lineWidth = 3;
    ctx.beginPath();
    ctx.arc(P[0], P[1], 10 + 8 * easeOut(p), 0, Math.PI * 2);
    ctx.stroke();
  }
  ctx.restore();
}

// ------------------------------------------------------------------ sahne

function makeDrawer(scene, img, tl) {
  const F = prepFigure(scene.figure);
  const segs = tl.segs;
  const segOf = (t) => segs.find((s) => t >= s.t0 && t < s.t1) || segs[segs.length - 1];
  const first = (kind) => segs.find((s) => s.kind === kind);
  const stepSegs = segs.filter((s) => s.kind === "step");
  const qSeg = first("question"), aSeg = first("answer"), rSeg = first("rule"), fSeg = first("figure");
  const hookSeg = first("hook");

  // Soru görseli yerleşimi
  const fitImg = (bw, bh) => {
    const k = Math.min(bw / img.width, bh / img.height, 2.2);
    return [img.width * k, img.height * k];
  };
  const [bigW, bigH] = fitImg(1100, 520);
  const [sideW, sideH] = fitImg(560, 540);

  const rightX = F ? 680 : 680;

  return function draw(ctx, t) {
    const s = segOf(t);
    ctx.fillStyle = C.bg;
    ctx.fillRect(0, 0, W, H);

    // ---- başlık / merak
    if (t < qSeg.t0 + 0.8) {
      const fade = t < qSeg.t0 ? 1 : 1 - clamp((t - qSeg.t0) / 0.8);
      const p = (t - hookSeg.t0) / Math.max(1, hookSeg.t1 - hookSeg.t0 - 0.5);
      ctx.save();
      ctx.globalAlpha = fade;
      ctx.fillStyle = C.bordo;
      ctx.font = `700 22px ${SANS}`;
      ctx.textAlign = "center";
      ctx.textBaseline = "alphabetic";
      ctx.globalAlpha = fade * clamp(t / 0.6);
      ctx.fillText((scene.title || "").toLocaleUpperCase("tr-TR"), W / 2, 230);
      ctx.globalAlpha = fade;
      ctx.fillStyle = C.ink;
      ctx.font = `600 44px ${SERIF}`;
      const lines = wrap(ctx, scene.hook.show || scene.hook.say, 980);
      lines.slice(0, 3).forEach((ln, i) => revealText(ctx, ln, W / 2, 320 + i * 58, clamp(p * lines.length - i), "center"));
      ctx.strokeStyle = C.bordo;
      ctx.lineWidth = 3;
      const lw = 260 * ease(clamp((t - 0.3) / 1.2));
      ctx.beginPath();
      ctx.moveTo(W / 2 - lw / 2, 262);
      ctx.lineTo(W / 2 + lw / 2, 262);
      ctx.stroke();
      ctx.restore();
    }

    // ---- soru görseli
    const qStart = qSeg.t0;
    const qEnd = fSeg ? fSeg.t0 : (stepSegs[0] ? stepSegs[0].t0 : qSeg.t1);
    if (t >= qStart) {
      let x, y, w, h, a = 1;
      const pin = easeOut((t - qStart) / 0.9);
      const bx = (W - bigW) / 2, by = 70 + (540 - bigH) / 2;
      if (t < qEnd) {
        const sc = lerp(0.95, 1, pin);
        w = bigW * sc; h = bigH * sc;
        x = bx + (bigW - w) / 2; y = by + (bigH - h) / 2;
        a = pin;
      } else if (!F) {
        // şekil yoksa soru solda kalır
        const m = ease((t - qEnd) / 0.9);
        const sx = 40 + (560 - sideW) / 2, sy = 90 + (540 - sideH) / 2;
        x = lerp(bx, sx, m); y = lerp(by, sy, m); w = lerp(bigW, sideW, m); h = lerp(bigH, sideH, m);
      } else {
        // şekil varsa soru küçülüp kaybolur, yerine şekil çizilir
        const m = ease((t - qEnd) / 0.8);
        a = 1 - m;
        w = bigW * lerp(1, 0.6, m); h = bigH * lerp(1, 0.6, m);
        x = lerp(bx, 60, m); y = lerp(by, 80, m);
      }
      if (a > 0.01) {
        ctx.save();
        ctx.globalAlpha = a;
        ctx.shadowColor = "rgba(0,0,0,0.18)";
        ctx.shadowBlur = 18;
        ctx.fillStyle = C.card;
        roundRect(ctx, x - 12, y - 12, w + 24, h + 24, 14);
        ctx.fill();
        ctx.shadowBlur = 0;
        ctx.drawImage(img, x, y, w, h);
        ctx.restore();
      }
    }

    // ---- şekil
    if (F && fSeg && t >= fSeg.t0) {
      const p = clamp((t - fSeg.t0 - 0.4) / Math.max(1.5, (fSeg.t1 - fSeg.t0) * 0.8));
      const fadeEnd = aSeg && t > (rSeg ? rSeg.t0 : 1e9) ? 1 - clamp((t - rSeg.t0) / 0.8) * 0.75 : 1;
      drawFigure(ctx, F, p, fadeEnd);
    }

    // ---- adımlar: vurgu + formüller
    const cur = stepSegs.findIndex((x) => t >= x.t0 && t < x.t1);
    const doneUpTo = t >= (aSeg ? aSeg.t0 : Infinity) ? stepSegs.length - 1 : cur;
    if (F) {
      stepSegs.forEach((x) => {
        if (t < x.t0) return;
        const st = scene.steps[x.i];
        const p = clamp((t - x.t0) / 0.9);
        const after = t >= x.t1 ? clamp((t - x.t1) / 0.6) : 0;
        const alpha = 1 - after * 0.85;
        if (alpha > 0.02) drawHighlight(ctx, F, st, p, alpha);
      });
    }
    const shown = stepSegs.filter((x) => t >= x.t0 && scene.steps[x.i].write);
    if (shown.length) {
      const slot = 70, top = 150;
      const answerOn = aSeg && t >= aSeg.t0;
      const bottom = 470; // altında cevap kutusu var
      const n = shown.length;
      const scrollFor = (k) => Math.max(0, top + (k - 1) * slot - bottom);
      const lastP = ease((t - shown[n - 1].t0) / 0.6);
      const scroll = lerp(scrollFor(n - 1), scrollFor(n), lastP);
      const answerDim = answerOn ? clamp((t - aSeg.t0) / 0.6) : 0;
      shown.forEach((x, j) => {
        const st = scene.steps[x.i];
        const yy = top + j * slot - scroll;
        if (yy < 100) return;
        const isNew = j === n - 1;
        const a = clamp((yy - 100) / 50);
        ctx.save();
        ctx.globalAlpha = a * (1 - 0.45 * answerDim);
        const age = n - 1 - j;
        ctx.fillStyle = isNew && t < x.t1 ? (st.color === "blue" ? C.blue : C.ink) : age <= 1 ? C.ink : C.grey;
        fitFont(ctx, st.write, SERIF, 38, 20, 560);
        ctx.textBaseline = "alphabetic";
        if (isNew) revealText(ctx, st.write, rightX, yy, clamp((t - x.t0 - 0.35) / Math.min(1.6, Math.max(0.8, (x.t1 - x.t0) * 0.45))));
        else ctx.fillText(st.write, rightX, yy);
        ctx.restore();
      });
      // adım sayacı
      if (cur >= 0 && !(aSeg && t >= aSeg.t0)) {
        ctx.save();
        ctx.fillStyle = C.bordo;
        ctx.font = `800 16px ${SANS}`;
        ctx.textAlign = "left";
        ctx.fillText(`ADIM ${stepSegs[cur].i + 1} / ${scene.steps.length}`, rightX, 70);
        ctx.restore();
      }
    }
    void doneUpTo;

    // ---- cevap
    if (aSeg && t >= aSeg.t0) {
      const p = easeOut((t - aSeg.t0 - 0.2) / 0.7);
      const fade = rSeg && t >= rSeg.t0 ? 1 - clamp((t - rSeg.t0) / 0.6) : 1;
      const bw = 380, bh = 120;
      const cx = rightX + 280, cy = 560;
      const sc = lerp(0.7, 1, p) + 0.06 * Math.sin(clamp(p) * Math.PI);
      ctx.save();
      ctx.globalAlpha = clamp(p) * fade;
      ctx.translate(cx, cy);
      ctx.scale(sc, sc);
      ctx.strokeStyle = C.red;
      ctx.lineWidth = 4;
      ctx.fillStyle = "rgba(213,67,60,0.06)";
      roundRect(ctx, -bw / 2, -bh / 2, bw, bh, 18);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = C.red;
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      const label = scene.answer.letter ? `Cevap: ${scene.answer.letter}` : "Cevap";
      ctx.font = `800 44px ${SANS}`;
      ctx.fillText(label, 0, scene.answer.value ? -16 : 0);
      if (scene.answer.value) {
        fitFont(ctx, scene.answer.value, SERIF, 32, 18, bw - 30, "600");
        ctx.fillText(scene.answer.value, 0, 30);
      }
      ctx.restore();
    }

    // ---- kural
    if (rSeg && t >= rSeg.t0) {
      const p = easeOut((t - rSeg.t0) / 0.7);
      ctx.save();
      ctx.globalAlpha = p * 0.92;
      ctx.fillStyle = C.bg;
      ctx.fillRect(0, 0, W, H);
      ctx.globalAlpha = p;
      ctx.fillStyle = C.blue;
      ctx.font = `800 22px ${SANS}`;
      ctx.textAlign = "center";
      ctx.fillText("AKLINDA KALSIN", W / 2, 250);
      ctx.strokeStyle = C.blue;
      ctx.lineWidth = 3;
      const lw = 200 * ease((t - rSeg.t0) / 1.0);
      ctx.beginPath();
      ctx.moveTo(W / 2 - lw / 2, 272);
      ctx.lineTo(W / 2 + lw / 2, 272);
      ctx.stroke();
      ctx.fillStyle = C.ink;
      ctx.font = `600 40px ${SERIF}`;
      const lines = wrap(ctx, scene.rule.text, 1000).slice(0, 4);
      const rp = (t - rSeg.t0 - 0.3) / Math.max(1, (rSeg.t1 - rSeg.t0) * 0.6);
      lines.forEach((ln, i) => revealText(ctx, ln, W / 2, 340 + i * 54, clamp(rp * lines.length - i), "center"));
      ctx.restore();
    }

    // ---- altyazı (söylenen cümle)
    if (s.say && s.kind !== "end") {
      const local = t - s.t0;
      const a = clamp(local / 0.4) * clamp((s.t1 - t) / 0.3);
      ctx.save();
      ctx.globalAlpha = a * 0.9;
      ctx.fillStyle = C.soft;
      ctx.font = `500 22px ${SANS}`;
      ctx.textAlign = "center";
      const lines = wrap(ctx, s.say, 1100).slice(0, 2);
      lines.forEach((ln, i) => ctx.fillText(ln, W / 2, H - 46 - (lines.length - 1 - i) * 28));
      ctx.restore();
    }

    // ---- ilerleme çubuğu + imza
    ctx.fillStyle = "rgba(138,78,68,0.15)";
    ctx.fillRect(0, H - 5, W, 5);
    ctx.fillStyle = C.bordo;
    ctx.fillRect(0, H - 5, W * clamp(t / tl.total), 5);
    ctx.save();
    ctx.globalAlpha = 0.35;
    ctx.fillStyle = C.bordo;
    ctx.font = `800 15px ${SANS}`;
    ctx.textAlign = "right";
    ctx.fillText("Ç A K I R", W - 24, 32);
    ctx.restore();

    if (s.kind === "end") {
      const p = clamp((t - s.t0) / 0.8);
      ctx.save();
      ctx.globalAlpha = p * 0.5;
      ctx.fillStyle = C.bg;
      ctx.fillRect(0, 0, W, H - 5);
      ctx.restore();
    }
  };
}

// ------------------------------------------------------------------ kodlama

export function chooseMode() {
  const ua = navigator.userAgent;
  const apple = /iPad|iPhone|iPod|Macintosh/.test(ua) && !/Chrome|CriOS|Android/.test(ua);
  const mr = typeof MediaRecorder !== "undefined" && MediaRecorder.isTypeSupported && MediaRecorder.isTypeSupported("video/mp4");
  return { apple, mr, wc: typeof VideoEncoder !== "undefined" };
}

async function pickVideoCodec() {
  for (const codec of ["avc1.42001f", "avc1.4d0028", "avc1.640028"]) {
    try {
      const cfg = { codec, width: W, height: H, bitrate: 1_600_000, framerate: FPS, avc: { format: "avc" } };
      if ((await VideoEncoder.isConfigSupported(cfg)).supported) return cfg;
    } catch {}
  }
  return null;
}

async function pickAudioCodec(allowOpus) {
  if (typeof AudioEncoder === "undefined") return null;
  const list = [["mp4a.40.2", "aac"]];
  if (allowOpus) list.push(["opus", "opus"]);
  for (const [codec, name] of list) {
    try {
      const cfg = { codec, sampleRate: RATE, numberOfChannels: 1, bitrate: 96000 };
      if ((await AudioEncoder.isConfigSupported(cfg)).supported) return { cfg, name };
    } catch {}
  }
  return null;
}

async function encodeOffline(draw, tl, canvas, vcfg, acodec, onProgress) {
  const ctx = canvas.getContext("2d");
  const muxer = new Muxer({
    target: new ArrayBufferTarget(),
    video: { codec: "avc", width: W, height: H, frameRate: FPS },
    audio: { codec: acodec.name, sampleRate: RATE, numberOfChannels: 1 },
    fastStart: "in-memory",
    firstTimestampBehavior: "offset",
  });
  let err = null;
  const venc = new VideoEncoder({ output: (c, m) => muxer.addVideoChunk(c, m), error: (e) => { err = e; } });
  venc.configure(vcfg);
  const aenc = new AudioEncoder({ output: (c, m) => muxer.addAudioChunk(c, m), error: (e) => { err = e; } });
  aenc.configure(acodec.cfg);

  // ses
  const N = Math.round(tl.total * RATE);
  const block = 4800;
  for (let i = 0; i < N; i += block) {
    const n = Math.min(block, N - i);
    const data = tl.audio.slice(i, i + n);
    const ad = new AudioData({ format: "f32-planar", sampleRate: RATE, numberOfFrames: n, numberOfChannels: 1, timestamp: Math.round((i / RATE) * 1e6), data });
    aenc.encode(ad);
    ad.close();
  }

  // görüntü
  const frames = Math.ceil(tl.total * FPS);
  for (let i = 0; i < frames; i++) {
    if (err) throw err;
    draw(ctx, i / FPS);
    const vf = new VideoFrame(canvas, { timestamp: Math.round((i * 1e6) / FPS), duration: Math.round(1e6 / FPS) });
    venc.encode(vf, { keyFrame: i % (FPS * 3) === 0 });
    vf.close();
    if (i % 10 === 0) {
      onProgress(i / frames);
      while (venc.encodeQueueSize > 6) await new Promise((r) => setTimeout(r, 5));
      await new Promise((r) => setTimeout(r, 0));
    }
  }
  await venc.flush();
  await aenc.flush();
  if (err) throw err;
  muxer.finalize();
  return new Blob([muxer.target.buffer], { type: "video/mp4" });
}

async function encodeRealtime(draw, tl, canvas, actx, onProgress) {
  const ctx = canvas.getContext("2d");
  const mime = ["video/mp4;codecs=avc1.42E01E,mp4a.40.2", "video/mp4", "video/webm;codecs=vp9,opus", "video/webm"].find((m) => MediaRecorder.isTypeSupported(m)) || "";
  if (actx.state !== "running") { try { await actx.resume(); } catch {} }
  const buf = actx.createBuffer(1, tl.audio.length, RATE);
  buf.copyToChannel(tl.audio, 0);
  const src = actx.createBufferSource();
  src.buffer = buf;
  const dest = actx.createMediaStreamDestination();
  src.connect(dest);
  draw(ctx, 0);
  const stream = new MediaStream([...canvas.captureStream(FPS).getVideoTracks(), ...dest.stream.getAudioTracks()]);
  const rec = new MediaRecorder(stream, mime ? { mimeType: mime, videoBitsPerSecond: 2_000_000 } : {});
  const parts = [];
  rec.ondataavailable = (e) => e.data.size && parts.push(e.data);
  const done = new Promise((r) => (rec.onstop = r));
  rec.start(1000);
  const t0 = actx.currentTime + 0.05;
  src.start(t0);
  await new Promise((resolve) => {
    const tick = () => {
      const t = actx.currentTime - t0;
      draw(ctx, Math.max(0, t));
      onProgress(clamp(t / tl.total));
      if (t >= tl.total) return resolve();
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  rec.stop();
  await done;
  stream.getTracks().forEach((tr) => tr.stop());
  return new Blob(parts, { type: (mime || "video/webm").split(";")[0] });
}

function loadImage(url) {
  return new Promise((res, rej) => {
    const im = new Image();
    im.onload = () => res(im);
    im.onerror = rej;
    im.src = url;
  });
}

// scene: Dart'tan gelen senaryo; synth(text) → Float32Array (48 kHz)
export async function makeVideo(scene, imageUrl, synth, { actx, onProgress = () => {}, canvas, force } = {}) {
  const img = await loadImage(imageUrl);
  const texts = { hook: scene.hook.say, question: scene.question.say, answer: scene.answer.say };
  if (scene.figure && scene.figure.say) texts.figure = scene.figure.say;
  scene.steps.forEach((s, i) => (texts["step" + i] = s.say));
  if (scene.rule && scene.rule.text) texts.rule = scene.rule.say;
  const keys = Object.keys(texts);
  const pcm = {};
  for (let i = 0; i < keys.length; i++) {
    onProgress("ses", i / keys.length);
    pcm[keys[i]] = await synth(texts[keys[i]]);
  }
  const tl = timeline(scene, pcm);
  const draw = makeDrawer(scene, img, tl);
  canvas.width = W;
  canvas.height = H;
  const mode = chooseMode();
  const vcfg = mode.wc ? await pickVideoCodec() : null;
  // Apple'da AAC kodlayıcı yoksa Safari'nin kendi MP4 kaydı daha uyumlu
  const acodec = vcfg ? await pickAudioCodec(!(mode.apple && mode.mr)) : null;
  let blob;
  const useOffline = force ? force === "offline" : vcfg && acodec;
  if (useOffline && vcfg && acodec) {
    blob = await encodeOffline(draw, tl, canvas, vcfg, acodec, (p) => onProgress("video", p));
  } else {
    if (!actx) throw new Error("ses bağlamı yok");
    blob = await encodeRealtime(draw, tl, canvas, actx, (p) => onProgress("kayit", p));
  }
  onProgress("bitti", 1);
  return { blob, seconds: tl.total };
}

// Test / önizleme için: belirli bir andaki kareyi çiz
export async function previewFrames(scene, imageUrl, synth, times, canvas) {
  const img = await loadImage(imageUrl);
  const pcm = {};
  const texts = { hook: scene.hook.say, question: scene.question.say, answer: scene.answer.say };
  if (scene.figure && scene.figure.say) texts.figure = scene.figure.say;
  scene.steps.forEach((s, i) => (texts["step" + i] = s.say));
  if (scene.rule && scene.rule.text) texts.rule = scene.rule.say;
  for (const k of Object.keys(texts)) pcm[k] = synth ? await synth(texts[k]) : new Float32Array(Math.round(texts[k].length * 0.07 * RATE));
  const tl = timeline(scene, pcm);
  const draw = makeDrawer(scene, img, tl);
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext("2d");
  const out = [];
  for (const t of times) {
    draw(ctx, t < 0 ? tl.total + t : t);
    out.push(canvas.toDataURL("image/jpeg", 0.85));
  }
  return { frames: out, segs: tl.segs.map((s) => [s.kind, +s.t0.toFixed(2)]), total: tl.total };
}
