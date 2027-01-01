// PDF grafikleri: haftalık çubuklar, eğilim çizgisi, parçalı çubuk, saat şeridi, ay takvimi,
// kitap kulesi, ihtiyaç aralığı... Kurallar: tek renk ailesi, ince işaretler, yalnız önemli nokta etiketli,
// yazı hep mürekkep renginde (renk kimliği yanındaki işaretten gelir), hedef kesikli çizgi.
import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'kit.dart';

/// 1-2-5 adımlı eksen: (en üst, adım).
(double, double) niceMax(double v, {int ticks = 3}) {
  if (v <= 0) return (1, 1);
  final raw = v / ticks;
  final e = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / e;
  final step = (f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 2.5 ? 2.5 : (f <= 5 ? 5 : 10)))) * e;
  return ((v / step).ceil() * step, step);
}

String tick(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');

/// Haftalık çubuklar.
pw.Widget barsChart(
  Kit k,
  Hue hue, {
  required List<double> v,
  required List<String> labels,
  double? target,
  String? targetLabel,
  required String Function(double) fmt,
  String unit = '',
  int? best,
  String? bestNote,
  bool lastPartial = false,
  double? height,
  List<bool>? hit,
}) => Draw(k, (p) {
  final n = v.length;
  if (n == 0) return;
  const left = 24.0, bottom = 15.0, top = 18.0;
  final right = target == null ? 4.0 : 46.0;
  final plotW = p.w - left - right, base = p.h - bottom;
  final mxv = v.fold(0.0, math.max);
  final (mx, step) = niceMax(math.max(mxv, target ?? 0) * 1.02);
  double y(double a) => base - a / mx * (base - top);
  for (var t = step; t <= mx + .001; t += step) {
    p
      ..line(left, y(t), left + plotW, y(t), hair, sw: .6)
      ..text(tick(t), left - 5, y(t) + 2.8, size: 8.2, color: faint, align: 2);
  }
  if (unit.isNotEmpty) p.text(unit, left - 5, top - 9, size: 8.2, color: faint, align: 2);
  final slot = plotW / n, bw = math.min(19.0, slot * .64);
  final all = n <= 7;
  double? bx, by;
  for (var i = 0; i < n; i++) {
    final x = left + slot * i + (slot - bw) / 2, yy = y(v[i]);
    final partial = lastPartial && i == n - 1;
    final h = math.max(v[i] > 0 ? 1.6 : 0.0, base - yy);
    if (partial) {
      p
        ..corners(x, base - h, bw, h, 3.5, 3.5, 0, 0, hue.soft)
        ..text('bu hafta', x + bw / 2, base - h - 4, size: 8.2, color: ink2, align: 1);
    } else {
      p.corners(x, base - h, bw, h, 3.5, 3.5, 0, 0, hue.fill);
    }
    if (hit != null && hit[i] && !partial) p.icon('check', x + bw / 2 - 4, base - h - 10.5, 8, color: goodInk, sw: 3.2);
    if (i == best) {
      bx = x + bw / 2;
      by = base - h;
    } else if (all && v[i] > 0 && !partial && hit?[i] != true) {
      p.text(fmt(v[i]), x + bw / 2, base - h - 3.5, size: 8.6, color: ink, align: 1);
    }
    final every = n <= 9 ? 1 : (n <= 18 ? 2 : (n / 9).ceil());
    if ((n - 1 - i) % every == 0) p.text(labels[i], x + bw / 2, p.h - 3.5, size: 8.2, color: ink2, align: 1);
  }
  p.line(left, base, left + plotW, base, hx(0xB9C4D6), sw: .9);
  if (target != null && target > 0) {
    p.line(left, y(target), left + plotW, y(target), ink2, sw: 1.1, dash: const [4, 3]);
    final parts = (targetLabel ?? 'hedef').split('\n');
    for (var i = 0; i < parts.length; i++) {
      p.text(parts[i], left + plotW + 5, y(target) + 3 + i * 9.6 - (parts.length - 1) * 4.8, size: 8.8, color: ink2);
    }
  }
  if (bx != null && by != null) {
    final label = '${fmt(v[best!])}${bestNote == null ? '' : ' · $bestNote'}';
    final w = p.sw(label, 12, script: true);
    // Not, çubuğun boş olan yanına yazılır.
    final toLeft = bx > left + plotW * .55;
    final tx = toLeft ? math.max(left + 2, bx - 26 - w) : math.min(left + plotW - w, bx + 26);
    final ty = math.max(11.0, by - 3);
    p
      ..rect(tx - 3, ty - 10, w + 6, 13, fill: white, r: 3)
      ..text(label, tx, ty, size: 12, color: hue.ink, script: true)
      ..arrow(toLeft ? tx + w + 4 : tx - 4, ty - 4, toLeft ? bx - bw / 2 - 1 : bx + bw / 2 + 1, by + 3, hue.ink, bend: toLeft ? -.22 : .22, sw: 1);
  }
}, h: height);

/// Eksen bandı: aralığın adı ve rengi ("sağlam" gibi).
class Band {
  Band(this.from, this.to, this.name, this.color, this.ink);
  final double from, to;
  final String name;
  final PdfColor color, ink;
}

/// Eğilim çizgisi (doğruluk, net...). [v] null ise o nokta yok. [ticks] verilirse eksen odur.
pw.Widget lineChart(
  Kit k,
  Hue hue, {
  required List<double?> v,
  required List<String> labels,
  required String Function(double) fmt,
  List<double>? ticks,
  List<Band> bands = const [],
  double? lo,
  double? hi,
  double? target,
  String? targetLabel,
  bool labelAll = false,
  double? height,
}) => Draw(k, (p) {
  final pts = [for (var i = 0; i < v.length; i++) if (v[i] != null) (i, v[i]!)];
  if (pts.isEmpty) return;
  const left = 26.0, bottom = 15.0, top = 14.0;
  final right = target == null && bands.isEmpty ? 14.0 : 46.0;
  final vals = [for (final q in pts) q.$2, ?target];
  var mn = vals.reduce(math.min), mx = vals.reduce(math.max);
  var step = 1.0;
  if (ticks != null) {
    mn = math.min(mn, ticks.first);
    mx = math.max(mx, ticks.last);
  } else {
    final pad = math.max((mx - mn) * .22, mx.abs() * .05 + .01);
    step = niceMax(math.max(mx - mn + 2 * pad, .01), ticks: 3).$2;
    mn = ((mn - pad) / step).floorToDouble() * step;
    mx = ((mx + pad) / step).ceilToDouble() * step;
    if (lo != null) mn = math.max(mn, lo);
    if (hi != null) mx = math.min(mx, hi);
  }
  final plotW = p.w - left - right, base = p.h - bottom;
  double y(double a) => base - (a - mn) / (mx - mn) * (base - top);
  final n = v.length;
  double x(int i) => left + 8 + (n == 1 ? (plotW - 16) / 2 : (plotW - 16) * i / (n - 1));
  for (final b in bands) {
    final a = math.max(b.from, mn), c = math.min(b.to, mx);
    if (c <= a) continue;
    p.rect(left, y(c), plotW, y(a) - y(c), fill: b.color);
    if (y(a) - y(c) > 9) p.text(b.name, left + plotW + 5, (y(a) + y(c)) / 2 + 3, size: 9, color: b.ink);
  }
  final ts = ticks ?? [for (var t = mn; t <= mx + step * .01; t += step) t];
  for (final t in ts) {
    final low = (t - mn).abs() < 1e-6;
    p
      ..line(left, y(t), left + plotW, y(t), low ? hx(0xB9C4D6) : hair, sw: low ? .9 : .6)
      ..text(fmt(t), left - 5, y(t) + 2.8, size: 8.2, color: faint, align: 2);
  }
  if (target != null) {
    p.line(left, y(target), left + plotW, y(target), ink2, sw: 1.1, dash: const [4, 3]);
    final parts = (targetLabel ?? 'hedef').split('\n');
    for (var i = 0; i < parts.length; i++) {
      p.text(parts[i], left + plotW + 5, y(target) + 3 + i * 9.6 - (parts.length - 1) * 4.8, size: 8.8, color: ink2);
    }
  }
  final pp = [for (final (i, a) in pts) PdfPoint(x(i), y(a))];
  if (pp.length > 1) {
    // Sıfırdan başlamayan eksende altı doldurulmaz: dolgu yanlış oran anlatır.
    if (mn.abs() < 1e-6 && bands.isEmpty) p.area(pp, base, mix(hue.fill, white, .86));
    p.poly(pp, stroke: hue.fill, sw: 2.1, smooth: true);
  }
  var hiI = 0, loI = 0;
  for (var i = 1; i < pts.length; i++) {
    if (pts[i].$2 > pts[hiI].$2) hiI = i;
    if (pts[i].$2 < pts[loI].$2) loI = i;
  }
  // Çizginin [a]–[b] arasında aldığı en küçük ve en büyük y.
  (double, double) reach(double a, double b) {
    var t = double.infinity, u = double.negativeInfinity;
    for (var i = 0; i < pp.length; i++) {
      if (pp[i].x >= a && pp[i].x <= b) {
        t = math.min(t, pp[i].y);
        u = math.max(u, pp[i].y);
      }
      if (i == 0) continue;
      final q = pp[i - 1], r = pp[i];
      for (final e in [a, b]) {
        if (e < q.x || e > r.x) continue;
        final yy = q.y + (r.y - q.y) * (e - q.x) / math.max(1e-6, r.x - q.x);
        t = math.min(t, yy);
        u = math.max(u, yy);
      }
    }
    return (t, u);
  }

  final keys = <int>{for (var i = 0; i < pts.length; i++) if (labelAll || i == pts.length - 1 || i == 0 || (pts.length > 2 && (i == hiI || i == loI))) i};
  for (var i = 0; i < pts.length; i++) {
    final key = keys.contains(i);
    p
      ..circle(pp[i].x, pp[i].y, key ? 4.6 : 3, fill: white)
      ..circle(pp[i].x, pp[i].y, key ? 3.4 : 2, fill: hue.fill);
  }
  final taken = <(double, double)>[];
  for (final i in [pts.length - 1, ...keys.where((e) => e != pts.length - 1)]) {
    final last = i == pts.length - 1;
    final s = fmt(pts[i].$2), size = last ? 14.0 : 10.5;
    final w = p.sw(s, size, script: true);
    final cx = math.min(math.max(pp[i].x, left + w / 2 - 6), p.w - w / 2);
    if (taken.any((e) => cx + w / 2 > e.$1 - 2 && cx - w / 2 < e.$2 + 2)) continue;
    final (t, u) = reach(cx - w / 2, cx + w / 2);
    // Çizgiye değmeyen yan: üstteyse çizginin en tepesinin, alttaysa en dibinin dışına.
    final up = pp[i].y - 7, down = pp[i].y + 7 + size * .62;
    final needUp = up - (t - 4), needDown = (u + 4 + size * .62) - down;
    final below = down + math.max(0, needDown) < base - 2 && (needDown < needUp - .5 || (i == loI && pts.length > 2 && !last && needDown <= 0));
    final yy = below ? down + math.max(0.0, needDown) : up - math.max(0.0, needUp);
    taken.add((cx - w / 2, cx + w / 2));
    p.text(s, cx, yy, size: size, color: last ? hue.ink : ink, script: true, align: 1);
  }
  final every = n <= 9 ? 1 : (n <= 18 ? 2 : (n / 9).ceil());
  for (var i = 0; i < n; i++) {
    if ((n - 1 - i) % every == 0) p.text(labels[i], x(i), p.h - 3.5, size: 8.2, color: ink2, align: 1);
  }
}, h: height);

class Part {
  Part(this.name, this.v, this.color, {this.note, this.dark = true});
  final String name;
  final double v;
  final PdfColor color;
  final String? note;

  /// Üstündeki yazı beyaz mı.
  final bool dark;
}

/// Parçalı yatay çubuk: payı içinde, açıklaması altında.
pw.Widget segBar(Kit k, List<Part> parts, {double barH = 26, bool legend = true, int perRow = 4, double size = 9.6}) {
  final ps = [for (final x in parts) if (x.v > 0) x];
  final tot = ps.fold(0.0, (a, x) => a + x.v);
  final bar = Draw(k, (p) {
    if (tot <= 0) return;
    final avail = p.w - 2 * (ps.length - 1);
    // Çok küçük pay da görünsün (en az 5 pt).
    final ws = [for (final x in ps) math.max(5.0, avail * x.v / tot)];
    final over = ws.fold(0.0, (a, b) => a + b) - avail;
    if (over > 0) {
      final i = ws.indexOf(ws.reduce(math.max));
      ws[i] -= over;
    }
    var x = 0.0;
    for (var i = 0; i < ps.length; i++) {
      final r0 = i == 0 ? 6.0 : 0.0, r1 = i == ps.length - 1 ? 6.0 : 0.0;
      p.corners(x, 0, ws[i], p.h, r0, r1, r1, r0, ps[i].color);
      final s = '%${(ps[i].v / tot * 100).round()}';
      if (ws[i] > p.sw(s, 13, script: true) + 7) {
        p.text(s, x + ws[i] / 2, p.h / 2 + 4.3, size: 14, color: ps[i].dark ? white : ink, script: true, align: 1);
      }
      x += ws[i] + 2;
    }
  }, h: barH);
  if (!legend) return bar;
  return k.col([
    bar,
    k.gap(6),
    for (var i = 0; i < parts.length; i += perRow)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + perRow; j++)
              pw.Expanded(
                child: j >= parts.length
                    ? pw.SizedBox()
                    : pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Padding(padding: const pw.EdgeInsets.only(top: 3.2), child: Draw(k, (p) => p.rect(0, 0, 8, 8, fill: parts[j].color, r: 2), w: 8, h: 8)),
                          pw.SizedBox(width: 5),
                          pw.Expanded(
                            child: k.col([
                              k.t(parts[j].name, size: size, lh: 1.25),
                              if (parts[j].note != null) k.t(parts[j].note!, size: size - .8, c: ink2, lh: 1.25),
                            ]),
                          ),
                          pw.SizedBox(width: 4),
                        ],
                      ),
              ),
          ],
        ),
      ),
  ]);
}

