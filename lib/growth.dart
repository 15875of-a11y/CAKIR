import 'dart:math' as math;

import 'state.dart';
import 'util.dart';
import 'week.dart' show planWeekStart;

/// Isı haritası yoğunluğu (0–4): günlük hedefe göre. 0 çalışılmadı, 4 hedef tamam.
int heatLevel(int minutes, int target) {
  if (minutes <= 0) return 0;
  final t = target <= 0 ? 240 : target;
  final r = minutes / t;
  if (r >= 1) return 4;
  if (r >= 0.6) return 3;
  if (r >= 0.3) return 2;
  return 1;
}

/// Kişisel gelişim analizi: tek bir gözlem ve (varsa) öneri. Hepsi gerçek kayıtlardan.
class Insight {
  Insight(this.title, this.body, {this.tip, this.good});
  final String title, body;
  final String? tip;

  /// true olumlu, false dikkat, null nötr.
  final bool? good;
}

class GrowthAnalysis {
  GrowthAnalysis._();
  final List<Insight> items = [];

  /// Analiz için yeterli veri yoksa açıklama.
  String? notEnough;

  /// Son 7 gün (bugün dahil) günlük dakikalar, eskiden yeniye.
  List<int> last7 = const [];
  int week = 0, prevWeek = 0;
}

String _pct(double v) => '%${(v.abs() * 100).round()}';

