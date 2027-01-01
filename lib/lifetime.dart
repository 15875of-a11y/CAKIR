// Bugüne kadarki analiz: tüm çalışma kayıtlarından (süre, soru, doğru/yanlış, ders, konu, tür, yer,
// saat, gün, ruh hâli), denemelerden ve hedeflerden çıkarılan özet, gidişat ve yorumlar.
// Uygulamadaki "Bugüne kadarki analiz" ekranı ve PDF'i bunu kullanır.
import 'dart:math' as math;

import 'models.dart';
import 'place.dart';
import 'projections.dart' show accVerdict;
import 'screens/day_journal.dart' show logTimeline;
import 'screens/stopwatch.dart' show moodNames, ratings;
import 'state.dart';
import 'util.dart';
import 'week.dart' show planWeekStart;

/// Toplamlar. Doğruluk yalnız doğru/yanlış girilmiş kayıtlardan hesaplanır (girilmemiş soru %0 sayılmasın).
class LifeAgg {
  int minutes = 0, questions = 0, correct = 0, wrong = 0, logs = 0;

  /// Doğru/yanlış girilmiş kayıtların sorusu, doğrusu, yanlışı.
  int gq = 0, gc = 0, gw = 0;

  /// Soru çözülen kayıtların süresi ve sorusu (saatte soru için).
  int qm = 0, qq = 0;

  void add(StudyLog l) {
    final m = math.max(0, l.minutes);
    minutes += m;
    questions += l.questions;
    correct += l.correct;
    wrong += l.wrong;
    logs++;
    if (l.correct + l.wrong > 0) {
      gq += math.max(l.questions, l.correct + l.wrong);
      gc += l.correct;
      gw += l.wrong;
    }
    if (l.questions > 0 && m > 0) {
      qm += m;
      qq += l.questions;
    }
  }

  /// Başka bir toplamı ekler (günlerden ay çıkarmak için).
  void join(LifeAgg o) {
    minutes += o.minutes;
    questions += o.questions;
    correct += o.correct;
    wrong += o.wrong;
    logs += o.logs;
    gq += o.gq;
    gc += o.gc;
    gw += o.gw;
    qm += o.qm;
    qq += o.qq;
  }

  int get blank => math.max(0, questions - correct - wrong);

  /// Doğruluk (0–1); doğru/yanlış girilmemişse null.
  double? get acc => gq == 0 ? null : gc / gq;

  /// Boş bırakma oranı (doğru/yanlış girilmiş sorularda).
  double? get blankRate => gq == 0 ? null : math.max(0, gq - gc - gw) / gq;
  double get net => correct - wrong / 4;

  /// Doğru/yanlışı girilmemiş soru.
  int get ungraded => math.max(0, questions - gq);

  /// Saatte soru.
  double? get perHour => qm < 15 ? null : qq * 60 / qm;
}

class LifeWeek {
  LifeWeek(this.start);
  final DateTime start;
  final LifeAgg a = LifeAgg();
  int activeDays = 0;
}

class LifeSubject {
  LifeSubject(this.id, this.name);
  final String? id;
  final String name;
  final LifeAgg a = LifeAgg();
  final Set<String> topics = {};
  DateTime? last;
}

class LifeTopic {
  LifeTopic(this.id, this.name, this.subject);
  final String id;
  final String name;
  final String subject;
  final LifeAgg a = LifeAgg();
  DateTime? last;
  TopicStatus status = TopicStatus.none;
}

enum LifeTone { good, warn, info }

class LifeNote {
  const LifeNote(this.tone, this.title, this.text);
  final LifeTone tone;
  final String title;
  final String text;
}

const lifeMoodNames = moodNames;
const lifeRatingNames = ratings;

/// Tür anahtarı → ad.
const lifeKindNames = {
  'video': 'Konu videosu',
  'vsoru': 'Video + soru',
  'kitap': 'Kitap / PDF soru',
  '': 'Diğer / belirtilmemiş',
};

