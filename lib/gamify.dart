import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Color, IconData, Icons;

import 'models.dart';
import 'state.dart';
import 'util.dart';

// ---------------------------------------------------------------------------
// XP ve seviye: hepsi girdiğin kayıtlardan hesaplanır (saklanmaz, iki cihazda aynı çıkar).
// Uygulamayı açık bırakmak XP kazandırmaz: kayıt başına en çok 4 saat, günde en çok 15 saat sayılır.
// ---------------------------------------------------------------------------

/// XP kuralları (ekranda da bu liste gösterilir).
const xpRules = <(String, String)>[
  ('Çalışma', 'Her dakika 1 XP. Tek kayıtta en çok 4 saat, bir günde en çok 15 saat sayılır.'),
  ('Uzun oturum', '25 dk ve üzeri oturum +10, 50 dk +20, 90 dk +35 XP.'),
  ('Soru', 'Çözdüğün her soru 1 XP, her doğru +1 XP (günde en çok 400 + 400).'),
  ('Günlük hedef', 'Günün saat hedefine ulaşınca +60 XP.'),
  ('Seri', 'Arka arkaya her 7 günde +100 XP (günde en az 30 dk ya da 20 soru).'),
  ('Deneme', 'Girdiğin her deneme +80 XP.'),
  ('Yanlış kontrolü', 'Kontrol ettiğin her yanlış / boş soru +3 XP.'),
  ('Konu', 'Bitirdiğin her konu +25 XP.'),
];

/// Rütbeler: seviye aralıkları.
class Rank {
  const Rank(this.name, this.from, this.color, this.icon, this.motto);
  final String name;
  final int from;
  final Color color;
  final IconData icon;
  final String motto;
}

const ranks = <Rank>[
  Rank('Başlangıç', 1, Color(0xFF94A3B8), Icons.spa_rounded, 'Her büyük yol bir adımla başlar.'),
  Rank('İstikrarlı', 5, Color(0xFF34D399), Icons.trending_up_rounded, 'Her gün biraz: alışkanlık oturuyor.'),
  Rank('Disiplinli', 12, Color(0xFF38BDF8), Icons.shield_rounded, 'Canın istemese de masaya oturuyorsun.'),
  Rank('Kararlı', 22, Color(0xFF5B8CFF), Icons.bolt_rounded, 'Hedefin net, temposu oturmuş.'),
  Rank('Uzman', 35, Color(0xFFA78BFA), Icons.auto_awesome_rounded, 'Konular yerine oturdu, soru hızı arttı.'),
  Rank('Zirveye doğru', 50, Color(0xFFF59E0B), Icons.landscape_rounded, 'Zirve göründü; son düzlük.'),
  Rank('Efsane', 70, Color(0xFFFF6B9A), Icons.local_fire_department_rounded, 'Bu emeği az kişi verir.'),
];

Rank rankOf(int level) => ranks.lastWhere((r) => level >= r.from);
Rank? nextRank(int level) => ranks.where((r) => r.from > level).firstOrNull;

/// [n]. seviyeden bir sonrakine geçmek için gereken XP.
int xpNeed(int n) => 150 + 45 * (n - 1);

/// [level]. seviyeye ulaşmak için gereken toplam XP.
int xpForLevel(int level) {
  final n = level - 1;
  return 150 * n + 45 * n * (n - 1) ~/ 2;
}

int levelForXp(int xp) {
  var l = 1;
  while (xpForLevel(l + 1) <= xp) {
    l++;
  }
  return l;
}

/// Bir günün toplamları (XP sınırları uygulanmış).
class GameDay {
  GameDay(this.day);
  final DateTime day;
  int minutes = 0, rawMinutes = 0, questions = 0, correct = 0, logs = 0, xp = 0;
  final Set<String> subjects = {};
  bool early = false;
  bool goal = false;
  bool get active => rawMinutes >= 30 || questions >= 20;
}

class GameBadge {
  const GameBadge(this.id, this.name, this.desc, this.icon, this.tier, {this.goal = 1});
  final String id, name, desc;
  final IconData icon;

