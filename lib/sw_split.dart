import 'dart:math' as math;

import 'util.dart';

/// Kronometre oturumunu günlere dağıtır: gece yarısını geçen çalışma doğru güne yazılsın.
///
/// Örnek: Pazartesi 21:05'te başlayıp Salı 00:20'de biten 3 sa 15 dk →
/// böl: Pazartesi 2 sa 55 dk (21:05–24:00) + Salı 20 dk (00:00–00:20).

enum SwDayMode {
  /// Gece yarısında böl: her gün kendi kısmını alır (önerilen).
  split,

  /// Hepsi başladığı güne (gece yarısından sonraki kısım 23:59'da biter gibi yazılır).
  start,

  /// Hepsi bittiği güne (gece yarısından önceki kısım 00:00'da biter gibi yazılır).
  end,
}

/// Bir bölümün bir güne düşen parçası.
class SwPiece {
  SwPiece(this.seg, this.day, this.minutes, this.end);

  /// Bölüm sırası (kayıt ekranındaki).
  final int seg;
  final DateTime day;
  final int minutes;

  /// Kaydın saati (bitiş); her zaman [day] gününün içinde.
  final DateTime end;

  /// Bölümün en uzun parçası: soru, doğru, yanlış buna yazılır.
  bool main = false;
}

const _ms = Duration(milliseconds: 1);

/// Çalışma aralıklarını kronometredeki süreye ([seconds]) uydur: ±dk düzeltmeleri saate de yansısın.
/// Eklenen süre ("başlatmayı unuttum") ilk başlangıcı geri çeker; düşülen süre ("durdurmayı unuttum")
/// sondan kırpılır. Aralık yoksa ya da süre 0 ise [now]'da biten tek aralık döner.
List<(DateTime, DateTime)> fitRuns(List<(DateTime, DateTime)> runs, int seconds, {DateTime? now}) {
  final total = runs.fold<int>(0, (a, r) => a + r.$2.difference(r.$1).inSeconds);
  if (runs.isEmpty || total <= 0) {
    final end = runs.isNotEmpty ? runs.last.$2 : (now ?? DateTime.now());
    return [(end.subtract(Duration(seconds: math.max(0, seconds))), end)];
  }
  final diff = seconds - total;
  if (diff == 0) return runs;
  if (diff > 0) {
    return [(runs.first.$1.subtract(Duration(seconds: diff)), runs.first.$2), ...runs.skip(1)];
  }
  var cut = -diff;
  final out = <(DateTime, DateTime)>[];
  for (final r in runs.reversed) {
    final len = r.$2.difference(r.$1).inSeconds;
    if (cut >= len && out.isEmpty && cut > 0) {
      cut -= len;
      continue;
    }
    if (cut > 0) {
      out.add((r.$1, r.$2.subtract(Duration(seconds: cut))));
      cut = 0;
    } else {
      out.add(r);
    }
  }
  if (out.isEmpty) return [(runs.first.$1, runs.first.$1)];
  return out.reversed.toList();
}

/// Oturum gece yarısını geçiyor mu?
bool crossesMidnight(List<(DateTime, DateTime)> runs) =>
    runs.isNotEmpty && !sameDay(runs.first.$1, runs.last.$2.subtract(_ms));