/// Küçük eğilim çizgisi: kendi aralığında, son nokta dolu.
pw.Widget spark(Kit k, List<double> v, PdfColor c, {double h = 22, double? w}) => Draw(k, (p) {
  if (v.length < 2) return;
  final mx = v.reduce(math.max), mn = v.reduce(math.min);
  final span = math.max(mx - mn, mx.abs() * .12 + .01);
  double x(int i) => 3 + (p.w - 7) * i / (v.length - 1);
  double y(double a) => p.h - 4 - (a - mn) / span * (p.h - 8);
  final pp = [for (var i = 0; i < v.length; i++) PdfPoint(x(i), y(v[i]))];
  p
    ..poly(pp, stroke: mix(c, white, .25), sw: 1.5, smooth: true)
    ..circle(pp.last.x, pp.last.y, 3.8, fill: white)
    ..circle(pp.last.x, pp.last.y, 2.7, fill: c);
}, h: h, w: w);

/// Küçük çubuk dizisi (ders kartındaki haftalar).
pw.Widget miniBars(Kit k, List<double> v, Hue hue, {double h = 30, List<String>? ends}) => Draw(k, (p) {
  if (v.isEmpty) return;
  final mx = math.max(1.0, v.reduce(math.max));
  final base = p.h - (ends == null ? 1 : 11);
  final slot = p.w / v.length, bw = math.min(13.0, slot * .66);
  for (var i = 0; i < v.length; i++) {
    final hh = v[i] <= 0 ? 0.0 : math.max(1.6, v[i] / mx * (base - 2));
    final x = slot * i + (slot - bw) / 2;
    if (hh > 0) {
      p.corners(x, base - hh, bw, hh, 2.2, 2.2, 0, 0, i == v.length - 1 ? hue.soft : hue.fill);
    } else {
      p.rect(x + bw / 2 - 1, base - 2, 2, 2, fill: hair, r: 1);
    }
  }
  p.line(0, base, p.w, base, hx(0xB9C4D6), sw: .8);
  if (ends != null) {
    p
      ..text(ends[0], 0, p.h - 1.5, size: 8, color: faint)
      ..text(ends[1], p.w, p.h - 1.5, size: 8, color: faint, align: 2);
  }
}, h: h);

