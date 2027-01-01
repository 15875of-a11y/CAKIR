// Analiz PDF'inin kapağı ve çakır kuşu çizimleri.
// Kapak süs değil, veridir: her yıldız bir çalışma oturumu (sağa bugüne, yukarı geceye gider), altın yıldızlar
// en uzun seri, arkadaki sıradağ haftalık süre, patika ilk kayıttan YKS gününe giden yol.
import 'dart:math' as math;

import 'package:pdf/pdf.dart';

import '../util.dart';
import 'facts.dart';
import 'kit.dart';

/// Süzülen çakır kuşu (100×44 birim).
const hawkFly =
    'M50 9C52.2 9 53.8 10.6 54.1 13.2C58 11.4 66 5.6 74.5 5.6C84.5 5.6 93.5 10.8 99.4 18.2L92.8 17.2L96.2 22.4L89.2 19.7L91 25.4L84 21.7L84.8 27.4L78 23.4'
    'C71.5 25.2 63 25.6 57.2 28C56.4 31.2 58 35.2 60 39.4C55.2 41.6 44.8 41.6 40 39.4C42 35.2 43.6 31.2 42.8 28C37 25.6 28.5 25.2 22 23.4L15.2 27.4L16 21.7L9 25.4L10.8 19.7L3.8 22.4L7.2 17.2L.6 18.2'
    'C6.5 10.8 15.5 5.6 25.5 5.6C34 5.6 42 11.4 45.9 13.2C46.2 10.6 47.8 9 50 9Z';

/// Koçun yüzü: önden çakır kuşu, yuvarlak zeminde.
void hawkFace(Pen p, double x, double y, double d, {PdfColor? bg, bool ring = true}) {
  final s = d / 100;
  void sh(String path, PdfColor c) => p.svg(path, x, y, d, vb: 100, fill: c);
  p.circle(x + d / 2, y + d / 2, d / 2, fill: bg ?? hx(0xDDE9FC));
  // gövde
  sh('M14 86C18 70 30 62 50 62C70 62 82 70 86 86C77 95 64 100 50 100C36 100 23 95 14 86Z', hx(0x3F4F70));
  sh('M34 78C38 70 44 68 50 68C56 68 62 70 66 78C67 88 60 97 50 98C40 97 33 88 34 78Z', hx(0xF1ECE0));
  for (final (a, b) in const [(42, 80), (50, 83), (58, 80), (46, 89), (54, 89)]) {
    p.poly([PdfPoint(x + (a - 2.6) * s, y + b * s), PdfPoint(x + a * s, y + (b + 2.6) * s), PdfPoint(x + (a + 2.6) * s, y + b * s)], stroke: hx(0x8A93A8), sw: 1.5 * s);
  }
  // baş
  sh('M17 47C17 26 31 12 50 12C69 12 83 26 83 47C83 63 69 75 50 75C31 75 17 63 17 47Z', hx(0x46587D));
  sh('M17 47C17 26 31 12 50 12C69 12 83 26 83 47C76 36 64 31 50 31C36 31 24 36 17 47Z', hx(0x35446A));
  sh('M26 55C29 45 40 43 47.5 50L50 54L52.5 50C60 43 71 45 74 55C74 66 64 74 50 74C36 74 26 66 26 55Z', hx(0xF6F2E8));
  // beyaz kaş
  sh('M18.5 41C27 32.5 39.5 34 47.5 45L43.8 47.2C37 40.2 28 39.6 19 45.6Z', hx(0xFFFFFF));
  sh('M81.5 41C73 32.5 60.5 34 52.5 45L56.2 47.2C63 40.2 72 39.6 81 45.6Z', hx(0xFFFFFF));
  // gözler
  for (final cx in const [35.0, 65.0]) {
    p
      ..circle(x + cx * s, y + 51.5 * s, 8.6 * s, fill: hx(0x1C2540))
      ..circle(x + cx * s, y + 51.5 * s, 7.3 * s, fill: hx(0xF6B52E))
      ..circle(x + cx * s, y + 51.5 * s, 4.1 * s, fill: hx(0x141B30))
      ..circle(x + (cx + 1.9) * s, y + 49.3 * s, 1.5 * s, fill: white);
  }
  sh('M24 45.5C30 41.5 39 42.2 45 49.2L42.6 50.2C37 45.4 31 45 25.6 48.4Z', hx(0x35446A));
  sh('M76 45.5C70 41.5 61 42.2 55 49.2L57.4 50.2C63 45.4 69 45 74.4 48.4Z', hx(0x35446A));
  // gaga
  sh('M43.6 56.5C45.4 52.4 54.6 52.4 56.4 56.5C57.6 62.5 54.4 68.6 50 73.5C45.6 68.6 42.4 62.5 43.6 56.5Z', hx(0xF2A72B));
  sh('M46.4 64.5C48.4 66.4 51.6 66.4 53.6 64.5C52.8 68 51.6 70.8 50 73.5C48.4 70.8 47.2 68 46.4 64.5Z', hx(0x2A3350));
  p
    ..circle(x + 47.4 * s, y + 57.4 * s, .9 * s, fill: hx(0x9A5B12))
    ..circle(x + 52.6 * s, y + 57.4 * s, .9 * s, fill: hx(0x9A5B12));
  if (ring) p.circle(x + d / 2, y + d / 2, d / 2 - .5, stroke: hx(0x46587D), sw: math.max(.8, 2 * s));
}