String lifePlaceName(String key) => key.isEmpty ? 'Belirtilmemiş' : (placeOf(key)?.label ?? key);

class LifetimeReport {
  LifetimeReport._(this.s, this.now);
  final AppState s;
  final DateTime now;

  DateTime? first, last;
  final LifeAgg total = LifeAgg();
  int spanDays = 0, activeDays = 0;
  final Map<DateTime, LifeAgg> byDay = {};
  final List<LifeWeek> weeks = [];
  final List<LifeSubject> subjects = [];
  final List<LifeTopic> topics = [];
  final Map<String, LifeAgg> byKind = {};
  final Map<String, LifeAgg> byPlace = {};

  /// Saat saat toplam dakika (0–23), kayıtların başlangıç–bitişine göre.
  final List<int> hourMinutes = List.filled(24, 0);

  /// Haftanın günlerine göre toplam dakika ve o günden kaç tane geçtiği (0 Pzt … 6 Paz).
  final List<int> weekdayMinutes = List.filled(7, 0), weekdayCount = List.filled(7, 0);

  /// Ruh hâli (0 çok kötü … 4 harika) ve verim (0 boşa geçti … 3 çok verimli).
  final Map<int, LifeAgg> byMood = {};
  final Map<int, int> ratingCount = {};
  int longestStreak = 0, currentStreak = 0;
  DateTime? bestDay, bestQDay;

  /// Bugün hariç geçen günlerde asgariyi / hedefi tutan gün sayısı ve gün sayısı.
  int daysMin = 0, daysTarget = 0, pastDays = 0;

  /// Biten haftalarda haftalık soru hedefini tutan hafta sayısı ve biten hafta sayısı.
  int weeksGoal = 0, pastWeeks = 0;
  final List<MockExam> exams = [];
  final List<LifeNote> notes = [];
  final List<String> tips = [];
  int daysToExam = 0;

  bool get isEmpty => total.logs == 0;
  String get name => s.settings.name.trim();

  /// Çalışılan günlerde ortalama ve tüm güne yayılmış ortalama (dk).
  int get avgActive => activeDays == 0 ? 0 : (total.minutes / activeDays).round();
  int get avgAll => spanDays == 0 ? 0 : (total.minutes / spanDays).round();

  /// Son [days] gün (bugün dahil) ve ondan önceki [days] günün toplamı.
  (LifeAgg, LifeAgg) window(int days) {
    final t0 = dayOf(now);
    final a = LifeAgg(), b = LifeAgg();
    for (final e in byDay.entries) {
      final back = daysBetween(e.key, t0);
      final dst = back >= 0 && back < days ? a : (back >= days && back < 2 * days ? b : null);
      if (dst == null) continue;
      dst
        ..minutes += e.value.minutes
        ..questions += e.value.questions
        ..gq += e.value.gq
        ..gc += e.value.gc
        ..gw += e.value.gw
        ..logs += e.value.logs;
    }
    return (a, b);
  }

  /// En çok çalışılan saat aralığı (2 saatlik), ör. (20, 22).
  (int, int)? get peakHours {
    var best = -1, bi = 0;
    for (var h = 0; h < 24; h++) {
      final v = hourMinutes[h] + hourMinutes[(h + 1) % 24];
      if (v > best) {
        best = v;
        bi = h;
      }
    }
    return best <= 0 ? null : (bi, (bi + 2) % 24);
  }
}

String _pct(double r) => '%${(r * 100).round()}';
String _hours(int m) {
  if (m < 60) return '$m dk';
  final h = m / 60;
  return h >= 10 ? '${fmtInt(h.round())} saat' : '${h.toStringAsFixed(1).replaceAll('.', ',')} saat';
}

/// Büyük net: binlik noktalı ("1.984,75").
String fmtBigNet(double n) {
  final a = n.abs();
  final i = a.floor();
  final d = fmtNet(a - i);
  return '${n < 0 ? '-' : ''}${fmtInt(i)}${d == '0' ? '' : d.substring(1)}';
}