/// Günün 24 saati (05.00'ten başlar; gece bölünmez).
pw.Widget hoursChart(Kit k, Hue hue, List<int> minutes, {(int, int)? peak, double? height}) => Draw(k, (p) {
  final order = [for (var i = 0; i < 24; i++) (i + 5) % 24];
  final mx = math.max(1, minutes.fold(0, math.max)).toDouble();
  const bottom = 27.0, top = 20.0;
  final base = p.h - bottom;
  final slot = p.w / 24, bw = slot * .74;
  bool inPeak(int h) => peak != null && (h == peak.$1 || h == (peak.$1 + 1) % 24);
  // gündüz / gece zemini
  for (final (from, to, c) in [(0, 2, hx(0xFFF3DC)), (2, 14, hx(0xFFFAEB)), (14, 16, hx(0xFFEBDD)), (16, 24, hx(0xEEF2FB))]) {
    p.rect(slot * from, top - 8, slot * (to - from), base - top + 8, fill: c);
  }
  double? px;
  var py = base;
  for (var i = 0; i < 24; i++) {
    final h = order[i], v = minutes[h];
    final hh = v <= 0 ? 0.0 : math.max(1.5, v / mx * (base - top - 2));
    if (hh > 0) p.corners(slot * i + (slot - bw) / 2, base - hh, bw, hh, 2.4, 2.4, 0, 0, inPeak(h) ? hue.fill : hue.soft);
    if (peak != null && h == peak.$1) px = slot * (i + 1);
    if (inPeak(h)) py = math.min(py, base - hh);
  }
  p.line(0, base, p.w, base, hx(0xB9C4D6), sw: .9);
  for (final (i, s) in [(1, '06'), (4, '09'), (7, '12'), (10, '15'), (13, '18'), (16, '21'), (19, '24'), (22, '03')]) {
    p.text(s, slot * i, base + 9.5, size: 8.2, color: ink2, align: 1);
  }
  for (final (i, n, c) in [(1.0, 'sunrise', warn), (7.0, 'sun', warn), (13.0, 'sunset', hx(0xE07A3F)), (19.0, 'moon', hx(0x5668A8))]) {
    p.icon(n, slot * i - 5.5, base + 13, 11, color: c, sw: 2);
  }
  if (px != null) {
    const s = 'en yoğun saatlerin';
    final w = p.sw(s, 12.5, script: true);
    final leftSide = px > p.w * .5;
    final tx = leftSide ? px - slot * 2 - 20 - w : px + slot * 2 + 20;
    p
      ..text(s, tx, top - 1, size: 12.5, color: hue.ink, script: true)
      ..arrow(leftSide ? tx + w + 3 : tx - 3, top - 5, px + (leftSide ? -slot - 1 : slot + 1), math.max(top + 2, py + 4), hue.ink, bend: leftSide ? -.25 : .25);
  }
}, h: height);

