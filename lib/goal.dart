import 'dart:math' as math;

import 'models.dart';
import 'rank_model.dart';
import 'state.dart';
import 'util.dart';

/// Hedef motoru: hedef sıralamadan netlere, konulara, günlük tempoya ve yaşam
/// dengesine giden yol. Sıra → net: YÖK Atlas'ta o sıraya yerleşen son adayların GERÇEK medyan
/// netleri (2024 ve 2025, assets/yks_data.json). Elle girilmiş eğri yoktur.

/// Bir alt test: TYT/AYT bölümü, soru sayısı ve bağlı dersler.
class SectionNeed {
  SectionNeed(this.exam, this.key, this.name, this.count, this.net, this.subjects);
  final String exam; // TYT | AYT | YDT
  final String key;
  final String name;
  final int count;
  final double net;
  final List<String> subjects;

  /// Bu neti yapmak için bu bölümün konularının kaçta kaçını bilmelisin.
  double get topicShare => (net / count * 1.05 + 0.05).clamp(0.15, 1.0).toDouble();
}

class NetTarget {
  NetTarget(this.tyt, this.ayt, this.score, this.sections, {this.fromAtlas = false});
  final double tyt, ayt, score;
  final List<SectionNeed> sections;
  final bool fromAtlas;
}

/// Sıralamaya yerleşen son adayların gerçek medyan netleri (YÖK Atlas 2024–2025 ortalaması).
NetTarget netsForRank(String type, int rank) {
  final tm = YksData.instance!.model(type);
  final (nets, _, score) = netsAtRank(tm, rank);
  // Gerçek medyan net eksi olabilir (çok yanlış); hedef olarak 0'ın altı gösterilmez.
  return netsFromAtlas(type, {for (final e in nets.entries) e.key.replaceFirst('ydt-ydt', 'ayt-ydt'): math.max(0.0, e.value)}, score);
}

/// Gerçek net ortalamaları (YÖK Atlas) ile hedef.
NetTarget netsFromAtlas(String type, Map<String, double> nets, double score) {
  double g(String k) => nets[k] ?? 0;
  final sec = <SectionNeed>[
    for (final s in _tytLayout) SectionNeed('TYT', s.$1, s.$2, s.$3, g('tyt-${s.$1}'), s.$4),
    for (final s in _aytLayout[type] ?? const <(String, String, int, List<String>)>[])
      SectionNeed(type == 'DİL' ? 'YDT' : 'AYT', s.$1, s.$2, s.$3, g('ayt-${s.$1}'), s.$4),
  ];
  final tyt = sec.where((s) => s.exam == 'TYT').fold(0.0, (a, s) => a + s.net);
  final ayt = sec.where((s) => s.exam != 'TYT').fold(0.0, (a, s) => a + s.net);
  return NetTarget(tyt, ayt, score, sec, fromAtlas: true);
}

const _tytLayout = <(String, String, int, List<String>)>[
  ('tur', 'Türkçe', 40, ['tyt-tur']),
  ('sos', 'Sosyal Bilimler', 20, ['tyt-tar', 'tyt-cog', 'tyt-fel', 'tyt-din']),
  ('mat', 'Temel Matematik', 40, ['tyt-mat']),
  ('fen', 'Fen Bilimleri', 20, ['tyt-fiz', 'tyt-kim', 'tyt-biy']),
];