/// ÇAKIR göz işareti (100×60).
void eyeMark(Pen p, double x, double y, double w, PdfColor line, PdfColor iris) {
  final s = w / 100;
  p
    ..svg('M3 32C20 8 38 2 52 2C70 2 86 12 97 32C86 50 70 58 52 58C34 58 18 50 3 32Z', x, y, w, vb: 100, stroke: line, sw: 6)
    ..circle(x + 51 * s, y + 30 * s, 17 * s, fill: iris)
    ..circle(x + 51 * s, y + 30 * s, 7.5 * s, fill: night)
    ..circle(x + 57 * s, y + 24 * s, 3.4 * s, fill: white);
}

void _star(Pen p, double x, double y, double r, PdfColor c) {
  // dört uçlu parıltı
  final q = r * .26;
  p.poly([
    PdfPoint(x, y - r), PdfPoint(x + q, y - q), PdfPoint(x + r, y), PdfPoint(x + q, y + q),
    PdfPoint(x, y + r), PdfPoint(x - q, y + q), PdfPoint(x - r, y), PdfPoint(x - q, y - q),
  ], fill: c);
}

void drawCover(Pen p, Facts f, String rangeText) {
  final r = f.r;
  final w = p.w, h = p.h;
  const horizon = 566.0;
  p.gradient((q) => q.g.drawRect(0, 0, w, h), 0, 0, w, h, [hx(0x080E28), hx(0x111B49), hx(0x2C2F6B), hx(0x6B4B86), hx(0xC26E7D), hx(0xF3A96B), hx(0xF8CF92)], stops: const [0, .27, .44, .55, .63, .69, .74]);

  final gold = hx(0xFFD166), pale = hx(0xC9D7FF);

  // ---- yıldızlar: oturumlar ----
  const peakX = .80, peakY = 408.0;
  const sx0 = 40.0, sy0 = 272.0;
  final sx1 = w - 40, fx = peakX * w;
  double ease(double t) {
    final q = t.clamp(0.0, 1.0);
    return q * q * (3 - 2 * q);
  }

  // Gökyüzünün alt sınırı: zirvenin ve yazısının üstünden geçer.
  double low(double x) => 478 - 128 * ease((x - (fx - 215)) / 95) + 78 * ease((x - (fx + 34)) / 46);
  final span = math.max(1, f.span - 1);
  final rnd = Rnd(41);
  // arka plan tozu
  for (var i = 0; i < 90; i++) {
    final a = .10 + rnd.next() * .22, xx = rnd.next() * w, yy = rnd.next() * 470, rr = .35 + rnd.next() * .5;
    p.alpha(a, () => p.circle(xx, yy, rr, fill: white));
  }
  final ses = <(double, double, int, DateTime)>[];
  for (final l in f.s.logs) {
    final d = dayOf(l.date);
    if (l.minutes <= 0 || d.isAfter(f.t0) || r.first == null) continue;
    final mid = l.date.subtract(Duration(minutes: l.minutes ~/ 2));
    var hr = mid.hour + mid.minute / 60;
    if (hr < 5) hr += 24;
    ses.add((sx0 + (sx1 - sx0) * daysBetween(r.first!, d) / span, hr, l.minutes, d));
  }
  // Saat ekseni senin çalıştığın aralığa yayılır (en az 10 saat).
  var h0 = ses.fold(29.0, (a, e) => math.min(a, e.$2)), h1 = ses.fold(5.0, (a, e) => math.max(a, e.$2));
  if (h1 - h0 < 10) {
    final m = (h0 + h1) / 2;
    h0 = m - 5;
    h1 = m + 5;
  }
  final chain = <DateTime, List<PdfPoint>>{};
  for (final (x0, hr, min, d) in ses) {
    final x = (ses.length < 4 ? w * .25 + x0 * .25 : x0) + (rnd.next() - .5) * 2.4;
    final bottom = low(x);
    final y = bottom - ((hr - h0) / (h1 - h0)).clamp(0.0, 1.0) * (bottom - sy0);
    final rr = .9 + math.sqrt(min.clamp(5, 180) / 180) * 3.3;
    final inRun = f.streakFrom != null && f.r.longestStreak >= 3 && !d.isBefore(f.streakFrom!) && !d.isAfter(f.streakTo!);
    final c = inRun ? gold : mix(white, pale, rnd.next());
    p.alpha(.12, () => p.circle(x, y, rr * 1.35, fill: c));
    p.alpha(inRun ? 1 : .9, () => _star(p, x, y, rr, c));
    if (inRun) (chain[d] ??= []).add(PdfPoint(x, y));
  }
  // en uzun seri: her günden bir yıldız, bir öncekine en yakın olanı; takımyıldızı gibi bağlanır
  if (chain.length >= 3) {
    final pts = <PdfPoint>[];
    for (final d in chain.keys.toList()..sort()) {
      final c = chain[d]!;
      final ref = pts.isEmpty ? c.fold(0.0, (a, e) => a + e.y) / c.length : pts.last.y;
      pts.add(c.reduce((a, b) => (a.y - ref).abs() <= (b.y - ref).abs() ? a : b));
    }
    p.alpha(.5, () => p.poly(pts, stroke: gold, sw: .6));
  }

  // ---- dağlar ----
  final ws = [for (final x in r.weeks) x.a.minutes.toDouble()];
  final mx = ws.isEmpty ? 1.0 : math.max(1.0, ws.reduce(math.max));
  // arkadaki sırt: haftalık süre
  if (ws.length >= 3) {
    final back = <PdfPoint>[PdfPoint(-10, horizon - 18)];
    for (var i = 0; i < ws.length; i++) {
      back.add(PdfPoint(14 + (w - 28) * i / (ws.length - 1), horizon - 14 - 62 * ws[i] / mx));
    }
    back.add(PdfPoint(w + 10, horizon - 18));
    p.area(back, h, hx(0x6A4A86));
  }
  List<PdfPoint> ridge(List<(double, double)> v) => [for (final (a, b) in v) PdfPoint(a * w, b)];
  // zirve: YKS
  final main = ridge([(-.05, 640), (.10, 596), (.22, 612), (.38, 560), (.50, 566), (.62, 500), (.70, 470), (peakX, peakY), (.88, 474), (.95, 520), (1.05, 548)]);
  p.poly([...main, PdfPoint(w * 1.05, h), PdfPoint(-w * .05, h)], fill: hx(0x2B2A5E), close: true);
  // kar
  p.poly(ridge([(peakX, peakY), (.845, 444), (.825, 440), (.812, 454), (.797, 441), (.781, 456), (.768, 443), (.748, 448)]), fill: hx(0xE8ECFF), close: true);
  p.alpha(.22, () => p.poly(ridge([(peakX, peakY), (.88, 474), (.95, 520), (1.05, 548), (1.05, 700), (.84, 620), (.82, 520)]), fill: hx(0x0B1230), close: true));
  final mid = ridge([(-.05, 612), (.08, 590), (.2, 634), (.34, 616), (.47, 648), (.62, 622), (.78, 660), (.9, 640), (1.05, 668)]);
  p.area(mid, h, hx(0x1B1F4C));
  final front = ridge([(-.05, 668), (.12, 656), (.28, 684), (.46, 668), (.64, 694), (.82, 680), (1.05, 704)]);
  p.area(front, h, hx(0x0E1436));
  p.rect(-4, 712, w + 8, h - 708, fill: hx(0x0E1436));

  // ---- patika: ilk kayıttan YKS'ye ----
  final path = ridge([(.06, 655), (.17, 628), (.30, 640), (.40, 606), (.52, 600), (.60, 556), (.665, 540), (.705, 500), (.752, 470), (peakX, peakY + 3)]);
  final total = math.max(1, daysBetween(r.first ?? f.t0, dayOf(f.s.settings.examDate)));
  final gone = (daysBetween(r.first ?? f.t0, f.t0) / total).clamp(0.02, 1.0);
  // Yumuşak eğri sık örneklenir; yürünen altın kısım da aynı eğrinin üstünde kalır.
  final road = <PdfPoint>[];
  for (var i = 0; i + 1 < path.length; i++) {
    final a = path[math.max(0, i - 1)], b = path[i], c = path[i + 1], d = path[math.min(path.length - 1, i + 2)];
    for (var j = 0; j < 14; j++) {
      final t = j / 14, t2 = t * t, t3 = t2 * t;
      double q(double a, double b, double c, double d) => .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3);
      road.add(PdfPoint(q(a.x, b.x, c.x, d.x), q(a.y, b.y, c.y, d.y)));
    }
  }
  road.add(path.last);
  final seg = <double>[0];
  for (var i = 1; i < road.length; i++) {
    seg.add(seg.last + math.sqrt(math.pow(road[i].x - road[i - 1].x, 2) + math.pow(road[i].y - road[i - 1].y, 2)));
  }
  final goal = gone * seg.last;
  final walked = <PdfPoint>[for (var i = 0; i < road.length; i++) if (seg[i] <= goal) road[i]];
  if (walked.length < road.length) {
    final i = walked.length, t = (goal - seg[i - 1]) / (seg[i] - seg[i - 1]);
    walked.add(PdfPoint(road[i - 1].x + (road[i].x - road[i - 1].x) * t, road[i - 1].y + (road[i].y - road[i - 1].y) * t));
  }

  p
    ..poly(road, stroke: hx(0x8E93D6), sw: 1.6, dash: const [1, 4.2])
    ..poly(walked, stroke: gold, sw: 2.4);
  final here = walked.last;
  p
    ..alpha(.3, () => p.circle(here.x, here.y, 9, fill: gold))
    ..circle(here.x, here.y, 4.6, fill: white)
    ..circle(here.x, here.y, 3.2, fill: gold);
  final hl = here.x < w * .62;
  p.text('buradasın', here.x + (hl ? 9 : -9), here.y - 9, size: 15, color: white, script: true, align: hl ? 0 : 2);

  // bayrak
  p
    ..line(fx, peakY + 2, fx, peakY - 36, white, sw: 1.6)
    ..poly([PdfPoint(fx, peakY - 36), PdfPoint(fx + 24, peakY - 29), PdfPoint(fx, peakY - 21)], fill: hx(0xF0485E), close: true);
  final left = r.daysToExam;
  p
    ..text('YKS ${f.s.settings.examDate.year}', fx - 8, peakY - 28, size: 19, color: white, script: true, align: 2)
    ..text(left > 0 ? '${fmtInt(left)} gün kaldı' : fmtDate(f.s.settings.examDate), fx - 8, peakY - 15, size: 10.5, color: hx(0xFBE3D0), align: 2);

  // ---- çakır ----
  p
    ..rotated(132, 540, -7, () => p.svg(hawkFly, 92, 522, 86, vb: 100, fill: hx(0x161B40)))
    ..rotated(212, 517, -5, () => p.svg(hawkFly, 200, 511, 25, vb: 100, fill: hx(0x2A2A5C)));

  // ---- başlık ----
  eyeMark(p, 42, 46, 34, white, hx(0x2DD4BF));
  p
    ..text('ÇAKIR', 84, 64, size: 23, color: white, script: true)
    ..text('Bugüne kadarki', 42, 138, size: 42, color: pale, script: true)
    ..text('analizin', 40, 204, size: 88, color: white, script: true)
    ..swash(44, 221, 232, gold, sw: 4.2)
    ..text(rangeText, 44, 246, size: 13.5, color: pale);

  // ---- defter etiketi ----
  final rows = <(String, String)>[
    if (r.name.isNotEmpty) ('Ad', r.name),
    ('Alan', switch (f.s.settings.field) { 'SAY' => 'Sayısal', 'EA' => 'Eşit Ağırlık', 'SÖZ' => 'Sözel', final x => x }),
    if (f.s.settings.goal case final g?) ('Hedef', g.program),
    ('YKS', fmtDate(f.s.settings.examDate)),
  ];
  const lw = 172.0;
  final lh = 30.0 + rows.length * 18.5;
  final lx = w - 42 - lw, ly = 58.0;
  p.rotated(lx + lw / 2, ly + lh / 2, 2.6, () {
    p
      ..alpha(.25, () => p.rect(lx + 2.5, ly + 4, lw, lh, fill: hx(0x000000), r: 6))
      ..rect(lx, ly, lw, lh, fill: hx(0xFFFBEF), r: 6)
      ..rect(lx + 4, ly + 4, lw - 8, lh - 8, stroke: hx(0xE0526A), sw: 1.3, r: 4)
      ..rect(lx + 6.5, ly + 6.5, lw - 13, lh - 13, stroke: hx(0xE0526A), sw: .5, r: 3);
    for (var i = 0; i < rows.length; i++) {
      final y = ly + 29 + i * 18.5;
      final (a, b) = rows[i];
      p
        ..text('$a:', lx + 14, y, size: 10.5, color: hx(0xB23A52))
        ..line(lx + 46, y + 3.4, lx + lw - 14, y + 3.4, hx(0xD9CDB4), sw: .7, dash: const [.1, 2.4]);
      var t = b;
      var size = 15.5;
      while (p.sw(t, size, script: true) > lw - 62 && size > 10.5) {
        size -= .5;
      }
      while (p.sw(t, size, script: true) > lw - 62 && t.length > 6) {
        t = '${t.substring(0, t.length - 2)}…';
      }
      p.text(t, lx + 47, y, size: size, color: hx(0x24324A), script: true);
    }
    p.alpha(.8, () => p.rotated(lx + lw / 2, ly, -4, () => p.rect(lx + lw / 2 - 27, ly - 7, 54, 14, fill: hx(0x9EE3D5))));
  });

  // ---- dört sayı ----
  final t = r.total;
  final stats = <(String, String)>[
    if (t.minutes < 600) (fmtMinutes(t.minutes), 'masada') else (fmtInt((t.minutes / 60).round()), 'saat masada'),
    (fmtInt(t.questions), 'soru çözdün'),
    if (t.acc != null) ('%${(t.acc! * 100).round()}', 'doğruluk') else ('${r.subjects.length}', 'ders'),
    ('${r.activeDays} / ${r.spanDays}', 'gün çalıştın'),
  ];
  final cw = (w - 84) / stats.length;
  for (var i = 0; i < stats.length; i++) {
    final cx = 42 + cw * i + cw / 2;
    if (i > 0) p.line(42 + cw * i, 726, 42 + cw * i, 770, hx(0x3A4380), sw: .9, dash: const [.1, 3.4]);
    p
      ..text(stats[i].$1, cx, 752, size: stats[i].$1.length > 7 ? 31 : 38, color: i == 0 ? gold : white, script: true, align: 1)
      ..text(stats[i].$2, cx, 770, size: 11.5, color: pale, align: 1);
  }
  p
    ..text('Gökyüzü senin: her yıldız bir oturumun, altın yıldızlar en uzun serin. Arkadaki sıradağ haftalık sürendir.', w / 2, 799, size: 9.4, color: hx(0x8F9BD0), align: 1)
    ..text('Hazırlandığı gün: ${fmtDate(f.now)}, ${trWeekdays[f.now.weekday - 1]}', w / 2, 812.5, size: 9.4, color: hx(0x8F9BD0), align: 1);
}