/// Haftanın günleri (ortalama): en iyi gün koyu.
pw.Widget weekdaysChart(Kit k, Hue hue, List<double> avg, {required String Function(double) fmt, required int best, double? target, double? height}) => Draw(k, (p) {
  const names = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  final mx = math.max(math.max(1.0, avg.reduce(math.max)), (target ?? 0) * .9);
  const bottom = 15.0, top = 16.0;
  final base = p.h - bottom, slot = p.w / 7, bw = math.min(24.0, slot * .6);
  for (var i = 0; i < 7; i++) {
    final hh = avg[i] <= 0 ? 0.0 : math.max(1.6, math.min(1.0, avg[i] / mx) * (base - top));
    final x = slot * i + (slot - bw) / 2;
    p
      ..corners(x, base - hh, bw, hh, 3.5, 3.5, 0, 0, i == best ? hue.fill : hue.soft)
      ..text(fmt(avg[i]), x + bw / 2, base - hh - 4, size: 8.8, color: i == best ? ink : ink2, align: 1)
      ..text(names[i], x + bw / 2, p.h - 3.5, size: 9, color: i == best ? ink : ink2, align: 1);
  }
  p.line(0, base, p.w, base, hx(0xB9C4D6), sw: .9);
  if (target != null && target <= mx) {
    final y = base - target / mx * (base - top);
    p.line(0, y, p.w, y, ink2, sw: 1, dash: const [4, 3]);
  }
}, h: height);