  /// 0 bronz, 1 gümüş, 2 altın, 3 elmas.
  final int tier;

  /// İlerleme çubuğu için hedef (saat, soru, gün...).
  final int goal;
}

const tierColors = [Color(0xFFD08C5B), Color(0xFFB8C4D6), Color(0xFFFFC94D), Color(0xFF67E8F9)];
const tierNames = ['Bronz', 'Gümüş', 'Altın', 'Elmas'];

const gameBadges = <GameBadge>[
  GameBadge('ilk-adim', 'İlk adım', 'İlk çalışma kaydını gir.', Icons.flag_rounded, 0),
  GameBadge('saat-10', '10 saat', 'Toplam 10 saat çalış.', Icons.schedule_rounded, 0, goal: 10),
  GameBadge('saat-50', '50 saat', 'Toplam 50 saat çalış.', Icons.schedule_rounded, 1, goal: 50),
  GameBadge('saat-100', '100 saat', 'Toplam 100 saat çalış.', Icons.timer_rounded, 1, goal: 100),
  GameBadge('saat-250', '250 saat', 'Toplam 250 saat çalış.', Icons.timer_rounded, 2, goal: 250),
  GameBadge('saat-500', '500 saat', 'Toplam 500 saat çalış.', Icons.hourglass_full_rounded, 2, goal: 500),
  GameBadge('saat-1000', '1000 saat', 'Toplam 1000 saat çalış.', Icons.hourglass_full_rounded, 3, goal: 1000),
  GameBadge('soru-100', '100 soru', 'Toplam 100 soru çöz.', Icons.edit_note_rounded, 0, goal: 100),
  GameBadge('soru-1000', '1000 soru', 'Toplam 1000 soru çöz.', Icons.edit_note_rounded, 1, goal: 1000),
  GameBadge('soru-5000', '5000 soru', 'Toplam 5000 soru çöz.', Icons.menu_book_rounded, 2, goal: 5000),
  GameBadge('soru-10000', '10.000 soru', 'Toplam 10.000 soru çöz.', Icons.menu_book_rounded, 2, goal: 10000),
  GameBadge('soru-25000', '25.000 soru', 'Toplam 25.000 soru çöz.', Icons.library_books_rounded, 3, goal: 25000),
  GameBadge('seri-3', '3 gün seri', 'Arka arkaya 3 gün çalış (günde en az 30 dk ya da 20 soru).', Icons.local_fire_department_rounded, 0, goal: 3),
  GameBadge('seri-7', 'Bir hafta', 'Arka arkaya 7 gün çalış.', Icons.local_fire_department_rounded, 1, goal: 7),
  GameBadge('seri-14', 'İki hafta', 'Arka arkaya 14 gün çalış.', Icons.local_fire_department_rounded, 1, goal: 14),
  GameBadge('seri-30', 'Bir ay', 'Arka arkaya 30 gün çalış.', Icons.whatshot_rounded, 2, goal: 30),
  GameBadge('seri-60', 'İki ay', 'Arka arkaya 60 gün çalış.', Icons.whatshot_rounded, 2, goal: 60),
  GameBadge('seri-100', '100 gün', 'Arka arkaya 100 gün çalış.', Icons.whatshot_rounded, 3, goal: 100),
  GameBadge('hedef-1', 'Hedef tamam', 'Bir günün saat hedefine ulaş.', Icons.check_circle_rounded, 0),
  GameBadge('hedef-seri-5', 'Hedef serisi', 'Arka arkaya 5 gün hedefine ulaş.', Icons.verified_rounded, 1, goal: 5),
  GameBadge('hedef-30', '30 hedef günü', 'Toplam 30 gün hedefine ulaş.', Icons.workspace_premium_rounded, 2, goal: 30),
  GameBadge('maraton', 'Maraton', 'Bir günde 8 saat çalış.', Icons.directions_run_rounded, 1, goal: 8),
  GameBadge('ultra', 'Ultra maraton', 'Bir günde 10 saat çalış.', Icons.directions_run_rounded, 2, goal: 10),
  GameBadge('soru-gunu', 'Soru fırtınası', 'Bir günde 300 soru çöz.', Icons.thunderstorm_rounded, 2, goal: 300),
  GameBadge('erken-kus', 'Erken kuş', 'Saat 07:00\'den önce çalışmaya başla.', Icons.wb_twilight_rounded, 0),
  GameBadge('keskin', 'Keskin nişancı', 'Tek kayıtta en az 40 soruda %90 ve üzeri doğru yap.', Icons.gps_fixed_rounded, 1),
  GameBadge('cok-yonlu', 'Çok yönlü', 'Bir haftada (7 gün içinde) 6 farklı derse çalış.', Icons.hub_rounded, 1, goal: 6),
  GameBadge('ilk-deneme', 'İlk deneme', 'İlk deneme sonucunu gir.', Icons.assignment_rounded, 0),
  GameBadge('deneme-10', '10 deneme', '10 deneme gir.', Icons.assignment_turned_in_rounded, 1, goal: 10),
  GameBadge('deneme-30', '30 deneme', '30 deneme gir.', Icons.assignment_turned_in_rounded, 2, goal: 30),
  GameBadge('konu-10', '10 konu', '10 konuyu bitir.', Icons.account_tree_rounded, 1, goal: 10),
  GameBadge('konu-50', '50 konu', '50 konuyu bitir.', Icons.account_tree_rounded, 2, goal: 50),
  GameBadge('konu-100', '100 konu', '100 konuyu bitir.', Icons.park_rounded, 3, goal: 100),
  GameBadge('kontrol-1', 'Hatadan ders', 'İlk yanlışını kontrol et.', Icons.fact_check_rounded, 0),
  GameBadge('kontrol-100', '100 yanlış kontrolü', '100 yanlış / boş soruyu kontrol et.', Icons.fact_check_rounded, 1, goal: 100),
  GameBadge('kontrol-500', '500 yanlış kontrolü', '500 yanlış / boş soruyu kontrol et.', Icons.fact_check_rounded, 2, goal: 500),
  GameBadge('seviye-10', 'Seviye 10', '10. seviyeye ulaş.', Icons.military_tech_rounded, 1, goal: 10),
  GameBadge('seviye-25', 'Seviye 25', '25. seviyeye ulaş.', Icons.military_tech_rounded, 2, goal: 25),
  GameBadge('seviye-50', 'Seviye 50', '50. seviyeye ulaş.', Icons.military_tech_rounded, 3, goal: 50),
];