const _aytLayout = <String, List<(String, String, int, List<String>)>>{
  'SAY': [
    ('mat', 'Matematik', 40, ['ayt-mat']),
    ('fiz', 'Fizik', 14, ['ayt-fiz']),
    ('kim', 'Kimya', 13, ['ayt-kim']),
    ('biy', 'Biyoloji', 13, ['ayt-biy']),
  ],
  'EA': [
    ('mat', 'Matematik', 40, ['ayt-mat']),
    ('edb', 'Edebiyat', 24, ['ayt-edb']),
    ('tar1', 'Tarih-1', 10, ['ayt-tar']),
    ('cog1', 'Coğrafya-1', 6, ['ayt-cog']),
  ],
  'SÖZ': [
    ('edb', 'Edebiyat', 24, ['ayt-edb']),
    ('tar1', 'Tarih-1', 10, ['ayt-tar']),
    ('cog1', 'Coğrafya-1', 6, ['ayt-cog']),
    ('tar2', 'Tarih-2', 11, ['ayt-tar']),
    ('cog2', 'Coğrafya-2', 11, ['ayt-cog']),
    ('fel', 'Felsefe Grubu', 12, ['ayt-fel']),
    ('din', 'Din Kültürü', 6, ['ayt-din']),
  ],
  'DİL': [('ydt', 'Yabancı Dil (YDT)', 80, <String>[])],
};

/// Hedefin seviyesi: tempo, çalışma ve yaşam önerileri buradan gelir.
class Tier {
  const Tier(
    this.name,
    this.maxRank,
    this.weekdayH,
    this.weekendH,
    this.qPerDay,
    this.gameH,
    this.phoneH,
    this.friendsWeekH,
    this.mocksPerWeek,
  );
  final String name;
  final int maxRank;
  final double weekdayH, weekendH;
  final int qPerDay;
  final double gameH, phoneH, friendsWeekH;
  final double mocksPerWeek;

  double get avgDailyH => (weekdayH * 5 + weekendH * 2) / 7;

  /// Döneme göre ölçeklenmiş tempo (11. sınıfta tam yük beklenmez).
  Tier scaled(double f) => f >= 1
      ? this
      : Tier(
          name,
          maxRank,
          _q(weekdayH * f),
          _q(weekendH * f),
          (qPerDay * f / 10).round() * 10,
          gameH,
          phoneH,
          friendsWeekH,
          mocksPerWeek * f >= 1 ? (mocksPerWeek * f * 2).round() / 2 : .5,
        );

  static double _q(double h) => (h * 4).round() / 4;
}

/// Sınava kalan güne göre dönem: (ad, tempo katsayısı).
(String, double) phaseFor(int daysLeft) {
  if (daysLeft > 400) return ('Isınma dönemi (11. sınıf)', .7);
  if (daysLeft > 250) return ('Hızlanma dönemi', .85);
  return ('Son düzlük', 1);
}

/// Aylık makul net artışı (TYT, AYT).
const tytGainPerMonth = 2.0, aytGainPerMonth = 2.5;

const tiers = [
  Tier('Derece (ilk 1.000)', 1000, 5.5, 10, 320, .5, .75, 4, 2),
  Tier('Çok iyi (ilk 10.000)', 10000, 4.5, 8.5, 240, .75, 1, 5, 1.5),
  Tier('İyi (ilk 50.000)', 50000, 3.5, 7, 170, 1, 1.25, 6, 1),
  Tier('Orta (ilk 150.000)', 150000, 2.75, 5.5, 120, 1.25, 1.5, 7, 1),
  Tier('Temel', 1 << 30, 2, 4, 80, 1.5, 2, 8, .5),
];

Tier tierFor(int rank) => tiers.firstWhere((t) => rank <= t.maxRank);

/// Bir yaşam alanının hedefi ve şu anki durumu.
class LifeItem {
  LifeItem(this.key, this.label, this.unit, this.target, this.actual, {required this.lowerIsBetter, this.min, this.note = ''});
  final String key, label, unit;
  final double target; // üst sınır (lowerIsBetter) ya da alt sınır
  final double? min; // aralık hedefleri için alt sınır
  final double? actual;
  final bool lowerIsBetter;
  final String note;