/// Sıralı beş ton: hiç, az, orta, çok, hedef.
List<PdfColor> heatSteps(Hue hue) => [hx(0xEEF1F6), mix(hue.fill, white, .68), mix(hue.fill, white, .40), mix(hue.fill, white, .06), mix(hue.ink, hx(0x0B1230), .16)];

/// Bir ayın takvimi; [level] gün → 0–4, yoksa null (aralık dışı).
pw.Widget monthGrid(Kit k, Hue hue, DateTime month, int? Function(DateTime d) level, {String? title, String? right, DateTime? today, double cell = 18}) => Draw(k, (p) {
  final steps = heatSteps(hue);
  final c = math.min(cell, (p.w - 12) / 7);
  final x0 = (p.w - c * 7) / 2;
  p.text(title ?? '', x0 + 1, 13, size: 15, color: hue.ink, script: true);
  if (right != null) p.text(right, x0 + c * 7 - 1, 12.5, size: 9, color: ink2, align: 2);
  const wd = ['P', 'S', 'Ç', 'P', 'C', 'C', 'P'];
  for (var i = 0; i < 7; i++) {
    p.text(wd[i], x0 + c * i + c / 2, 24, size: 7.8, color: faint, align: 1);
  }
  final first = DateTime(month.year, month.month), days = DateTime(month.year, month.month + 1, 0).day;
  final off = first.weekday - 1;
  for (var d = 1; d <= days; d++) {
    final i = off + d - 1;
    final x = x0 + c * (i % 7), y = 28 + c * (i ~/ 7);
    final lv = level(DateTime(month.year, month.month, d));
    if (lv == null) {
      p.text('$d', x + c / 2, y + c / 2 + 2.6, size: 7.8, color: hx(0xC9D1DE), align: 1);
      continue;
    }
    p
      ..rect(x + .9, y + .9, c - 1.8, c - 1.8, fill: steps[lv], r: 3.2)
      ..text('$d', x + c / 2, y + c / 2 + 2.7, size: 8.2, color: lv >= 3 ? white : (lv == 0 ? faint : ink), align: 1);
    if (today != null && today.year == month.year && today.month == month.month && today.day == d) {
      p.rect(x + .2, y + .2, c - .4, c - .4, stroke: ink, sw: 1.2, r: 3.6);
    }
  }
}, h: 30 + cell * 6);

/// Kitap kulesi: her kitap bir ders, kalınlığı verdiğin süre.
class Spine {
  Spine(this.name, this.right, this.v, this.color);
  final String name, right;
  final double v;
  final PdfColor color;
}