/// Kilometre taşı: uzun vadeli hedef, şu anki tempoyla tahmini varış.
class Milestone {
  Milestone(this.name, this.unit, this.value, this.goal, this.perDay);
  final String name, unit;
  final double value, goal;

  /// Son 28 günün günlük ortalaması (veri yetersizse null).
  final double? perDay;
  double get left => math.max(0, goal - value);
  double get pct => goal <= 0 ? 0 : (value / goal).clamp(0, 1);
  bool get done => value >= goal;

  /// Tahmini tamamlanma günü (yalnız yeterli geçmiş veri varsa).
  DateTime? get eta {
    final d = perDay;
    if (done || d == null || d <= 0) return null;
    final n = (left / d).ceil();
    return n > 3650 ? null : addDays(today(), n);
  }
}

class GameReport {
  GameReport._();

  int xp = 0;
  int level = 1;
  final Map<DateTime, GameDay> days = {};

  /// Kaynağa göre XP (ekranda dağılım).
  final Map<String, int> bySource = {};

  /// Rozet kimliği → kazanma günü.
  final Map<String, DateTime> earned = {};

  /// Rozet kimliği → ilerleme (hedef birimiyle).
  final Map<String, double> progress = {};

  int streak = 0, bestStreak = 0, goalDays = 0;
  int totalMinutes = 0, totalQuestions = 0, topicsDone = 0, reviewed = 0;
  GameDay? bestDay;

  Rank get rank => rankOf(level);
  int get levelStart => xpForLevel(level);
  int get levelEnd => xpForLevel(level + 1);
  int get intoLevel => xp - levelStart;
  int get levelSpan => levelEnd - levelStart;
  double get levelPct => levelSpan == 0 ? 0 : intoLevel / levelSpan;