GrowthAnalysis analyzeGrowth(AppState s, {DateTime? now}) {
  final a = GrowthAnalysis._();
  final t0 = dayOf(now ?? DateTime.now());
  final mins = <DateTime, int>{};
  final qs = <DateTime, int>{};
  final cor = <DateTime, int>{};
  final graded = <DateTime, int>{};
  final subMin = <String, Map<DateTime, int>>{};
  final hourMin = List<int>.filled(24, 0);
  for (final l in s.logs) {
    final d = dayOf(l.date);
    mins[d] = (mins[d] ?? 0) + math.max(0, l.minutes);
    qs[d] = (qs[d] ?? 0) + math.max(0, l.questions);
    if (l.correct + l.wrong > 0) {
      cor[d] = (cor[d] ?? 0) + l.correct;
      graded[d] = (graded[d] ?? 0) + math.max(l.questions, l.correct + l.wrong);
    }
    final sub = s.curriculum.topicById[l.topicId]?.subject.id ?? l.subjectId;
    if (sub != null) {
      final m = subMin.putIfAbsent(sub, () => {});
      m[d] = (m[d] ?? 0) + math.max(0, l.minutes);
    }
    if (daysBetween(d, t0) <= 28 && l.minutes > 0) {
      // Dakikaları başladığı saatten itibaren saatlere dağıt.
      var at = l.date.subtract(Duration(minutes: l.minutes));
      var left = l.minutes;
      while (left > 0) {
        final inHour = math.min(left, 60 - at.minute);
        hourMin[at.hour] += inHour;
        left -= inHour;
        at = at.add(Duration(minutes: inHour));
      }
    }
  }
  int sumRange(Map<DateTime, int> m, int fromAgo, int toAgo) {
    var n = 0;
    for (var i = fromAgo; i <= toAgo; i++) {
      n += m[addDays(t0, -i)] ?? 0;
    }
    return n;
  }

  a.last7 = [for (var i = 6; i >= 0; i--) mins[addDays(t0, -i)] ?? 0];
  a.week = sumRange(mins, 0, 6);
  a.prevWeek = sumRange(mins, 7, 13);
  final active28 = [for (var i = 0; i < 28; i++) if ((mins[addDays(t0, -i)] ?? 0) > 0) i].length;
  if (s.logs.isEmpty || active28 < 3) {
    a.notEnough = 'Analiz için son 4 haftada en az 3 gün çalışma kaydı gerekiyor. Şimdilik $active28 gün var.';
    return a;
  }

  // 1) Haftalık süre
  final avg7 = a.week / 7;
  if (a.prevWeek >= 60) {
    final ch = (a.week - a.prevWeek) / a.prevWeek;
    a.items.add(Insight(
      'Bu hafta ${fmtMinutes(a.week)}',
      'Son 7 günde ${fmtMinutes(a.week)} çalıştın; önceki 7 güne göre ${_pct(ch)} ${ch >= 0 ? 'fazla' : 'az'}. Günlük ortalaman ${fmtMinutes(avg7.round())}.',
      good: ch >= -0.05,
      tip: ch < -0.15 ? 'Düşüş var: yarın ilk işin 50 dakikalık tek bir oturum olsun, tempoyu oradan geri kur.' : null,
    ));
  } else {
    a.items.add(Insight('Bu hafta ${fmtMinutes(a.week)}', 'Son 7 günde günlük ortalaman ${fmtMinutes(avg7.round())}. Karşılaştırma için önceki haftada yeterli kayıt yok.'));
  }

  // 2) Hedef tutturma
  var goalDays = 0, targetDays = 0;
  for (var i = 1; i <= 28; i++) {
    final d = addDays(t0, -i);
    if (s.settings.startDate != null && d.isBefore(dayOf(s.settings.startDate!))) continue;
    targetDays++;
    if ((mins[d] ?? 0) >= s.targetFor(d)) goalDays++;
  }
  if (targetDays >= 7) {
    final r = goalDays / targetDays;
    a.items.add(Insight(
      'Hedef tutturma ${_pct(r)}',
      'Son $targetDays günün $goalDays gününde günlük saat hedefine ulaştın.',
      good: r >= 0.6,
      tip: r < 0.4 ? 'Hedef uzak kalıyor olabilir: önce haftada 4 gün tutturabileceğin bir hedefle başla, sonra artır.' : null,
    ));
  }

  // 3) Ders değişimleri (son 14 gün / önceki 14 gün)
  final changes = <(String, int, int)>[];
  for (final e in subMin.entries) {
    final now14 = sumRange(e.value, 0, 13), prev14 = sumRange(e.value, 14, 27);
    if (now14 + prev14 >= 90) changes.add((e.key, now14, prev14));
  }
  String name(String id) => s.curriculum.subjectById[id]?.fullName ?? id;
  if (changes.isNotEmpty) {
    changes.sort((x, y) => (y.$2 - y.$3).compareTo(x.$2 - x.$3));
    final up = changes.first;
    if (up.$3 >= 30 && up.$2 > up.$3 * 1.1) {
      a.items.add(Insight('${name(up.$1)} yükselişte', 'Son 14 günde ${name(up.$1)} çalışma süren ${_pct((up.$2 - up.$3) / up.$3)} arttı (${fmtMinutes(up.$3)} → ${fmtMinutes(up.$2)}).', good: true));
    }
    final down = changes.last;
    if (down.$3 >= 60 && down.$2 < down.$3 * 0.75) {
      a.items.add(Insight(
        '${name(down.$1)} geride kalıyor',
        'Son 14 günde ${name(down.$1)} çalışman ${_pct((down.$3 - down.$2) / down.$3)} azaldı (${fmtMinutes(down.$3)} → ${fmtMinutes(down.$2)}).',
        good: false,
        tip: 'Bu hafta ${name(down.$1)} için iki kısa oturum planla; konu tekrarı + 20 soru yeterli.',
      ));
    }
    final m28 = [
      for (final e in subMin.entries) (e.key, sumRange(e.value, 0, 27)),
    ]..sort((x, y) => y.$2.compareTo(x.$2));
    if (m28.length >= 2 && m28.first.$2 > 0) {
      final least = m28.lastWhere((x) => x.$2 > 0, orElse: () => m28.last);
      a.items.add(Insight(
        'En çok ${name(m28.first.$1)}',
        'Son 4 haftada en çok ${name(m28.first.$1)} (${fmtMinutes(m28.first.$2)}), en az ${name(least.$1)} (${fmtMinutes(least.$2)}) çalıştın.',
      ));
    }
  }

  // 4) Verimli saatler
  final total28 = hourMin.fold(0, (x, y) => x + y);
  if (total28 >= 300) {
    var best = 0, bestSum = -1;
    for (var h = 0; h < 24; h++) {
      final w = hourMin[h] + hourMin[(h + 1) % 24] + hourMin[(h + 2) % 24];
      if (w > bestSum) {
        bestSum = w;
        best = h;
      }
    }
    a.items.add(Insight(
      'En çok ${best.toString().padLeft(2, '0')}:00–${((best + 3) % 24).toString().padLeft(2, '0')}:00',
      'Son 4 haftadaki çalışmanın ${_pct(bestSum / total28)}\'i bu üç saatte. Zor konuları bu saatlere koy.',
    ));
  }

  // 5) Doğruluk eğilimi
  final c14 = sumRange(cor, 0, 13), g14 = sumRange(graded, 0, 13);
  final cp = sumRange(cor, 14, 27), gp = sumRange(graded, 14, 27);
  if (g14 >= 60 && gp >= 60) {
    final now = c14 / g14, prev = cp / gp;
    final diff = now - prev;
    a.items.add(Insight(
      'Doğruluk ${_pct(now)}',
      'Son 14 günde soruların ${_pct(now)}\'ini doğru yaptın; önceki 14 günde ${_pct(prev)}\'iydi (${diff >= 0 ? '+' : '−'}${(diff.abs() * 100).round()} puan).',
      good: diff >= -0.02,
      tip: diff < -0.05 ? 'Doğruluk düşüyor: hız yerine yanlış kontrolüne zaman ayır, nedenini yaz.' : null,
    ));
  }

  // 6) İstikrar
  a.items.add(Insight(
    'İstikrar: 28 günün $active28 günü',
    active28 >= 24
        ? 'Neredeyse her gün masadasın. Bu istikrar sınav günü en büyük avantajın olacak.'
        : 'Son 4 haftada $active28 gün çalıştın.',
    good: active28 >= 20,
    tip: active28 < 18 ? 'Boş günleri azalt: en kötü günde bile 30 dakika + 20 soru kuralı koy.' : null,
  ));

  // Hafta soru hedefi (varsa)
  final ws = planWeekStart(s, t0);
  final wq = sumRange(qs, 0, daysBetween(ws, t0));
  if (wq > 0) {
    a.items.add(Insight('Bu hafta ${fmtInt(wq)} soru', 'Hafta başından (${fmtDateShort(ws)}) beri ${fmtInt(wq)} soru çözdün.'));
  }
  return a;
}