pw.Widget bookTower(Kit k, List<Spine> books, {double? height}) => Draw(k, (p) {
  if (books.isEmpty) return;
  final tot = books.fold(0.0, (a, b) => a + b.v);
  if (tot <= 0) return;
  const shelf = 12.0, minH = 13.5;
  final avail = p.h - shelf - 4;
  // Kalınlık süreyle orantılı; adı sığsın diye en ince kitap 13,5 pt.
  final hs = [for (final b in books) avail * b.v / tot];
  for (var guard = 0; guard < 6; guard++) {
    var lack = 0.0, big = 0.0;
    for (final h in hs) {
      h < minH ? lack += minH - h : big += h - minH;
    }
    if (lack < .01 || big <= 0) break;
    for (var i = 0; i < hs.length; i++) {
      hs[i] = hs[i] < minH ? minH : hs[i] - lack * (hs[i] - minH) / big;
    }
  }
  var y = p.h - shelf;
  final r = Rnd(books.length * 31 + tot.round());
  final sway = [for (final _ in books) r.next()];
  for (var i = 0; i < books.length; i++) {
    final b = books[i], h = hs[i] - 1.6;
    final w = p.w * (.95 - .13 * sway[i]) - i * 1.5;
    final x = (p.w - w) * (.25 + .5 * ((sway[i] * 7) % 1));
    final y0 = y - h;
    final c = b.color, dark = inkOf(c, min: 5.2);
    p
      ..alpha(.10, () => p.rect(x + 2, y0 + 2, w, h, fill: hx(0x1E3357), r: 3))
      ..corners(x, y0, w, h, 3.4, 2, 2, 3.4, dark)
      // sayfa kenarı
      ..corners(x + w - 9, y0 + 1.6, 7.6, h - 3.2, 0, 1.2, 1.2, 0, hx(0xFBF6E9))
      ..rect(x + 6, y0, 2.2, h, fill: mix(dark, white, .55))
      ..rect(x + w - 17, y0, 2.2, h, fill: mix(dark, white, .55));
    for (var q = y0 + 3.2; q < y0 + h - 2.4; q += 2.1) {
      p.line(x + w - 8.6, q, x + w - 2, q, hx(0xDCD3BD), sw: .35);
    }
    final fs = h > 40 ? 17.0 : (h > 24 ? 14.5 : (h > 16 ? 12.0 : 10.6));
    final tw = p.sw(b.right, fs * .74);
    var name = b.name;
    while (name.length > 4 && p.sw(name, fs, script: true) > w - tw - 44) {
      name = '${name.substring(0, name.length - 2).trimRight()}…'.replaceAll('……', '…');
      if (name.endsWith('…') && name.length <= 5) break;
    }
    p
      ..text(name, x + 14, y0 + h / 2 + fs * .3, size: fs, color: white, script: true)
      ..text(b.right, x + w - 23, y0 + h / 2 + fs * .25, size: fs * .74, color: mix(dark, white, .86), align: 2);
    y = y0 - 1.6;
  }
  // raf
  p
    ..rect(0, p.h - shelf + 1, p.w, 5, fill: hx(0xC99A62), r: 1.5)
    ..rect(0, p.h - shelf + 4.6, p.w, 1.6, fill: hx(0xA87B48), r: .8);
}, h: height);

/// Haftalık ihtiyaç aralığı (açık şerit) ve şu anki tempo (nokta).
pw.Widget needTrack(Kit k, Hue hue, {required double lo, required double hi, required double pace, required double mx, double h = 15}) => Draw(k, (p) {
  double x(double v) => (v / mx).clamp(0.0, 1.0) * (p.w - 8) + 4;
  final cy = p.h / 2;
  final ok = pace >= lo && pace <= hi * 1.3, low = pace < lo;
  p
    ..line(4, cy, p.w - 4, cy, hair, sw: 1)
    ..rect(x(lo), cy - 4, math.max(6, x(hi) - x(lo)), 8, fill: hue.soft, r: 4)
    ..circle(x(pace), cy, 5.6, fill: white)
    ..circle(x(pace), cy, 4.2, fill: ok ? good : (low ? bad : warn));
}, h: h);

/// İlk → son değişim çizgisi, hedef işaretiyle.
pw.Widget dumbbell(Kit k, Hue hue, {required double a, required double b, double? target, required double mx, double h = 15}) => Draw(k, (p) {
  double x(double v) => (v / mx).clamp(0.0, 1.0) * (p.w - 12) + 6;
  final cy = p.h / 2;
  p
    ..line(6, cy, p.w - 6, cy, hair, sw: 1)
    ..line(x(a), cy, x(b), cy, hue.fill, sw: 2.6);
  if (target != null) p.line(x(target), cy - 6, x(target), cy + 6, ink, sw: 1.4);
  p
    ..circle(x(a), cy, 4, fill: white, stroke: hue.fill, sw: 1.6)
    ..circle(x(b), cy, 5.4, fill: white)
    ..circle(x(b), cy, 4.2, fill: hue.fill);
}, h: h);