  int xpOn(DateTime d) => days[dayOf(d)]?.xp ?? 0;
  int get xpToday => xpOn(today());

  /// Son 7 günün XP'si.
  int get xpWeek {
    var n = 0;
    for (var i = 0; i < 7; i++) {
      n += xpOn(addDays(today(), -i));
    }
    return n;
  }

  List<Milestone> milestones = [];
}

void _add(GameReport r, String src, int xp) {
  if (xp == 0) return;
  r.xp += xp;
  r.bySource[src] = (r.bySource[src] ?? 0) + xp;
}

Object? _memoKey;
GameReport? _memo;

/// XP, seviye, rozetler ve kilometre taşları. Kayıtlar değişmedikçe yeniden hesaplanmaz.
GameReport buildGame(AppState s) {
  var sum = 0;
  for (final l in s.logs) {
    sum = sum * 31 + l.minutes * 7 + l.questions * 3 + l.correct + l.date.millisecondsSinceEpoch ~/ 60000;
    sum &= 0x3fffffff;
  }
  var rv = 0;
  for (final e in s.reviews.values) {
    rv += e.done;
  }
  var done = 0;
  for (final p in s.progress.values) {
    if (p.status == TopicStatus.done) done++;
  }
  final key = Object.hash(sum, s.logs.length, s.mockExams.length, rv, s.reviews.length, done, s.settings.dailyMinutes, today(), s.dayTargets.length);
  if (key == _memoKey && _memo != null) return _memo!;
  _memoKey = key;
  return _memo = _compute(s);
}