/// Bugüne kadarki analiz.
LifetimeReport buildLifetime(AppState s, {DateTime? now}) {
  final r = LifetimeReport._(s, now ?? DateTime.now());
  final t0 = dayOf(r.now);
  final logs = [for (final l in s.logs) if (!dayOf(l.date).isAfter(t0)) l]..sort((a, b) => a.date.compareTo(b.date));
  r.exams.addAll([...s.mockExams]..sort((a, b) => a.date.compareTo(b.date)));
  r.daysToExam = daysBetween(t0, dayOf(s.settings.examDate));
  if (logs.isEmpty) {
    _notes(r);
    return r;
  }

  final subs = <String?, LifeSubject>{};
  final tops = <String, LifeTopic>{};
  for (final l in logs) {
    final d = dayOf(l.date);
    r.total.add(l);
    r.byDay.putIfAbsent(d, LifeAgg.new).add(l);
    final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
    final sid = l.subjectId ?? t?.unit.subject.id;
    final sb = subs.putIfAbsent(sid, () => LifeSubject(sid, sid == null ? 'Karışık / dersi yok' : (s.curriculum.subjectById[sid]?.fullName ?? sid)));
    sb.a.add(l);
    sb.last = d;
    if (l.topicId != null) {
      sb.topics.add(l.topicId!);
      final tp = tops.putIfAbsent(
        l.topicId!,
        () => LifeTopic(l.topicId!, t?.name ?? 'Eski konu', t == null ? sb.name : '${t.unit.subject.id.startsWith('tyt') ? 'TYT' : 'AYT'} ${t.unit.subject.name}'),
      );
      tp.a.add(l);
      tp.last = d;
    }
    r.byKind.putIfAbsent(lifeKindNames.containsKey(l.kind) ? l.kind : '', LifeAgg.new).add(l);
    r.byPlace.putIfAbsent(l.place, LifeAgg.new).add(l);
    r.weekdayMinutes[d.weekday - 1] += math.max(0, l.minutes);
    // Kayıtta ruh hâli 1–5, verim 1–4 tutulur; burada sıra numarası (0'dan) kullanılır.
    if (l.mood != null && l.mood! >= 1 && l.mood! <= 5) r.byMood.putIfAbsent(l.mood! - 1, LifeAgg.new).add(l);
    if (l.rating != null && l.rating! >= 1 && l.rating! <= 4) r.ratingCount[l.rating! - 1] = (r.ratingCount[l.rating! - 1] ?? 0) + 1;
  }
  r.subjects.addAll(subs.values.toList()..sort((a, b) => b.a.minutes.compareTo(a.a.minutes)));
  for (final tp in tops.values) {
    tp.status = s.statusOf(tp.id);
  }
  r.topics.addAll(tops.values.toList()..sort((a, b) => b.a.minutes.compareTo(a.a.minutes)));

  // Saatler: birlikte kaydedilen bölümler arka arkaya dizilir (günlükteki gibi).
  final perDay = <DateTime, List<StudyLog>>{};
  for (final l in logs) {
    perDay.putIfAbsent(dayOf(l.date), () => []).add(l);
  }
  final hourMs = List<int>.filled(24, 0);
  for (final ls in perDay.values) {
    for (final (_, a, b) in logTimeline(ls)) {
      var x = a;
      while (x.isBefore(b)) {
        final next = DateTime(x.year, x.month, x.day, x.hour + 1);
        final end = next.isBefore(b) ? next : b;
        hourMs[x.hour] += end.difference(x).inMilliseconds;
        x = end;
      }
    }
  }
  for (var h = 0; h < 24; h++) {
    r.hourMinutes[h] = (hourMs[h] / 60000).round();
  }

  // Gün gün: aralık, aktif gün, seri, en iyi gün, hedef tutma.
  r.first = dayOf(logs.first.date);
  r.last = dayOf(logs.last.date);
  r.spanDays = daysBetween(r.first!, t0) + 1;
  var run = 0, bestM = 0, bestQ = 0;
  final minMin = s.settings.minMinutes;
  for (var d = r.first!; !d.isAfter(t0); d = addDays(d, 1)) {
    r.weekdayCount[d.weekday - 1]++;
    final a = r.byDay[d];
    final active = a != null && (a.minutes > 0 || a.questions > 0);
    if (active) {
      r.activeDays++;
      run++;
      r.longestStreak = math.max(r.longestStreak, run);
    } else if (!sameDay(d, t0)) {
      run = 0;
    }
    if (a != null && a.minutes > bestM) {
      bestM = a.minutes;
      r.bestDay = d;
    }
    if (a != null && a.questions > bestQ) {
      bestQ = a.questions;
      r.bestQDay = d;
    }
    if (!sameDay(d, t0)) {
      r.pastDays++;
      final m = a?.minutes ?? 0;
      if (minMin > 0 && m >= minMin) r.daysMin++;
      if (m >= s.targetFor(d)) r.daysTarget++;
    }
  }
  r.currentStreak = run;

  // Haftalar: hafta başı ayarından (cumartesi), ilk kaydın haftasından bu haftaya.
  final w0 = planWeekStart(s, r.first!), wNow = planWeekStart(s, t0);
  for (var w = w0; !w.isAfter(wNow); w = addDays(w, 7)) {
    final lw = LifeWeek(w);
    for (var i = 0; i < 7; i++) {
      final a = r.byDay[addDays(w, i)];
      if (a == null) continue;
      lw.a
        ..minutes += a.minutes
        ..questions += a.questions
        ..correct += a.correct
        ..wrong += a.wrong
        ..gq += a.gq
        ..gc += a.gc
        ..gw += a.gw
        ..logs += a.logs;
      if (a.minutes > 0 || a.questions > 0) lw.activeDays++;
    }
    r.weeks.add(lw);
    if (w.isBefore(wNow)) {
      r.pastWeeks++;
      if (s.settings.weeklyQuestions > 0 && lw.a.questions >= s.settings.weeklyQuestions) r.weeksGoal++;
    }
  }
  _notes(r);
  return r;
}

