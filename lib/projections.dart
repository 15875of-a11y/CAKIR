import 'dart:math' as math;

import 'goal.dart';
import 'models.dart';
import 'rank_model.dart';
import 'rank_sim.dart';
import 'state.dart';
import 'util.dart';

// ---------------------------------------------------------------------------
// Konu: son N sorudaki doğru oranın
// ---------------------------------------------------------------------------

class TopicAccuracy {
  TopicAccuracy(this.questions, this.correct, this.wrong, this.sessions);
  final double questions, correct, wrong;

  /// Eskiden yeniye, oturum oturum doğru oranı (en çok 12).
  final List<double> sessions;

  double? get acc => questions <= 0 ? null : correct / questions;
}

/// Yalnızca doğru/yanlış girilmiş kayıtlar sayılır. En yeniden geriye N soru toplanır.
TopicAccuracy recentAccuracy(AppState s, String topicId, int n) {
  final logs = [
    for (final l in s.logs)
      if (l.topicId == topicId && l.correct + l.wrong > 0) l,
  ]..sort((a, b) => b.date.compareTo(a.date));
  var q = 0.0, c = 0.0, w = 0.0;
  for (final l in logs) {
    if (q >= n) break;
    final lq = math.max(l.questions, l.correct + l.wrong).toDouble();
    final take = math.min(1.0, (n - q) / lq);
    q += lq * take;
    c += l.correct * take;
    w += l.wrong * take;
  }
  final sessions = [
    for (final l in logs.take(12).toList().reversed) l.correct / math.max(l.questions, l.correct + l.wrong),
  ];
  return TopicAccuracy(q, c, w, sessions);
}

/// Doğru oranının yorumu: (etiket, seviye 0-3). 0 kötü, 1 orta, 2 iyi, 3 çok iyi.
(String, int) accVerdict(double acc) {
  if (acc >= .85) return ('Çok iyi', 3);
  if (acc >= .70) return ('İyi', 2);
  if (acc >= .50) return ('Orta', 1);
  return ('Kötü', 0);
}

// ---------------------------------------------------------------------------
// Konu: bitirirsen ne olur
// ---------------------------------------------------------------------------

class TopicOutlook {
  TopicOutlook({
    required this.perExam,
    required this.freqLabel,
    required this.compiled,
    required this.nowAcc,
    required this.nowFromOwn,
    required this.targetAcc,
    required this.netNow,
    required this.netTarget,
    this.rankNow,
    this.rankTarget,
  });

  /// Sınav başına beklenen soru.
  final double perExam;
  final String freqLabel;
  final bool compiled;
  final double nowAcc, targetAcc;

  /// true: oran kendi sorularından. false: deneme/ders ortalamasından tahmin.
  final bool nowFromOwn;
  final double netNow, netTarget;
  final int? rankNow, rankTarget;

  double get gain => netTarget - netNow;
  int get people => rankNow == null || rankTarget == null ? 0 : math.max(0, rankNow! - rankTarget!);
  double get correctNow => perExam * nowAcc;
  double get correctTarget => perExam * targetAcc;
}

/// Her soruyu cevapladığını varsayar: 4 yanlış 1 doğruyu götürür.
double netPerQuestion(double acc) => acc - (1 - acc) / 4;

TopicOutlook topicOutlook(AppState s, Topic t, {double targetAcc = .85}) {
  final f = topicFreq(s, t);
  final own = recentAccuracy(s, t.id, 50);
  final nowFromOwn = own.questions >= 10;
  final nowAcc = nowFromOwn ? own.acc! : (1 - topicGain(s, t).p).clamp(0.0, 1.0);
  final netNow = f.perExam * netPerQuestion(nowAcc);
  final netTarget = f.perExam * netPerQuestion(targetAcc);
  int? r0, r1;
  final tm = modelOf(s);
  if (tm != null && s.mockExams.isNotEmpty) {
    final prof = netProfile(s);
    if (prof.nets.isNotEmpty) {
      final key = sectionKeyOfSubject(t.unit.subject.id);
      final after = Map<String, double>.of(prof.nets);
      final room = (sectionMax[key] ?? 0) - (after[key] ?? 0);
      after[key] = (after[key] ?? 0) + (netTarget - netNow).clamp(-(after[key] ?? 0), math.max(0.0, room));
      final obp = obpOrBand(s, tm, prof.nets);
      r0 = quickRank(tm, prof.nets, obp, broken: s.settings.obpBroken).rank;
      r1 = quickRank(tm, after, obp, broken: s.settings.obpBroken).rank;
    }
  }
  return TopicOutlook(
    perExam: f.perExam,
    freqLabel: f.label,
    compiled: f.compiled,
    nowAcc: nowAcc,
    nowFromOwn: nowFromOwn,
    targetAcc: targetAcc,
    netNow: netNow,
    netTarget: netTarget,
    rankNow: r0,
    rankTarget: r1,
  );
}

