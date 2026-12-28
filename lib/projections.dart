import 'dart:math' as math;

import 'exam_analysis.dart' show hoursToClose;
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
TopicAccuracy recentAccuracy(AppState s, String topicId, int n) => recentAccuracyOf(s, {topicId}, n);

/// Birden çok konu (ders, tema) için son N soru.
TopicAccuracy recentAccuracyOf(AppState s, Set<String> ids, int n) {
  final logs = [
    for (final l in s.logs)
      if (ids.contains(l.topicId) && l.correct + l.wrong > 0) l,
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

TopicOutlook topicOutlook(AppState s, Topic t, {double targetAcc = .85}) => groupOutlook(s, [t], targetAcc: targetAcc);

/// Bir ya da birden çok konu (tema, ders) bitince: her konunun YKS sıklığı ve şu anki doğru oranınla.
TopicOutlook groupOutlook(AppState s, List<Topic> topics, {double targetAcc = .85}) {
  var perExam = 0.0, netNow = 0.0, netTarget = 0.0, ownW = 0.0;
  var compiled = false;
  final delta = <String, double>{};
  String label = '';
  for (final t in topics) {
    final f = topicFreq(s, t);
    final own = recentAccuracy(s, t.id, 50);
    final fromOwn = own.questions >= 10;
    final acc = fromOwn ? own.acc! : (1 - topicGain(s, t).p).clamp(0.0, 1.0);
    perExam += f.perExam;
    if (fromOwn) ownW += f.perExam;
    compiled = compiled || f.compiled;
    label = f.label;
    final a = f.perExam * netPerQuestion(acc), b = f.perExam * netPerQuestion(targetAcc);
    netNow += a;
    netTarget += b;
    final key = sectionKeyOfSubject(t.unit.subject.id);
    delta[key] = (delta[key] ?? 0) + b - a;
  }
  final nowAcc = perExam <= 0 ? 0.0 : ((netNow / perExam) + .25) / 1.25;
  final nowFromOwn = perExam > 0 && ownW / perExam >= .5;
  int? r0, r1;
  final tm = modelOf(s);
  if (tm != null && s.mockExams.isNotEmpty) {
    final prof = netProfile(s);
    if (prof.nets.isNotEmpty) {
      final after = Map<String, double>.of(prof.nets);
      for (final e in delta.entries) {
        final cur = after[e.key] ?? 0;
        final room = (sectionMax[e.key] ?? 0) - cur;
        after[e.key] = cur + e.value.clamp(-cur, math.max(0.0, room));
      }
      final obp = obpOrBand(s, tm, prof.nets);
      r0 = quickRank(tm, prof.nets, obp, broken: s.settings.obpBroken).rank;
      r1 = quickRank(tm, after, obp, broken: s.settings.obpBroken).rank;
    }
  }
  return TopicOutlook(
    perExam: perExam,
    freqLabel: label,
    compiled: compiled,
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


// ---------------------------------------------------------------------------
// Ayrıntılı saat tahmini
// ---------------------------------------------------------------------------
//
// Kaynaklar: son TYT/AYT denemenin bölüm netleri (tam sınava oranlanmış), her konunun YKS'de çıkma sıklığı
// (çıkmış soru derlemesi), konudaki kendi hata oranın + denemelerde kaçırdıkların (topicGain), konuyu bitirmek
// için kalan süren (hoursToClose; hiç başlamadığın konuda ×2,5, çalıştığında ×1,5), sınava kalan gün, OBP'n ve
// YÖK Atlas 2024–2025 puan→sıra eğrileri. Müfredatta henüz olmayan 12. sınıf AYT konuları, dersin kalan sorusu kadar
// sanal konu olarak eklenir. Her konu turlarla çalışılır: 1. tur kaçırdığın soruların yaklaşık yarısını kazandırır,
// sonraki turlar (tekrar + soru, 1. turun %40'ı süre) kalanın yarısını. Saat başına en çok net getiren önce yapılır.
// Sürenin hepsi konuya gitmez: son 70 güne kadar %60, son 70 günde %25 (kalanı deneme, analiz, paragraf rutini).
// Belirsizlik: kişisel deneme dalgalanman, öğrenme hızı (%30–%70) ve model hatası birlikte çekilir (Monte Carlo).

class _Cand {
  _Cand(this.key, this.base, this.cost, this.real);
  final String key;

  /// Konunun tamamı kapanırsa kazanılacak net (sınav başına).
  final double base;

  /// 1. tur süresi (saat).
  final double cost;
  final bool real;
}

class _Item {
  _Item(this.c, this.pass);
  final _Cand c;
  final int pass;
  double get cost => pass == 0 ? c.cost : c.cost * .4;
  double gain(double k) => c.base * k * math.pow(1 - k, pass);
  double get rate => gain(learnK) / cost;
}

class DetailedPoint {
  DetailedPoint(this.h, this.range, this.closed, this.tyt, this.ayt, this.topicHours);
  final double h;
  final RankRange range;
  final int closed;
  final double tyt, ayt, topicHours;
}

class DetailedHours {
  DetailedHours(this._s, this._items, this.topicsOpen, this.nets, this.obp, this.sigmaTyt, this.sigmaAyt, this.daysLeft, this.firstPass);
  final AppState _s;
  final List<_Item> _items;
  final int topicsOpen;
  final Map<String, double> nets;
  final double obp, sigmaTyt, sigmaAyt;
  final int daysLeft;

  /// Açık konuların hepsinin 1. turu için gereken saat (12. sınıf dahil).
  final double firstPass;
  double get needAll => firstPass;
  final _memo = <int, DetailedPoint>{};

  double topicHours(double h) {
    final late = math.min(daysLeft, 70), early = math.max(0, daysLeft - 70);
    return h * (early * .6 + late * .25);
  }

  /// Bütün açık konuların 1. turuna yetecek günlük saat.
  double get hoursForAll {
    final per = topicHours(1);
    return per <= 0 ? 0 : firstPass / per;
  }

  DetailedPoint at(double h, {int draws = 400}) => _memo[(h * 4).round()] ??= _compute(h, draws);

  DetailedPoint _compute(double h, int draws) {
    var budget = topicHours(h);
    final total = budget;
    final gains = <GainItem>[];
    var closed = 0;
    for (final it in _items) {
      if (budget <= 0) break;
      final f = math.min(1.0, budget / it.cost);
      budget -= it.cost * f;
      if (it.pass == 0 && f >= .999 && it.c.real) closed++;
      gains.add(GainItem(it.c.key, it.gain(learnK) * f, it.gain(learnLo) * f, it.gain(learnHi) * f));
    }
    final tm = modelOf(_s)!;
    final r = simulateRank(tm, nets,
        obp: obp, broken: _s.settings.obpBroken, sigmaTyt: sigmaTyt, sigmaAyt: sigmaAyt, gains: capGains(nets, gains), draws: draws);
    final after = addGains(nets, gains);
    double sum(bool tyt) => after.entries.where((e) => e.key.startsWith('tyt') == tyt).fold(0.0, (a, e) => a + e.value);
    return DetailedPoint(h, r, closed, sum(true), sum(false), total);
  }
}

String? _dKey;
DetailedHours? _dCache;

DetailedHours? detailedHours(AppState s) {
  final tm = modelOf(s);
  if (tm == null || s.mockExams.isEmpty) return null;
  final done = s.progress.values.where((p) => p.status == TopicStatus.done).length;
  final key = '${s.logs.length}|${s.mockExams.length}|$done|${s.settings.field}|${s.settings.obpBroken}|'
      '${s.settings.diplomaEstimate?.$1}|${dayOf(DateTime.now())}|${identityHashCode(s)}';
  if (key == _dKey && _dCache != null) return _dCache;
  final prof = netProfile(s);
  if (prof.nets.isEmpty) return null;
  final keys = tm.keys.toSet();
  final cands = <_Cand>[];
  var open = 0;
  for (final ex in s.curriculum.exams) {
    for (final sb in ex.subjects) {
      final k = sectionKeyOfSubject(sb.id);
      if (!keys.contains(k)) continue;
      var freqUsed = 0.0, pSum = 0.0, costSum = 0.0;
      var n = 0;
      for (final t in sb.topics) {
        final g = topicGain(s, t);
        freqUsed += g.freq.perExam;
        pSum += g.p;
        n++;
        final st = s.statusOf(t.id);
        final mult = st == TopicStatus.done ? 1.0 : (st == TopicStatus.studying ? 1.5 : 2.5);
        final cost = hoursToClose(s, t) * mult;
        costSum += cost;
        if (st == TopicStatus.done && g.mean <= 0) continue;
        final base = g.mean / learnK;
        if (base <= 0) continue;
        if (st != TopicStatus.done) open++;
        cands.add(_Cand(k, base, cost, true));
      }
      // 12. sınıf (müfredatta yok): dersin kalan sorusu, aynı büyüklükte sanal konular.
      if (sb.id.startsWith('ayt') && n > 0 && !sb.units.any((u) => u.grade == 12)) {
        final left = math.max(0.0, (yksQuestions[sb.id] ?? 0) - freqUsed);
        if (left > .2) {
          final p = pSum / n;
          final per = left / n;
          for (var i = 0; i < n; i++) {
            cands.add(_Cand(k, per * p * 1.1, costSum / n * 1.2, false));
          }
        }
      }
    }
  }
  final items = [
    for (final c in cands)
      for (var pass = 0; pass < 5; pass++) _Item(c, pass),
  ]..sort((a, b) => b.rate.compareTo(a.rate));
  _dKey = key;
  return _dCache = DetailedHours(
    s,
    items,
    open,
    prof.nets,
    obpOrBand(s, tm, prof.nets),
    prof.sigmaTyt,
    prof.sigmaAyt,
    math.max(1, daysBetween(today(), s.settings.examDate)),
    cands.fold(0.0, (a, c) => a + c.cost),
  );
}

// ---------------------------------------------------------------------------
// Konu–soru dengesi
// ---------------------------------------------------------------------------
//
// Hız: TYT 165 dk'da 120 soru → soru başına ~1,4 dk; çalışırken (çözüm okuma dahil) ~1,5 dk sayılır.
// Konu/soru payı döneme göre: ısınma (11. sınıf) %40 konu, hızlanma %30, son düzlük %15 (koçluk rehberlerinin
// %20 konu–%80 soru, tekrar döneminde %95 soru önerisine yakın). Doğru oranı hedefi: hedef netlerini sınavda
// her soruyu cevaplayarak yapmak için gereken oran + 5 puan pay (çalışırken sınavdan daha iyi olmalı).

class BalanceTarget {
  BalanceTarget(this.phase, this.topicShare, this.accTarget, this.accNote);
  final String phase;
  final double topicShare;
  final double accTarget;
  final String accNote;
  double get questionShare => 1 - topicShare;

  /// Toplam çalışma saatine düşen soru.
  double get qPerHour => questionShare * 60 / 1.5;
  int questionsFor(double hours) => (hours * qPerHour).round();
}

BalanceTarget balanceTarget(AppState s) {
  final days = daysBetween(today(), s.settings.examDate);
  final (phase, share) = days > 400 ? ('Isınma (11. sınıf)', .40) : (days > 250 ? ('Hızlanma', .30) : ('Son düzlük', .15));
  var acc = .75;
  var note = 'Hedef koymadın: genel eşik %75.';
  final g = s.settings.goal;
  if (g != null) {
    final n = netsForRank(g.type, g.rank);
    final q = 120 + 80;
    final net = n.tyt + n.ayt;
    final need = ((net + .25 * q) / (1.25 * q)).clamp(.5, .98);
    acc = (need + .05).clamp(.6, .98);
    note = '${g.program} için sınavda ~%${(need * 100).round()} doğru gerekiyor; çalışırken +5 pay.';
  }
  return BalanceTarget(phase, share, acc, note);
}

// ---------------------------------------------------------------------------
// Saat bütçesi: kalan günde hangi konuya / derse kaç saat (konu + test, en az–en çok)
// ---------------------------------------------------------------------------
//
// Toplam saat = kalan gün × günlük alt/üst sınır (Ayarlar → hedef saatler).
// Pay = konunun YKS ağırlığı × senin ihtiyacın:
//   ağırlık = yılda çıkan soru (2018–2026) + bağlı ünitelerin sorusunun ¼'ü (en çok 3 soru sayılır)
//   ihtiyaç = başlamadın 1 • çalışıyorsun 1,15 − doğru oranı (0,25–0,9; veri yoksa 0,8) • bitti 1 − doğru oranı (0,1–0,5; yoksa 0,3)
// Hiç soru gelmeyen konuya yine de küçük pay kalır (okulda görürsün, sınavda yok).
// Konu/test ayrımı: başlamadıysan %60 konu, çalışıyorsan %30–40, bittiyse %10 (tekrar).
// Test saati → soru: çalışırken soru başına ~1,5 dk (çözüm okuma dahil) → saatte ~40 soru.
// AYT'de müfredatta henüz olmayan 12. sınıf kısmı: dersin kalan sorusu kadar tek kalem.

const testQPerHour = 40.0;

class TopicBudget {
  TopicBudget({
    required this.subjectId,
    required this.name,
    required this.topic,
    required this.q,
    required this.w,
    required this.konuShare,
    required this.spentH,
    required this.acc,
    required this.status,
  });
  final String subjectId;
  final String name;
  final Topic? topic;
  final double q, w, konuShare, spentH;
  final double? acc;
  final TopicStatus status;
  double minH = 0, maxH = 0;
  String note = '';

  double get konuMin => minH * konuShare;
  double get konuMax => maxH * konuShare;
  double get testMin => minH * (1 - konuShare);
  double get testMax => maxH * (1 - konuShare);
  bool get virtual => topic == null;
}

class SubjectBudget {
  SubjectBudget(this.subject, this.items);
  final Subject subject;
  final List<TopicBudget> items;
  double minH = 0, maxH = 0, spentH = 0, recentWeekH = 0;
  String note = '';
  double get konuMin => items.fold(0.0, (a, t) => a + t.konuMin);
  double get konuMax => items.fold(0.0, (a, t) => a + t.konuMax);
  double get testMin => items.fold(0.0, (a, t) => a + t.testMin);
  double get testMax => items.fold(0.0, (a, t) => a + t.testMax);
}

class StudyBudget {
  StudyBudget(this.days, this.minTotal, this.maxTotal, this.subjects, this.phase);
  final int days;
  final double minTotal, maxTotal;
  final List<SubjectBudget> subjects;
  final String phase;
  late final Map<String, TopicBudget> byTopic = {
    for (final sb in subjects)
      for (final t in sb.items)
        if (t.topic != null) t.topic!.id: t,
  };
  double get weeks => math.max(1, days / 7);
}

String _fh(double h) => h >= 10 ? '${h.round()}' : h.toStringAsFixed(1).replaceAll('.', ',');

/// "3–5 sa" biçimi.
String fmtRange(double a, double b, [String unit = 'sa']) {
  final x = _fh(a), y = _fh(b);
  return x == y ? '$x $unit' : '$x–$y $unit';
}

String? _bKey;
StudyBudget? _bCache;

StudyBudget studyBudget(AppState s) {
  final st = s.settings;
  final statusSig = s.progress.values.fold<int>(0, (a, p) => a + p.status.index + 1);
  final key = '${s.logs.length}|$statusSig|${st.minMinutes}|${st.maxMinutes}|${st.field}|${dayOf(DateTime.now())}|'
      '${st.examDate}|${identityHashCode(s)}|${identityHashCode(s.curriculum)}';
  if (key == _bKey && _bCache != null) return _bCache!;
  final days = math.max(1, daysBetween(today(), st.examDate));
  final minTotal = days * st.minMinutes / 60, maxTotal = days * st.maxMinutes / 60;
  final subs = <SubjectBudget>[];
  final now = today();
  for (final ex in s.curriculum.exams) {
    for (final sb in s.visibleSubjects(ex)) {
      final items = <TopicBudget>[];
      var used = 0.0;
      for (final t in sb.topics) {
        final f = topicFreq(s, t);
        used += f.perExam;
        final status = s.statusOf(t.id);
        final a = recentAccuracy(s, t.id, 25);
        final acc = a.questions >= 5 ? a.acc : null;
        final need = switch (status) {
          TopicStatus.none => 1.0,
          TopicStatus.studying => acc == null ? .8 : (1.15 - acc).clamp(.25, .9).toDouble(),
          TopicStatus.done => acc == null ? .3 : (1.0 - acc).clamp(.1, .5).toDouble(),
        };
        final weight = f.perExam + math.min(3.0, f.dep) * .25;
        final w = math.max(.05, weight) * need;
        final konu = switch (status) {
          TopicStatus.none => .6,
          TopicStatus.studying => (acc ?? 0) >= .7 ? .3 : .4,
          TopicStatus.done => .1,
        };
        items.add(TopicBudget(
          subjectId: sb.id,
          name: t.name,
          topic: t,
          q: f.perExam,
          w: w,
          konuShare: konu,
          spentH: s.statsOf(t.id).minutes / 60,
          acc: acc,
          status: status,
        ));
      }
      if (sb.id.startsWith('ayt') && items.isNotEmpty && !sb.units.any((u) => u.grade == 12)) {
        final left = math.max(0.0, (yksQuestions[sb.id] ?? 0) - used);
        if (left > .2) {
          items.add(TopicBudget(
            subjectId: sb.id,
            name: '12. sınıf konuları (müfredata henüz eklenmedi)',
            topic: null,
            q: left,
            w: left,
            konuShare: .6,
            spentH: 0,
            acc: null,
            status: TopicStatus.none,
          ));
        }
      }
      if (items.isEmpty) continue;
      final b = SubjectBudget(sb, items);
      final ids = {for (final t in sb.topics) t.id};
      final from = addDays(now, -28);
      for (final l in s.logs) {
        if (!ids.contains(l.topicId) && l.subjectId != sb.id) continue;
        b.spentH += l.minutes / 60;
        if (!dayOf(l.date).isBefore(from)) b.recentWeekH += l.minutes / 60 / 4;
      }
      subs.add(b);
    }
  }
  final total = subs.fold(0.0, (a, b) => a + b.items.fold(0.0, (x, t) => x + t.w));
  for (final b in subs) {
    for (final t in b.items) {
      final f = total <= 0 ? 0.0 : t.w / total;
      t.minH = minTotal * f;
      t.maxH = maxTotal * f;
      t.note = _topicNote(t);
      b.minH += t.minH;
      b.maxH += t.maxH;
    }
    b.note = _subjectNote(b, days);
  }
  final days2 = daysBetween(now, st.examDate);
  final phase = days2 > 400 ? 'Isınma (11. sınıf): konu ağırlıklı' : (days2 > 250 ? 'Hızlanma: test ağırlığı artıyor' : 'Son düzlük: deneme ve tekrar');
  _bKey = key;
  return _bCache = StudyBudget(days, minTotal, maxTotal, subs, phase);
}

String _pc(double a) => '%${(a * 100).round()}';

String _topicNote(TopicBudget t) {
  final yq = t.q >= .05 ? 'yılda ~${t.q.toStringAsFixed(t.q < 1 ? 2 : 1).replaceAll('.', ',')} soru' : 'ayrı soru çıkmıyor';
  if (t.virtual) return 'Bu derste müfredata henüz girmeyen kısımdan $yq geliyor; 12. sınıfta konuları açılınca dağılır.';
  final over = t.spentH > t.maxH && t.maxH > 0;
  final tail = over ? ' Bu konuya şimdiye kadar payından fazla (${_fh(t.spentH)} sa) verdin; artık diğerlerine kaydır.' : '';
  switch (t.status) {
    case TopicStatus.none:
      if (t.q < .3) return 'YKS\'de $yq: okulda gördüğün kadar yeter, fazla saat gömme.$tail';
      return 'YKS\'de $yq, henüz başlamadın: önce konu anlatımı (${fmtRange(t.konuMin, t.konuMax)}), sonra test (${fmtRange(t.testMin, t.testMax)}).$tail';
    case TopicStatus.studying:
      final a = t.acc;
      if (a == null) return 'Çalışıyorsun ama doğru/yanlış girmedin: test çöz, seviyeni görelim. YKS\'de $yq.$tail';
      if (a < .5) return 'Doğru oranın ${_pc(a)} (Kötü): konu anlatımına geri dön, sonra kolay testlerle başla.$tail';
      if (a < .7) return 'Doğru oranın ${_pc(a)} (Orta): test ağırlıklı devam et, yanlışlarını not edip tekrar et.$tail';
      return 'Doğru oranın ${_pc(a)} (İyi): bitti işaretleyebilirsin; zor ve karma sorulara geç.$tail';
    case TopicStatus.done:
      final a = t.acc;
      if (a == null) return 'Bitti: arada tekrar testi çöz, doğru oranını gör.$tail';
      if (a < .7) return 'Bitti işaretli ama doğru oranın ${_pc(a)}: tekrar gerekiyor, testlere dön.$tail';
      return 'Bitti, doğru oranın ${_pc(a)}: sadece aralıklı tekrar (ayda bir kısa test).$tail';
  }
}

String _subjectNote(SubjectBudget b, int days) {
  final weeks = math.max(1.0, days / 7);
  final wMin = b.minH / weeks, wMax = b.maxH / weeks;
  final topics = b.items.where((t) => !t.virtual).toList();
  final done = topics.where((t) => t.status == TopicStatus.done).length;
  final none = topics.where((t) => t.status == TopicStatus.none).length;
  final pace = b.recentWeekH;
  final verdict = pace <= 0
      ? 'Son 4 haftada bu derse kayıt yok.'
      : (pace < wMin
          ? 'Son 4 haftada haftada ~${_fh(pace)} sa çalıştın: gerekenin altında, artırmalısın.'
          : (pace > wMax * 1.3
              ? 'Son 4 haftada haftada ~${_fh(pace)} sa çalıştın: gerekenden fazla, diğer derslere kaydırabilirsin.'
              : 'Son 4 haftada haftada ~${_fh(pace)} sa çalıştın: yetişiyorsun.'));
  return 'Haftada ${fmtRange(wMin, wMax)} gerekiyor. $done/${topics.length} konu bitti, $none konuya başlamadın. $verdict';
}