GameReport _compute(AppState s) {
  final r = GameReport._();
  final t0 = today();

  // --- günler ---
  final byDay = r.days;
  for (final l in s.logs) {
    final start = l.date.subtract(Duration(minutes: l.minutes));
    final d = byDay.putIfAbsent(dayOf(l.date), () => GameDay(dayOf(l.date)));
    final m = math.max(0, l.minutes);
    d.rawMinutes += m;
    d.minutes += math.min(m, 240);
    d.questions += math.max(0, l.questions);
    d.correct += math.max(0, l.correct);
    d.logs++;
    final sub = s.curriculum.topicById[l.topicId]?.subject.id ?? l.subjectId;
    if (sub != null) d.subjects.add(sub);
    if (m >= 20 && start.hour < 7 && start.hour >= 4) d.early = true;
    // oturum bonusu
    final bonus = m >= 90 ? 35 : (m >= 50 ? 20 : (m >= 25 ? 10 : 0));
    d.xp += bonus;
    _add(r, 'Uzun oturum', bonus);
  }
  final sorted = byDay.keys.toList()..sort();
  var run = 0, goalRun = 0, bestGoalRun = 0;
  DateTime? prev;
  var cumMin = 0, cumQ = 0, cumGoal = 0;
  void earn(String id, DateTime d) => r.earned.putIfAbsent(id, () => d);
  for (final k in sorted) {
    final d = byDay[k]!;
    d.minutes = math.min(d.minutes, 900);
    final minXp = d.minutes;
    final int qXp = math.min<int>(d.questions, 400) + math.min<int>(d.correct, 400);
    d.xp += minXp + qXp;
    _add(r, 'Çalışma', minXp);
    _add(r, 'Soru', qXp);
    final target = s.targetFor(k);
    d.goal = target > 0 && d.rawMinutes >= target;
    if (d.goal) {
      d.xp += 60;
      _add(r, 'Günlük hedef', 60);
      cumGoal++;
    }
    final consecutive = prev != null && daysBetween(prev, k) == 1;
    if (d.active) {
      run = consecutive && run > 0 ? run + 1 : 1;
      if (run % 7 == 0) {
        d.xp += 100;
        _add(r, 'Seri', 100);
      }
    } else {
      run = 0;
    }
    goalRun = d.goal ? (consecutive && goalRun > 0 ? goalRun + 1 : 1) : 0;
    bestGoalRun = math.max(bestGoalRun, goalRun);
    r.bestStreak = math.max(r.bestStreak, run);
    prev = k;
    cumMin += d.rawMinutes;
    cumQ += d.questions;
    if (d.logs > 0) earn('ilk-adim', k);
    for (final h in const [10, 50, 100, 250, 500, 1000]) {
      if (cumMin >= h * 60) earn('saat-$h', k);
    }
    for (final q in const [100, 1000, 5000, 10000, 25000]) {
      if (cumQ >= q) earn('soru-$q', k);
    }
    for (final n in const [3, 7, 14, 30, 60, 100]) {
      if (run >= n) earn('seri-$n', k);
    }
    if (cumGoal >= 1) earn('hedef-1', k);
    if (goalRun >= 5) earn('hedef-seri-5', k);
    if (cumGoal >= 30) earn('hedef-30', k);
    if (d.rawMinutes >= 480) earn('maraton', k);
    if (d.rawMinutes >= 600) earn('ultra', k);
    if (d.questions >= 300) earn('soru-gunu', k);
    if (d.early) earn('erken-kus', k);
    // 7 gün içinde 6 farklı ders
    final week = <String>{};
    for (var i = 0; i < 7; i++) {
      week.addAll(byDay[addDays(k, -i)]?.subjects ?? const <String>{});
    }
    r.progress['cok-yonlu'] = math.max(r.progress['cok-yonlu'] ?? 0, week.length.toDouble());
    if (week.length >= 6) earn('cok-yonlu', k);
    if (r.bestDay == null || d.rawMinutes > r.bestDay!.rawMinutes) r.bestDay = d;
  }
  r.goalDays = cumGoal;
  r.totalMinutes = cumMin;
  r.totalQuestions = cumQ;
  // bugünkü seri (dün de sayılır)
  var d = t0;
  if (!(byDay[d]?.active ?? false)) d = addDays(d, -1);
  while (byDay[d]?.active ?? false) {
    r.streak++;
    d = addDays(d, -1);
  }

  // keskin nişancı
  for (final l in s.logs) {
    final q = math.max(l.questions, l.correct + l.wrong);
    if (q >= 40 && l.correct >= q * 0.9) earn('keskin', dayOf(l.date));
  }

  // --- denemeler ---
  final exams = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  for (var i = 0; i < exams.length; i++) {
    final m = exams[i];
    final k = dayOf(m.addedAt ?? m.date);
    byDay.putIfAbsent(k, () => GameDay(k)).xp += 80;
    _add(r, 'Deneme', 80);
    if (i == 0) earn('ilk-deneme', k);
    if (i == 9) earn('deneme-10', k);
    if (i == 29) earn('deneme-30', k);
  }

  // --- yanlış kontrolü ---
  final revs = [for (final e in s.reviews.entries) if (e.value.done > 0) e.value]..sort((a, b) => a.at.compareTo(b.at));
  var cumR = 0;
  for (final v in revs) {
    final n = math.min(v.done, 500);
    cumR += n;
    final k = dayOf(v.at);
    byDay.putIfAbsent(k, () => GameDay(k)).xp += n * 3;
    _add(r, 'Yanlış kontrolü', n * 3);
    earn('kontrol-1', k);
    if (cumR >= 100) earn('kontrol-100', k);
    if (cumR >= 500) earn('kontrol-500', k);
  }
  r.reviewed = cumR;

  // --- konular ---
  final doneAts = <DateTime>[
    for (final p in s.progress.values)
      if (p.status == TopicStatus.done) dayOf(p.doneAt ?? DateTime(2025)),
  ]..sort();
  for (var i = 0; i < doneAts.length; i++) {
    final k = doneAts[i];
    byDay.putIfAbsent(k, () => GameDay(k)).xp += 25;
    _add(r, 'Konu', 25);
    if (i == 9) earn('konu-10', k);
    if (i == 49) earn('konu-50', k);
    if (i == 99) earn('konu-100', k);
  }
  r.topicsDone = doneAts.length;

  // --- seviye ---
  r.level = levelForXp(r.xp);
  if (r.level >= 10 || r.level >= 25 || r.level >= 50) {
    // Seviye rozetlerinin günü: o seviyenin XP'sine ulaşılan gün.
    final keys = byDay.keys.toList()..sort();
    var acc = 0;
    for (final k in keys) {
      acc += byDay[k]!.xp;
      for (final lv in const [10, 25, 50]) {
        if (acc >= xpForLevel(lv)) earn('seviye-$lv', k);
      }
    }
  }

  // --- rozet ilerlemeleri ---
  final h = cumMin / 60;
  for (final x in const [10, 50, 100, 250, 500, 1000]) {
    r.progress['saat-$x'] = h;
  }
  for (final x in const [100, 1000, 5000, 10000, 25000]) {
    r.progress['soru-$x'] = cumQ.toDouble();
  }
  for (final x in const [3, 7, 14, 30, 60, 100]) {
    r.progress['seri-$x'] = math.max(r.streak, r.bestStreak).toDouble();
  }
  r.progress['hedef-seri-5'] = bestGoalRun.toDouble();
  r.progress['hedef-30'] = cumGoal.toDouble();
  r.progress['maraton'] = (r.bestDay?.rawMinutes ?? 0) / 60;
  r.progress['ultra'] = (r.bestDay?.rawMinutes ?? 0) / 60;
  r.progress['soru-gunu'] = byDay.values.fold(0, (a, d) => math.max(a, d.questions)).toDouble();
  r.progress['deneme-10'] = exams.length.toDouble();
  r.progress['deneme-30'] = exams.length.toDouble();
  r.progress['konu-10'] = doneAts.length.toDouble();
  r.progress['konu-50'] = doneAts.length.toDouble();
  r.progress['konu-100'] = doneAts.length.toDouble();
  r.progress['kontrol-100'] = cumR.toDouble();
  r.progress['kontrol-500'] = cumR.toDouble();
  for (final x in const [10, 25, 50]) {
    r.progress['seviye-$x'] = r.level.toDouble();
  }

  // --- kilometre taşları (son 28 günün ortalamasıyla tahmin) ---
  var m28 = 0, q28 = 0, activeDays = 0;
  for (var i = 0; i < 28; i++) {
    final g = byDay[addDays(t0, -i)];
    if (g == null) continue;
    m28 += g.rawMinutes;
    q28 += g.questions;
    if (g.active) activeDays++;
  }
  final enough = activeDays >= 5;
  double? per(double v) => enough ? v / 28 : null;
  final hours = cumMin / 60;
  double nextGoal(double v, List<double> steps) => steps.firstWhere((x) => x > v, orElse: () => steps.last * 2);
  r.milestones = [
    Milestone('Toplam çalışma', 'saat', hours, nextGoal(hours, const [100, 250, 500, 1000, 1500, 2000]), per(m28 / 60)),
    Milestone('Toplam soru', 'soru', cumQ.toDouble(), nextGoal(cumQ.toDouble(), const [1000, 5000, 10000, 20000, 30000, 50000]), per(q28.toDouble())),
    Milestone('Biten konu', 'konu', doneAts.length.toDouble(), nextGoal(doneAts.length.toDouble(), const [10, 25, 50, 100, 150, 200]), null),
    Milestone('En uzun seri', 'gün', r.bestStreak.toDouble(), nextGoal(r.bestStreak.toDouble(), const [7, 14, 30, 60, 100, 200]), null),
    Milestone('Seviye', 'XP', r.xp.toDouble(), xpForLevel(nextRank(r.level)?.from ?? r.level + 10).toDouble(), () {
      var x = 0;
      for (var i = 0; i < 28; i++) {
        x += byDay[addDays(t0, -i)]?.xp ?? 0;
      }
      return enough ? x / 28 : null;
    }()),
  ];
  return r;
}

/// "Bir sonraki rozet": kilitli rozetlerden en çok ilerlenen.
GameBadge? nextBadge(GameReport r) {
  GameBadge? best;
  var bestPct = -1.0;
  for (final b in gameBadges) {
    if (r.earned.containsKey(b.id) || b.goal <= 1) continue;
    final pct = (r.progress[b.id] ?? 0) / b.goal;
    if (pct > bestPct && pct < 1) {
      bestPct = pct;
      best = b;
    }
  }
  return best;
}