// ---------------------------------------------------------------------------
// Günlük saat → hedef
// ---------------------------------------------------------------------------

class HoursOutlook {
  HoursOutlook({
    required this.needH,
    required this.fullNeedH,
    required this.goalRank,
    required this.curve,
    required this.nowTyt,
    required this.nowAyt,
    required this.targetTyt,
    required this.targetAyt,
  });

  /// Hedefin için şu dönemde gereken günlük ortalama saat.
  final double needH;

  /// Son düzlükte (sınava 250 günden az kala) gereken.
  final double fullNeedH;
  final int goalRank;

  /// (günlük saat, tahmini sıra, TYT, AYT). Deneme yoksa boş.
  final List<(double, int, double, double)> curve;
  final double? nowTyt, nowAyt;
  final double targetTyt, targetAyt;

  bool get hasRank => curve.isNotEmpty;

  /// Eğriden doğrusal ara değer.
  (int, double, double)? at(double h) {
    if (curve.isEmpty) return null;
    if (h <= curve.first.$1) return (curve.first.$2, curve.first.$3, curve.first.$4);
    for (var i = 1; i < curve.length; i++) {
      final a = curve[i - 1], b = curve[i];
      if (h <= b.$1) {
        final k = (h - a.$1) / (b.$1 - a.$1);
        return (
          math.exp(math.log(a.$2) + (math.log(b.$2) - math.log(a.$2)) * k).round(),
          a.$3 + (b.$3 - a.$3) * k,
          a.$4 + (b.$4 - a.$4) * k,
        );
      }
    }
    return (curve.last.$2, curve.last.$3, curve.last.$4);
  }
}

/// Kaba tahmin: hedefin istediği saati çalışırsan son denemendeki netlerden hedef netlere ulaşırsın;
/// daha az çalışırsan aradaki farkın o oranı kadarını kapatırsın, fazlası azalan getiriyle eklenir.
HoursOutlook? hoursOutlook(AppState s, {NetTarget? atlasNets}) {
  final g = s.settings.goal;
  if (g == null) return null;
  final plan = buildGoalPlan(s, g, atlasNets: atlasNets);
  final need = plan.tier.avgDailyH;
  final tTyt = plan.nets.tyt, tAyt = plan.nets.ayt;
  if (YksData.instance == null || s.mockExams.isEmpty) {
    return HoursOutlook(needH: need, fullNeedH: plan.fullTier.avgDailyH, goalRank: g.rank, curve: const [], nowTyt: null, nowAyt: null, targetTyt: tTyt, targetAyt: tAyt);
  }
  final prof = netProfile(s);
  final cT = prof.tyt, cA = prof.ayt;
  final months = math.max(1.0, daysBetween(today(), s.settings.examDate) / 30.4);
  // Hedefin zaten üstündeysen bile çalıştıkça biraz daha artar.
  final gT = math.max(tTyt - cT, months * tytGainPerMonth * .3);
  final gA = math.max(tAyt - cA, months * aytGainPerMonth * .3);
  final (obp, _) = obpOf(s);
  final curve = <(double, int, double, double)>[];
  for (var h = 0.5; h <= 9.01; h += 0.5) {
    final r = h / need;
    final f = r <= 1 ? r : 1 + .5 * (1 - math.exp(-(r - 1) * 1.5));
    final tyt = (cT + gT * f).clamp(0.0, 120.0);
    final ayt = (cA + gA * f).clamp(0.0, 80.0);
    final rk = rankForNets(g.type, tyt, ayt, obp: obp, broken: s.settings.obpBroken).rank;
    curve.add((h, math.max(1, rk), tyt, ayt));
  }
  return HoursOutlook(needH: need, fullNeedH: plan.fullTier.avgDailyH, goalRank: g.rank, curve: curve, nowTyt: cT, nowAyt: cA, targetTyt: tTyt, targetAyt: tAyt);
}

// ---------------------------------------------------------------------------
// Haftalık yıldızlar (son 7 gün)
// ---------------------------------------------------------------------------