  /// 1: iyi, 0: sınırda, -1: kötü, null: veri yok.
  int? get verdict {
    final a = actual;
    if (a == null) return null;
    if (min != null) {
      if (a >= min! && a <= target) return 1;
      if (a >= min! - .5 && a <= target + .5) return 0;
      return -1;
    }
    if (lowerIsBetter) return a <= target ? 1 : (a <= target * 1.3 ? 0 : -1);
    return a >= target ? 1 : (a >= target * .75 ? 0 : -1);
  }
}

/// Konu ihtiyacı (ders bazında).
class SubjectNeed {
  SubjectNeed(this.subject, this.total, this.done, this.needed);
  final Subject subject;
  final int total, done, needed;
  int get left => math.max(0, needed - done);
}

/// Bir ölçünün tempo durumu.
class PaceItem {
  PaceItem(this.label, this.actual, this.target, this.unit, {this.hint = ''});
  final String label, unit, hint;
  final double? actual;
  final double target;
  double? get ratio => actual == null || target <= 0 ? null : actual! / target;

  /// 1 ileride, 0 tempoda, -1 geride, null veri yok.
  int? get verdict {
    final r = ratio;
    if (r == null) return null;
    if (r >= 1.05) return 1;
    if (r >= .85) return 0;
    return -1;
  }
}

class GoalPlan {
  GoalPlan({
    required this.goal,
    required this.tier,
    required this.fullTier,
    required this.phase,
    required this.nets,
    required this.subjects,
    required this.daysLeft,
    required this.weeksLeft,
    required this.studyWeeks,
    required this.pace,
    required this.life,
    required this.lastTyt,
    required this.lastAyt,
    required this.topicsPerWeek,
  });

  final Goal goal;

  /// Şu anki döneme göre ölçeklenmiş tempo.
  final Tier tier;

  /// Hedefin tam (son düzlük) temposu.
  final Tier fullTier;
  final String phase;
  final NetTarget nets;
  final List<SubjectNeed> subjects;
  final int daysLeft;
  final double weeksLeft;

  /// Konu bitirmeye ayrılan haftalar (son 10 hafta tekrar + deneme).
  final double studyWeeks;
  final List<PaceItem> pace;
  final List<LifeItem> life;
  final double? lastTyt, lastAyt;
  final double topicsPerWeek;

  int get topicsNeeded => subjects.fold(0, (a, s) => a + s.needed);
  int get topicsDone => subjects.fold(0, (a, s) => a + math.min(s.done, s.needed));
  int get topicsLeft => subjects.fold(0, (a, s) => a + s.left);

  /// Genel durum: pace kalemlerinin ortalaması.
  int? get overall {
    final v = [
      for (final p in pace)
        if (p.verdict != null) p.verdict!,
    ];
    if (v.isEmpty) return null;
    final m = v.reduce((a, b) => a + b) / v.length;
    return m >= .34 ? 1 : (m > -.34 ? 0 : -1);
  }
}

double? _lastNet(AppState s, String kind) {
  final m = [
    for (final x in s.mockExams)
      if (x.kind == kind) x,
  ]..sort((a, b) => a.date.compareTo(b.date));
  if (m.isEmpty) return null;
  final last = m.length >= 2 ? (m[m.length - 1].net + m[m.length - 2].net) / 2 : m.last.net;
  return last;
}