// ---------------------------------------------------------------------------
// Emek–sonuç haritası
// ---------------------------------------------------------------------------

class Dot {
  Dot(this.name, this.x, this.y, this.zone, {this.label = false});

  /// x: süre (dk), y: doğruluk (0–1), zone: 0 sağlam, 1 kolay kazanç, 2 yöntem değiştir, 3 temelden başla.
  final String name;
  final double x, y;
  final int zone;
  final bool label;
}

/// Bölge noktalarının renkleri: renk körlüğünde de ikişer ikişer ayrışır; ayrıca yerleri de ayrıdır.
final zoneDots = [hx(0x12A08A), hx(0x3557C9), hx(0xD8432F), hx(0xEBAA1F)];

/// Her nokta bir konu: sağa gittikçe çok emek, yukarı çıktıkça yüksek doğruluk.
pw.Widget effortMap(Kit k, Hue hue, List<Dot> dots, {required double midX, required double midY, required List<(String, String, PdfColor, PdfColor)> zones, double? height}) => Draw(k, (p) {
  const left = 30.0, bottom = 26.0, top = 4.0, right = 4.0;
  final w = p.w - left - right, h = p.h - bottom - top;
  final maxX = dots.fold(midX * 2.2, (a, d) => math.max(a, d.x));
  // Kök ölçek: az çalışılan konular da birbirinden ayrılsın.
  double fx(double v) => left + 8 + (w - 16) * math.sqrt(v / maxX);
  const lo = .2;
  double fy(double v) => top + 8 + (h - 16) * (1 - ((v.clamp(lo, 1.0) - lo) / (1 - lo)));
  final cx = fx(midX), cy = fy(midY);
  final areas = [(cx, top, left + w - cx, cy - top), (left, top, cx - left, cy - top), (cx, cy, left + w - cx, top + h - cy), (left, cy, cx - left, top + h - cy)];
  for (var i = 0; i < 4; i++) {
    final (ax, ay, aw, ah) = areas[i];
    final (title, sub, c, bg) = zones[i];
    p.corners(ax, ay, aw, ah, i == 1 ? 6 : 0, i == 0 ? 6 : 0, i == 2 ? 6 : 0, i == 3 ? 6 : 0, bg);
    final atTop = i < 2;
    final tx = i.isEven ? ax + aw - 8 : ax + 8;
    final al = i.isEven ? 2 : 0;
    p
      ..text(title, tx, atTop ? ay + 17 : ay + ah - 17, size: 15.5, color: c, script: true, align: al)
      ..text(sub, tx, atTop ? ay + 28 : ay + ah - 6, size: 8.8, color: mix(c, white, .2), align: al);
  }
  p
    ..line(cx, top, cx, top + h, white, sw: 2)
    ..line(left, cy, left + w, cy, white, sw: 2)
    ..line(cx, top, cx, top + h, ink2, sw: .9, dash: const [4, 3])
    ..line(left, cy, left + w, cy, ink2, sw: .9, dash: const [4, 3])
    ..rect(left, top, w, h, stroke: hue.soft, sw: 1, r: 6);
  for (final v in const [.4, .6, .8, 1.0]) {
    p.text('%${(v * 100).round()}', left - 4, fy(v) + 3, size: 8.2, color: faint, align: 2);
  }
  for (final v in const [30.0, 60.0, 120.0, 240.0, 480.0, 960.0, 1920.0]) {
    if (v > maxX) break;
    p.text(v < 60 ? '30 dk' : '${(v / 60).round()} sa', fx(v), top + h + 10.5, size: 8.2, color: faint, align: 1);
  }
  p
    ..text('verdiğin süre', left + w / 2 - 6, p.h - 3, size: 10, color: ink2, align: 1)
    ..arrow(left + w / 2 + 26, p.h - 6, left + w / 2 + 54, p.h - 6, ink2, bend: 0, sw: .9, head: 3.6)
    ..rotated(7, top + h / 2, -90, () => p.text('doğruluk', 7, top + h / 2 + 3, size: 10, color: ink2, align: 1))
    ..arrow(7, top + h / 2 - 24, 7, top + h / 2 - 50, ink2, bend: 0, sw: .9, head: 3.6);
  final pts = [for (final d in dots) PdfPoint(fx(d.x), fy(d.y))];
  for (var i = 0; i < dots.length; i++) {
    p
      ..circle(pts[i].x, pts[i].y, 4.6, fill: white)
      ..circle(pts[i].x, pts[i].y, 3.5, fill: zoneDots[dots[i].zone]);
  }
  // Seçilen konuların adı: noktalara ve birbirine değmeyen ilk yere.
  final taken = <(double, double, double, double)>[
    (cx - 1.5, top, 3, h),
    (left, cy - 1.5, w, 3),
    for (final q in pts) (q.x - 4, q.y - 4, 8, 8),
    for (var i = 0; i < 4; i++)
      (i.isEven ? areas[i].$1 + areas[i].$3 - 112 : areas[i].$1 + 4, i < 2 ? areas[i].$2 + 3 : areas[i].$2 + areas[i].$4 - 30, 110, 29),
  ];
  bool free(double x, double y, double bw, double bh) {
    if (x < left + 2 || x + bw > left + w - 2 || y < top + 2 || y + bh > top + h - 2) return false;
    for (final (a, b, c, d) in taken) {
      if (x < a + c && x + bw > a && y < b + d && y + bh > b) return false;
    }
    return true;
  }

  for (var i = 0; i < dots.length; i++) {
    if (!dots[i].label) continue;
    final s = dots[i].name, bw = p.sw(s, 9) + 2, q = pts[i];
    for (final (dx, dy) in [(6.0, -5.5), (-6 - bw, -5.5), (-bw / 2, -16.0), (-bw / 2, 5.5), (6.0, 2.0), (-6 - bw, 2.0), (6.0, -14.0), (-6 - bw, -14.0)]) {
      if (!free(q.x + dx, q.y + dy, bw, 11)) continue;
      p.text(s, q.x + dx + 1, q.y + dy + 8.6, size: 9, color: ink);
      taken.add((q.x + dx, q.y + dy, bw, 11));
      break;
    }
  }
}, h: height);