/// [runs]: kronometrenin çalıştığı duvar saati aralıkları (sıralı).
/// [minutes]: kayıt ekranındaki bölümlerin dakikaları, sırayla. Bölümler oturumun çalışılan
/// süresine bu oranlarla yerleştirilir (birleştirme / bölme / dakika düzeltmesi de böylece uyar).
/// Çıktı: her parça bir kayıt olur; soru sayıları her bölümün [SwPiece.main] parçasına yazılır.
List<SwPiece> splitSession(List<(DateTime, DateTime)> runs, List<int> minutes, {SwDayMode mode = SwDayMode.split}) {
  final total = minutes.fold<int>(0, (a, b) => a + math.max(0, b));
  if (minutes.isEmpty || total <= 0) return [];
  var rs = [for (final r in runs) if (r.$2.isAfter(r.$1)) r];
  if (rs.isEmpty) {
    // Ne zaman çalışıldığı bilinmiyor: şimdi biten kesintisiz oturum say.
    final now = DateTime.now();
    rs = [(now.subtract(Duration(minutes: total)), now)];
  }
  final lens = [for (final r in rs) r.$2.difference(r.$1).inMilliseconds];
  final all = lens.fold<int>(0, (x, y) => x + y);
  final finish = rs.last.$2;

  // Çalışılan sürede [x0, x1] ms aralığının duvar saati parçaları.
  List<(DateTime, DateTime)> wall(double x0, double x1) {
    final res = <(DateTime, DateTime)>[];
    var c = 0.0;
    for (var j = 0; j < rs.length; j++) {
      final lo = math.max(x0, c), hi = math.min(x1, c + lens[j]);
      if (hi > lo) {
        res.add((
          rs[j].$1.add(Duration(milliseconds: (lo - c).round())),
          rs[j].$1.add(Duration(milliseconds: (hi - c).round())),
        ));
      }
      c += lens[j];
    }
    return res;
  }

  // Bölümlerin duvar saati parçaları ve bitişleri.
  final segParts = <List<(DateTime, DateTime)>>[];
  final segEnd = <DateTime>[];
  var cum = 0;
  for (final m0 in minutes) {
    final m = math.max(0, m0);
    final parts = wall(cum / total * all, (cum + m) / total * all);
    cum += m;
    segParts.add(parts);
    segEnd.add(parts.isEmpty ? finish : parts.last.$2);
  }

  final out = <SwPiece>[];
  switch (mode) {
    case SwDayMode.split:
      for (var i = 0; i < minutes.length; i++) {
        final m = minutes[i];
        if (m <= 0) continue;
        // gün → (çalışılan ms, o gündeki son an)
        final byDay = <DateTime, (int, DateTime)>{};
        for (final (s0, e) in segParts[i]) {
          var s = s0;
          while (s.isBefore(e)) {
            final d = dayOf(s), next = addDays(d, 1);
            final cut = e.isBefore(next) ? e : next;
            final old = byDay[d];
            byDay[d] = ((old?.$1 ?? 0) + cut.difference(s).inMilliseconds, cut);
            s = cut;
          }
        }
        if (byDay.isEmpty) byDay[dayOf(segEnd[i].subtract(_ms))] = (1, segEnd[i]);
        final days = byDay.keys.toList()..sort();
        final share = distributeMinutes(m, [for (final d in days) byDay[d]!.$1]);
        SwPiece? best;
        for (var k = 0; k < days.length; k++) {
          if (share[k] <= 0) continue;
          final d = days[k];
          final last = byDay[d]!.$2;
          // Gece yarısında biten parça o günün 23:59:59.999'unda biter.
          final end = sameDay(last, d) ? last : addDays(d, 1).subtract(_ms);
          final p = SwPiece(i, d, share[k], end);
          if (best == null || p.minutes > best.minutes) best = p;
          out.add(p);
        }
        best?.main = true;
      }
    case SwDayMode.start:
      final d = dayOf(rs.first.$1);
      final last = addDays(d, 1).subtract(_ms);
      final late = [for (var i = 0; i < minutes.length; i++) if (minutes[i] > 0 && segEnd[i].isAfter(last)) i];
      for (var i = 0; i < minutes.length; i++) {
        if (minutes[i] <= 0) continue;
        final k = late.indexOf(i);
        // Gün dışına taşan bölümler günün sonuna arka arkaya dizilir.
        final end = k < 0 ? segEnd[i] : last.subtract(Duration(milliseconds: late.length - 1 - k));
        out.add(SwPiece(i, d, minutes[i], end)..main = true);
      }
    case SwDayMode.end:
      final d = dayOf(finish.subtract(_ms));
      final early = [for (var i = 0; i < minutes.length; i++) if (minutes[i] > 0 && segEnd[i].isBefore(d.add(_ms))) i];
      for (var i = 0; i < minutes.length; i++) {
        if (minutes[i] <= 0) continue;
        final k = early.indexOf(i);
        // Gece yarısından önce biten bölümler 00:00'da biter gibi yazılır.
        final end = k < 0 ? segEnd[i] : d.add(Duration(milliseconds: k));
        out.add(SwPiece(i, d, minutes[i], end)..main = true);
      }
  }
  out.sort((a, b) => a.end.compareTo(b.end));
  return out;
}

/// [m] dakikayı [weights] oranında böler (en büyük kalan yöntemi; toplam [m] kalır).
List<int> distributeMinutes(int m, List<int> weights) {
  if (weights.isEmpty) return [];
  final sum = weights.fold<int>(0, (a, b) => a + math.max(0, b));
  if (sum <= 0) return [m, for (var i = 1; i < weights.length; i++) 0];
  final raw = [for (final w in weights) m * math.max(0, w) / sum];
  final out = [for (final r in raw) r.floor()];
  var left = m - out.fold<int>(0, (a, b) => a + b);
  final order = List.generate(weights.length, (i) => i)..sort((x, y) => (raw[y] - out[y]).compareTo(raw[x] - out[x]));
  for (final i in order) {
    if (left <= 0) break;
    out[i]++;
    left--;
  }
  return out;
}

/// Parçaların gün gün toplamı (sıralı).
List<(DateTime, int)> minutesPerDay(List<SwPiece> pieces) {
  final m = <DateTime, int>{};
  for (final p in pieces) {
    m[p.day] = (m[p.day] ?? 0) + p.minutes;
  }
  final days = m.keys.toList()..sort();
  return [for (final d in days) (d, m[d]!)];
}

/// "Bugün (Sal)", "Dün (Pzt)", "Pzt 28 Ara".
String dayWord(DateTime d) {
  final diff = daysBetween(today(), d);
  final w = trWeekdaysShort[d.weekday - 1];
  if (diff == 0) return 'Bugün ($w)';
  if (diff == -1) return 'Dün ($w)';
  return '$w ${fmtDateShort(d)}';
}