class StarCheck {
  StarCheck(this.label, this.value, this.target, {this.pct = false});
  final String label;
  final double value, target;
  final bool pct;
  bool get ok => value >= target;
  double get ratio => target <= 0 ? 1 : (value / target).clamp(0.0, 1.0);
  String get valueText => pct ? '%${(value * 100).round()}' : value.round().toString();
  String get targetText => pct ? '%${(target * 100).round()}' : target.round().toString();
}

class StarLevel {
  StarLevel(this.star, this.name, this.checks);
  final int star;
  final String name;
  final List<StarCheck> checks;
  bool get ok => checks.every((c) => c.ok);
}

class StarReport {
  StarReport(this.levels, this.from, this.to);
  final List<StarLevel> levels;
  final DateTime from, to;

  int get stars {
    var n = 0;
    for (final l in levels) {
      if (!l.ok) break;
      n++;
    }
    return n;
  }

  StarLevel? get next => stars >= levels.length ? null : levels[stars];
}

/// Bir günün farklı dersleri (konu ya da ders seçili kayıtlardan).
Set<String> subjectsOn(AppState s, DateTime day) => {
      for (final l in s.logsOn(day))
        if ((l.topicId == null ? null : s.curriculum.topicById[l.topicId]?.unit.subject.id) ?? l.subjectId case final id?)
          _base(id),
    };

/// TYT ve AYT aynı ders sayılır (TYT Matematik + AYT Matematik = 1 ders).
String _base(String id) => id.contains('-') ? id.substring(id.indexOf('-') + 1) : id;

StarReport weekStars(AppState s, {DateTime? now}) {
  final t0 = dayOf(now ?? DateTime.now());
  final from = addDays(t0, -6);
  var active = 0, minDays = 0, targetDays = 0, ruleDays = 0;
  var q = 0, c = 0, w = 0, total = 0;
  for (var i = 0; i < 7; i++) {
    final d = addDays(from, i);
    var m = 0;
    for (final l in s.logsOn(d)) {
      m += l.minutes;
      q += l.questions;
      c += l.correct;
      w += l.wrong;
    }
    total += m;
    if (m >= 30) active++;
    if (m >= s.settings.minMinutes && m > 0) minDays++;
    if (m >= s.targetFor(d) && m > 0) targetDays++;
    if (m > 0 && subjectsOn(s, d).length <= s.settings.maxSubjects) ruleDays++;
  }
  final acc = c + w == 0 ? 0.0 : c / (c + w);
  final exams = s.mockExams.where((e) => !dayOf(e.date).isBefore(from) && !dayOf(e.date).isAfter(t0)).length;
  final tgt = s.settings.dailyMinutes <= 0 ? 240 : s.settings.dailyMinutes;
  final ms = s.settings.maxSubjects;
  StarCheck days(String l, int v, int n) => StarCheck(l, v.toDouble(), n.toDouble());
  return StarReport([
    StarLevel(1, 'Isındın', [days('gün ≥30 dk çalıştın', active, 4)]),
    StarLevel(2, 'Aranıyorsun', [
      days('gün minimum saatini doldurdun', minDays, 4),
      StarCheck('soru çözdün', q.toDouble(), 150),
    ]),
    StarLevel(3, 'Polis peşinde', [
      days('gün minimum saatini doldurdun', minDays, 5),
      StarCheck('dk toplam çalıştın', total.toDouble(), tgt * 4.0),
      StarCheck('soru çözdün', q.toDouble(), 300),
    ]),
    StarLevel(4, 'Helikopter', [
      days('gün hedef saatini tutturdun', targetDays, 4),
      StarCheck('soru çözdün', q.toDouble(), 450),
      StarCheck('doğru oranı', acc, .70, pct: true),
    ]),
    StarLevel(5, 'Ordu geldi', [
      days('gün hedef saatini tutturdun', targetDays, 6),
      StarCheck('soru çözdün', q.toDouble(), 650),
      StarCheck('doğru oranı', acc, .75, pct: true),
      days('gün en fazla $ms derse odaklandın', ruleDays, 6),
    ]),
    StarLevel(6, 'ÖLÜM', [
      days('gün hedef saatini tutturdun', targetDays, 7),
      StarCheck('soru çözdün', q.toDouble(), 850),
      StarCheck('doğru oranı', acc, .80, pct: true),
      days('gün en fazla $ms derse odaklandın', ruleDays, 7),
      days('deneme çözdün', exams, 1),
    ]),
  ], from, t0);
}