// ---------------------------------------------------------------------------
// Yorumlar ve öneriler
// ---------------------------------------------------------------------------

void _notes(LifetimeReport r) {
  final s = r.s;
  final t = r.total;
  final notes = r.notes, tips = r.tips;
  if (r.isEmpty) {
    notes.add(const LifeNote(LifeTone.info, 'Henüz kayıt yok', 'Kronometreyle ya da elle kayıt girdikçe analiz burada dolar.'));
    return;
  }

  // 1) Genel
  final ratio = r.spanDays == 0 ? 0.0 : r.activeDays / r.spanDays;
  notes.add(LifeNote(
    ratio >= .8 ? LifeTone.good : (ratio >= .55 ? LifeTone.info : LifeTone.warn),
    'Süreklilik',
    '${fmtDate(r.first!)} – bugün arası ${r.spanDays} günün ${r.activeDays} gününde çalıştın (${_pct(ratio)}). '
        'Toplam ${_hours(t.minutes)}, ${fmtInt(t.questions)} soru. En uzun seri ${r.longestStreak} gün'
        '${r.currentStreak > 0 ? ', şu anki seri ${r.currentStreak} gün' : ''}.',
  ));

  // 2) Gidişat: son 4 hafta / önceki 4 hafta (kısa geçmişte 1 hafta)
  final win = r.spanDays >= 35 ? 28 : (r.spanDays >= 14 ? 7 : 0);
  if (win > 0) {
    final (a, b) = r.window(win);
    final am = a.minutes / win, bm = b.minutes / win;
    final label = win == 28 ? 'Son 4 hafta' : 'Son 7 gün';
    final prev = win == 28 ? 'önceki 4 haftaya' : 'önceki 7 güne';
    if (bm > 0) {
      final ch = (am - bm) / bm;
      notes.add(LifeNote(
        ch >= .05 ? LifeTone.good : (ch <= -.10 ? LifeTone.warn : LifeTone.info),
        'Gidişat',
        '$label günlük ortalaman ${fmtMinutes(am.round())}; $prev göre ${ch >= 0 ? '%${(ch * 100).round()} arttı' : '%${(-ch * 100).round()} azaldı'}. '
            'Soru: ${fmtInt(a.questions)} (önce ${fmtInt(b.questions)}).',
      ));
    } else {
      notes.add(LifeNote(LifeTone.info, 'Gidişat', '$label günlük ortalaman ${fmtMinutes(am.round())}, ${fmtInt(a.questions)} soru.'));
    }
  }

  // 3) Günlük hedef
  final tgt = s.hourTargets;
  if (r.pastDays > 0) {
    final hit = r.daysTarget / r.pastDays;
    notes.add(LifeNote(
      hit >= .6 ? LifeTone.good : (hit >= .35 ? LifeTone.info : LifeTone.warn),
      'Günlük hedef',
      'Çalıştığın günlerde ortalama ${fmtMinutes(r.avgActive)}, tüm günlere yayınca ${fmtMinutes(r.avgAll)}. '
          'Hedefi (${fmtMinutes(tgt.target)}) ${r.pastDays} günün ${r.daysTarget} gününde tuttun'
          '${tgt.min > 0 ? '; asgariyi (${fmtMinutes(tgt.min)}) ${r.daysMin} gün' : ''}.',
    ));
  }

  // 4) Soru ve doğruluk
  final acc = t.acc;
  if (t.questions > 0) {
    final ph = t.perHour;
    final parts = <String>['${fmtInt(t.questions)} soru çözdün${ph != null ? ', saatte ortalama ${ph.round()} soru' : ''}.'];
    if (acc != null) {
      final (v, _) = accVerdict(acc);
      parts.add('Doğru/yanlış girdiğin ${fmtInt(t.gq)} soruda doğruluk ${_pct(acc)} ($v), net ${fmtBigNet(t.gc - t.gw / 4)}.');
      final br = t.blankRate ?? 0;
      if (br >= .12) parts.add('Boş bırakma oranın ${_pct(br)}.');
    }
    if (t.ungraded > 0) parts.add('${fmtInt(t.ungraded)} sorunun doğru/yanlışı girilmemiş; doğruluğa katılmadı.');
    notes.add(LifeNote(acc == null ? LifeTone.info : (acc >= .7 ? LifeTone.good : (acc >= .5 ? LifeTone.info : LifeTone.warn)), 'Sorular', parts.join(' ')));
    if (t.ungraded > t.questions * .15) tips.add('Soru girerken doğru ve yanlışı da yaz: ${fmtInt(t.ungraded)} sorunun sonucu yok, zayıf konular eksik görünüyor.');
    if ((t.blankRate ?? 0) >= .15) tips.add('Boş oranın ${_pct(t.blankRate!)}: süre tutarak çöz, emin olmadığını işaretleyip sonra dön.');
  }

  // 5) Dersler
  final named = [for (final x in r.subjects) if (x.id != null) x];
  if (named.isNotEmpty && t.minutes > 0) {
    final top = named.first;
    final share = top.a.minutes / t.minutes;
    final graded = [for (final x in named) if (x.a.gq >= 30) x]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
    final parts = <String>['En çok ${top.name} çalıştın: ${_hours(top.a.minutes)} (${_pct(share)}).'];
    if (graded.length >= 2) {
      parts.add('En yüksek doğruluk ${graded.last.name} (${_pct(graded.last.a.acc!)}), en düşük ${graded.first.name} (${_pct(graded.first.a.acc!)}).');
      if (graded.first.a.acc! < .6) tips.add('${graded.first.name}: doğruluk ${_pct(graded.first.a.acc!)}. Konu tekrarı yap, sonra 15–20 soruluk kısa testlerle ilerle.');
    }
    notes.add(LifeNote(share > .45 && named.length > 2 ? LifeTone.warn : LifeTone.info, 'Dersler', parts.join(' ')));
    if (share > .45 && named.length > 2) tips.add('Sürenin ${_pct(share)}\'i ${top.name}\'e gitmiş; diğer derslere de haftalık pay ayır.');
  }

  // 6) İhmal edilen dersler (görünür derslerden)
  final t0 = dayOf(r.now);
  final idle = <String>[];
  final never = <String>[];
  final seen = {for (final x in named) x.id: x};
  for (final e in s.curriculum.exams) {
    for (final sb in s.visibleSubjects(e)) {
      final x = seen[sb.id];
      if (x == null) {
        never.add(sb.fullName);
      } else if (x.last != null && daysBetween(x.last!, t0) >= 14) {
        idle.add('${sb.fullName} (${daysBetween(x.last!, t0)} gün)');
      }
    }
  }
  if (idle.isNotEmpty || never.isNotEmpty) {
    notes.add(LifeNote(
      LifeTone.warn,
      'Uzak kaldığın dersler',
      [
        if (idle.isNotEmpty) '2 haftadır çalışılmayan: ${idle.take(5).join(', ')}.',
        if (never.isNotEmpty) 'Hiç kaydı olmayan: ${never.take(6).join(', ')}${never.length > 6 ? ' ve ${never.length - 6} ders daha' : ''}.',
      ].join(' '),
    ));
    if (idle.isNotEmpty) tips.add('${idle.first.split(' (').first} için bu hafta en az 2 oturum ayır; uzun ara konuları unutturur.');
  }

  // 7) Zayıf konular
  final weak = [for (final x in r.topics) if (x.a.gq >= 15 && x.a.acc! < .6) x]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
  if (weak.isNotEmpty) {
    tips.add('Doğruluğu düşük konulara dön: ${weak.take(3).map((x) => '${x.name} (${_pct(x.a.acc!)})').join(', ')}.');
  }

  // 8) Çalışma türü
  final kinded = r.byKind.entries.where((e) => e.key.isNotEmpty).fold<int>(0, (a, e) => a + e.value.minutes);
  final video = r.byKind['video']?.minutes ?? 0;
  if (kinded >= 120) {
    final vs = video / kinded;
    notes.add(LifeNote(
      vs > .5 ? LifeTone.warn : LifeTone.info,
      'Çalışma türü',
      'Türünü seçtiğin sürenin ${_pct(vs)}\'i konu videosu, ${_pct(1 - vs)}\'i soru çözme (video+soru ve kitap/PDF).',
    ));
    if (vs > .5) tips.add('Video payın yüksek (${_pct(vs)}). Her videodan sonra o konudan en az 20 soru çöz.');
  }

  // 9) Saat ve gün
  final pk = r.peakHours;
  final avgs = [for (var i = 0; i < 7; i++) r.weekdayCount[i] == 0 ? 0.0 : r.weekdayMinutes[i] / r.weekdayCount[i]];
  var bi = 0, wi = 0;
  for (var i = 1; i < 7; i++) {
    if (avgs[i] > avgs[bi]) bi = i;
    if (avgs[i] < avgs[wi]) wi = i;
  }
  if (pk != null) {
    notes.add(LifeNote(
      LifeTone.info,
      'Saat ve gün',
      'En çok ${pk.$1.toString().padLeft(2, '0')}:00–${pk.$2.toString().padLeft(2, '0')}:00 arası çalışıyorsun. '
          'En verimli gün ${trWeekdays[bi]} (ortalama ${fmtMinutes(avgs[bi].round())}), en zayıf ${trWeekdays[wi]} (${fmtMinutes(avgs[wi].round())}).',
    ));
    tips.add('Zor dersleri ${pk.$1.toString().padLeft(2, '0')}:00–${pk.$2.toString().padLeft(2, '0')}:00 arasına koy; ${trWeekdays[wi]} günleri için küçük ama kesin bir hedef belirle.');
  }

  // 10) Yer
  final pl = r.byPlace.entries.where((e) => e.key.isNotEmpty).toList()..sort((a, b) => b.value.minutes.compareTo(a.value.minutes));
  if (pl.isNotEmpty) {
    final g = [for (final e in pl) if (e.value.gq >= 40) e]..sort((a, b) => b.value.acc!.compareTo(a.value.acc!));
    notes.add(LifeNote(
      LifeTone.info,
      'Yer',
      'En çok ${lifePlaceName(pl.first.key)} çalıştın (${_hours(pl.first.value.minutes)}).'
          '${g.length >= 2 && g.first.value.acc! - g.last.value.acc! >= .08 ? ' Doğruluğun ${lifePlaceName(g.first.key)} ${_pct(g.first.value.acc!)}, ${lifePlaceName(g.last.key)} ${_pct(g.last.value.acc!)}.' : ''}',
    ));
  }

  // 11) Ruh hâli
  final hi = LifeAgg(), lo = LifeAgg();
  for (final e in r.byMood.entries) {
    final dst = e.key >= 3 ? hi : (e.key <= 1 ? lo : null);
    if (dst == null) continue;
    dst
      ..gq += e.value.gq
      ..gc += e.value.gc
      ..minutes += e.value.minutes;
  }
  if (hi.gq >= 30 && lo.gq >= 30) {
    notes.add(LifeNote(
      LifeTone.info,
      'Ruh hâli',
      'Kendini iyi hissettiğin oturumlarda doğruluk ${_pct(hi.acc!)}, kötü hissettiğinde ${_pct(lo.acc!)}.',
    ));
  }

  // 12) Haftalık soru hedefi
  if (r.pastWeeks > 0 && s.settings.weeklyQuestions > 0) {
    notes.add(LifeNote(
      r.weeksGoal / r.pastWeeks >= .6 ? LifeTone.good : LifeTone.info,
      'Haftalık soru hedefi',
      'Biten ${r.pastWeeks} haftanın ${r.weeksGoal} haftasında ${fmtInt(s.settings.weeklyQuestions)} soru hedefini tuttun (haftalar ${trWeekdays[s.settings.planDay - 1].toLowerCase()} başlar).',
    ));
  }

  // 13) Denemeler
  for (final kind in ['TYT', 'AYT']) {
    final ex = [for (final m in r.exams) if (m.kind == kind) m];
    if (ex.isEmpty) continue;
    final f = ex.first.net, l = ex.last.net;
    notes.add(LifeNote(
      ex.length >= 2 ? (l >= f ? LifeTone.good : LifeTone.warn) : LifeTone.info,
      '$kind denemeleri',
      ex.length == 1
          ? '1 deneme: ${fmtNet(l)} net.'
          : '${ex.length} deneme: ilk ${fmtNet(f)} net, son ${fmtNet(l)} net (${l >= f ? '+' : ''}${fmtNet(l - f)}). En iyi ${fmtNet(ex.map((x) => x.net).reduce(math.max))}.',
    ));
  }

  // 14) YKS'ye kalan
  if (r.daysToExam > 0) {
    final (a, _) = r.window(28);
    final perDay = a.minutes / math.min(28, math.max(1, r.spanDays));
    notes.add(LifeNote(
      LifeTone.info,
      'YKS\'ye kalan',
      'YKS\'ye ${r.daysToExam} gün var. Son dönemdeki temponla (günde ${fmtMinutes(perDay.round())}) sınava kadar yaklaşık ${_hours((perDay * r.daysToExam).round())} daha çalışırsın.',
    ));
  }
  if (r.spanDays > 0 && r.activeDays / r.spanDays < .6) {
    tips.add('Her gün en az ${fmtMinutes(math.max(30, s.hourTargets.min))} çalış: zinciri kırmamak, uzun ama seyrek günlerden iyidir.');
  }
}