/// Program verisinden (YÖK Atlas) gelen gerçek netler varsa onları kullanır.
GoalPlan buildGoalPlan(AppState s, Goal g, {NetTarget? atlasNets}) {
  final fullTier = tierFor(g.rank);
  final nets = atlasNets ?? netsForRank(g.type, g.rank);
  final t0 = today();
  final daysLeft = math.max(1, daysBetween(t0, s.settings.examDate));
  final (phase, factor) = phaseFor(daysLeft);
  final tier = fullTier.scaled(factor);
  final weeksLeft = daysLeft / 7;
  final studyWeeks = math.max(2.0, weeksLeft - 10);

  // Konu ihtiyacı: her dersin konularının, bölüm netine düşen payı kadarı.
  final share = <String, double>{};
  for (final sec in nets.sections) {
    for (final id in sec.subjects) {
      share[id] = math.max(share[id] ?? 0, sec.topicShare);
    }
  }
  final subjects = <SubjectNeed>[];
  for (final e in share.entries) {
    final sub = s.curriculum.subjectById[e.key];
    if (sub == null) continue;
    final total = sub.topicCount;
    var done = 0;
    for (final t in sub.topics) {
      if (s.progress[t.id]?.status == TopicStatus.done) done++;
    }
    subjects.add(SubjectNeed(sub, total, done, (total * e.value).ceil()));
  }

  // Son 14 gün gerçekleri.
  final since = t0.subtract(const Duration(days: 14));
  var mins = 0, qs = 0;
  for (final l in s.logs) {
    if (!l.date.isBefore(since)) {
      mins += l.minutes;
      qs += l.questions;
    }
  }
  var recentTopics = 0;
  for (final p in s.progress.values) {
    if (p.status == TopicStatus.done && p.doneAt != null && !p.doneAt!.isBefore(since)) recentTopics++;
  }
  final hasData = s.logs.isNotEmpty;

  final left = subjects.fold(0, (a, x) => a + x.left);
  final topicsPerWeek = left / studyWeeks;
  final lastTyt = _lastNet(s, 'TYT'), lastAyt = _lastNet(s, 'AYT');

  final monthsLeft = math.max(1.0, daysLeft / 30.4);
  // Bugün olman gereken net: sınavdaki hedeften, kalan aylarda makul artış kadar geride.
  double nowTarget(double target, double gain, double floor) => math.max(floor, target - monthsLeft * gain);
  final pace = <PaceItem>[
    PaceItem(
      'Günlük çalışma',
      hasData ? mins / 14 / 60 : null,
      tier.avgDailyH,
      'saat',
      hint: 'Hafta içi ${fmtH(tier.weekdayH)}, hafta sonu ${fmtH(tier.weekendH)}',
    ),
    PaceItem('Günlük soru', hasData ? qs / 14 : null, tier.qPerDay.toDouble(), 'soru'),
    PaceItem(
      'Haftalık konu',
      hasData || recentTopics > 0 ? recentTopics / 2 : null,
      math.max(0.5, topicsPerWeek),
      'konu',
      hint: 'Kalan $left konu, ${studyWeeks.round()} haftada (son 10 hafta tekrar)',
    ),
    if (lastTyt != null)
      PaceItem(
        'TYT neti',
        lastTyt,
        nowTarget(nets.tyt, tytGainPerMonth, nets.tyt * .45),
        'net',
        hint:
            'Sınavda ${nets.tyt.round()} • bundan sonra ayda +${((nets.tyt - lastTyt) / monthsLeft).clamp(0, 99).toStringAsFixed(1)} net yeter',
      ),
    if (lastAyt != null)
      PaceItem(
        g.type == 'DİL' ? 'YDT neti' : 'AYT neti',
        lastAyt,
        nowTarget(nets.ayt, aytGainPerMonth, nets.ayt * .3),
        'net',
        hint:
            'Sınavda ${nets.ayt.round()} • bundan sonra ayda +${((nets.ayt - lastAyt) / monthsLeft).clamp(0, 99).toStringAsFixed(1)} net yeter',
      ),
  ];

  final h = s.settings.life;
  double? a(double v) => h.filled ? v : null;
  final life = <LifeItem>[
    LifeItem(
      'sleep',
      'Uyku',
      'saat/gün',
      8.5,
      a(h.sleep),
      lowerIsBetter: false,
      min: 7.5,
      note: 'Uykudan çalınan saat ezberi siler. Derece öğrencileri de 7,5-8,5 saat uyur.',
    ),
    LifeItem(
      'study',
      'Ders',
      'saat/gün',
      tier.avgDailyH,
      hasData ? mins / 14 / 60 : null,
      lowerIsBetter: false,
      note: 'Uygulamadaki çalışma kayıtlarından (son 14 gün).',
    ),
    LifeItem(
      'game',
      'Oyun',
      'saat/gün',
      tier.gameH,
      a(h.game),
      lowerIsBetter: true,
      note: 'Hafta sonu topluca oynamak, her gün azar azar oynamaktan iyidir.',
    ),
    LifeItem('phone', 'Telefon / sosyal medya', 'saat/gün', tier.phoneH, a(h.phone), lowerIsBetter: true),
    LifeItem('food', 'Yemek', 'saat/gün', 1.5, a(h.food), lowerIsBetter: true, min: .75, note: 'Masada, ekransız; mola sayılır.'),
    LifeItem(
      'friends',
      'Arkadaşlar (yüz yüze)',
      'saat/hafta',
      tier.friendsWeekH,
      a(h.friends),
      lowerIsBetter: false,
      min: 2,
      note: 'Tamamen kesmek motivasyonu düşürür; ölçülü tut.',
    ),
    LifeItem('sport', 'Spor / yürüyüş', 'saat/hafta', 3, a(h.sport), lowerIsBetter: false, note: 'Haftada 3×45 dk dikkat süresini uzatır.'),
  ];

  return GoalPlan(
    goal: g,
    tier: tier,
    fullTier: fullTier,
    phase: phase,
    nets: nets,
    subjects: subjects..sort((a, b) => b.left.compareTo(a.left)),
    daysLeft: daysLeft,
    weeksLeft: weeksLeft,
    studyWeeks: studyWeeks,
    pace: pace,
    life: life,
    lastTyt: lastTyt,
    lastAyt: lastAyt,
    topicsPerWeek: topicsPerWeek,
  );
}