// ---------------------------------------------------------------------------
// Haftalarla yol: her kare bir hafta
// ---------------------------------------------------------------------------

/// [past] biten haftaların düzeyi (0–4), [left] kalan hafta sayısı. Kareler satır satır, sonda bayrak.
pw.Widget weekRoad(Kit k, Hue hue, List<int> past, int left, {int perRow = 30}) {
  final n = past.length + left;
  final rows = (n / perRow).ceil();
  const c = bodyInner / 30;
  return Draw(k, (p) {
    final steps = heatSteps(hue);
    final cw = p.w / perRow;
    for (var i = 0; i < n; i++) {
      final x = cw * (i % perRow), y = c * (i ~/ perRow);
      if (i < past.length) {
        p.rect(x + 1.2, y + 1.2, cw - 2.4, c - 2.4, fill: past[i] == 0 ? hx(0xE6EBF3) : steps[past[i]], r: 3);
      } else {
        p.rect(x + 1.7, y + 1.7, cw - 3.4, c - 3.4, fill: white, stroke: hx(0xC7D1E0), sw: .8, r: 3);
      }
      if (i == past.length - 1) p.rect(x + .3, y + .3, cw - .6, c - .6, stroke: ink, sw: 1.4, r: 3.6);
      if (i == n - 1) p.icon('flag', x + cw * .2, y + c * .2, cw * .6, color: badInk, sw: 2.6);
    }
  }, h: rows * c);
}

const bodyInner = bodyW - 24;

// ---------------------------------------------------------------------------
// Haftanın ritmi: gün × saat
// ---------------------------------------------------------------------------

/// [m] 7 gün × 24 saat, o günden başına ortalama dakika. Koyu kare: o saatte neredeyse hep masadasın.
pw.Widget rhythm(Kit k, Hue hue, List<List<double>> m, {double row = 15.5}) => Draw(k, (p) {
  const names = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
  const left = 56.0;
  final order = [for (var i = 0; i < 24; i++) (i + 5) % 24];
  // Hiç çalışılmayan baş ve son saatler atılır.
  bool any(int h) => m.any((d) => d[h] >= .5);
  var a = 0, b = 23;
  while (a < 8 && !any(order[a]) && !any(order[a + 1])) {
    a++;
  }
  while (b > 15 && !any(order[b]) && !any(order[b - 1])) {
    b--;
  }
  final n = b - a + 1, cw = (p.w - left) / n;
  final steps = heatSteps(hue);
  for (var d = 0; d < 7; d++) {
    p.text(names[d], left - 7, 13 + row * d + row * .68, size: 9.4, color: ink2, align: 2);
    for (var i = 0; i < n; i++) {
      final v = m[d][order[a + i]];
      final lv = v < .5 ? 0 : (v < 6 ? 1 : (v < 15 ? 2 : (v < 30 ? 3 : 4)));
      p.rect(left + cw * i + .8, 13 + row * d + .8, cw - 1.6, row - 1.6, fill: steps[lv], r: 2.6);
    }
  }
  for (var i = 0; i < n; i++) {
    final h = order[a + i];
    if (h % 3 == 0) p.text(h == 0 ? '24' : h.toString().padLeft(2, '0'), left + cw * i, 9, size: 8.4, color: ink2, align: 1);
  }
}, h: 13 + row * 7);