/// Sanal çalışma odası: seviye yükseldikçe açılan eşyalar.
class RoomItem {
  const RoomItem(this.id, this.name, this.level, this.desc);
  final String id, name, desc;
  final int level;
}

const roomItems = <RoomItem>[
  RoomItem('masa', 'Çalışma masası', 1, 'Her şey bir masayla başlar.'),
  RoomItem('lamba', 'Masa lambası', 3, 'Gece çalışmalarına ışık.'),
  RoomItem('bitki', 'Saksı çiçeği', 5, 'İstikrarlı rütbesiyle gelir; seri uzadıkça büyür.'),
  RoomItem('raf', 'Kitaplık', 8, 'Bitirdiğin konu ve çalışma saati arttıkça kitaplar dolar.'),
  RoomItem('pencere', 'Pencere', 12, 'Disiplinli rütbesi: dışarıda gerçek saate göre gece ya da gündüz.'),
  RoomItem('pano', 'Geri sayım panosu', 16, 'YKS\'ye kalan gün duvarda.'),
  RoomItem('ekran', 'Bilgisayar', 22, 'Kararlı rütbesi: masada parlayan ekran.'),
  RoomItem('hali', 'Halı ve büyük bitki', 28, 'Oda ısınıyor.'),
  RoomItem('kupa', 'Kupa rafı', 35, 'Uzman rütbesi: altın ve elmas rozetlerin kupaya dönüşür.'),
  RoomItem('dag', 'Zirve tablosu', 50, 'Zirveye doğru: duvarda dağ tablosu.'),
  RoomItem('neon', 'ÇAKIR tabelası', 70, 'Efsane: neon ÇAKIR yazısı.'),
];