String fmtH(double h) {
  final m = (h * 60).round();
  if (m < 60) return '$m dk';
  final hh = m ~/ 60, mm = m % 60;
  return mm == 0 ? '$hh sa' : '$hh sa $mm dk';
}

String fmtRank(int r) {
  final s = r.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Toplam TYT/AYT netinden sıra: bölümlere, o seviyede yerleşenlerin gerçek net dağılımıyla bölünür
/// (bölüm netleri bilinmiyorsa). OBP verilmezse o sıradaki yerleşenlerin medyan OBP'si kullanılır.
({int rank, double score}) rankForNets(String type, double tyt, double ayt, {double? obp, bool broken = false}) {
  final tm = YksData.instance!.model(type);
  // Toplamı en yakın olan sıra bandını bul, bölüm paylarını oradan al.
  var best = 1e18;
  Map<String, double> shape = {};
  for (final r in [for (var e = 2.0; e <= 6.1; e += 0.1) math.pow(10, e)]) {
    final (n, _, _) = netsAtRank(tm, r);
    final t = n.entries.where((x) => x.key.startsWith('tyt')).fold(0.0, (a, x) => a + x.value);
    final a = n.entries.where((x) => !x.key.startsWith('tyt')).fold(0.0, (a, x) => a + x.value);
    final d = (t - tyt).abs() + (a - ayt).abs();
    if (d < best) {
      best = d;
      shape = n;
    }
  }
  final st = shape.entries.where((x) => x.key.startsWith('tyt')).fold(0.0, (a, x) => a + x.value);
  final sa = shape.entries.where((x) => !x.key.startsWith('tyt')).fold(0.0, (a, x) => a + x.value);
  final nets = {
    for (final e in shape.entries)
      e.key: e.key.startsWith('tyt') ? (st == 0 ? 0.0 : e.value * tyt / st) : (sa == 0 ? 0.0 : e.value * ayt / sa),
  };
  var o = obp;
  if (o == null) {
    final r0 = quickRank(tm, nets, 380).rank;
    o = netsAtRank(tm, r0).$2;
  }
  return quickRank(tm, nets, o, broken: broken);
}
