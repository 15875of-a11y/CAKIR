import 'dart:math' as math;

import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Hedef motoru: hedef sıralamadan netlere, konulara, günlük tempoya ve yaşam
/// dengesine giden yol. Sıralama→net eğrileri YKS 2024-2025 sonuçlarının
/// yaklaşık değerleridir; YÖK Atlas program verisi yüklendiğinde programın
/// gerçek "yerleşenlerin net ortalaması" bunların yerine geçer.

class _Anchor {
  const _Anchor(this.rank, this.tyt, this.ayt, this.score);
  final int rank;
  final double tyt, ayt, score;
}

const _curves = <String, List<_Anchor>>{
  'SAY': [
    _Anchor(100, 115, 78, 555),
    _Anchor(1000, 108, 71, 525),
    _Anchor(5000, 100, 62, 495),
    _Anchor(10000, 95, 57, 478),
    _Anchor(25000, 87, 48, 450),
    _Anchor(50000, 79, 39, 420),
    _Anchor(100000, 69, 29, 385),
    _Anchor(200000, 57, 18, 340),
    _Anchor(300000, 48, 12, 305),
    _Anchor(450000, 38, 7, 275),
  ],
  'EA': [
    _Anchor(100, 112, 74, 530),
    _Anchor(1000, 104, 66, 500),
    _Anchor(5000, 96, 58, 470),
    _Anchor(10000, 91, 53, 455),
    _Anchor(25000, 84, 45, 430),
    _Anchor(50000, 77, 38, 405),
    _Anchor(100000, 68, 30, 375),
    _Anchor(200000, 57, 21, 335),
    _Anchor(450000, 40, 11, 280),
  ],
  'SÖZ': [
    _Anchor(100, 105, 72, 510),
    _Anchor(1000, 97, 66, 480),
    _Anchor(5000, 90, 59, 455),
    _Anchor(10000, 86, 55, 440),
    _Anchor(25000, 80, 49, 420),
    _Anchor(50000, 74, 43, 400),
    _Anchor(100000, 66, 36, 370),
    _Anchor(200000, 55, 27, 335),
    _Anchor(450000, 39, 15, 280),
  ],
  'DİL': [
    _Anchor(100, 95, 78, 520),
    _Anchor(1000, 88, 75, 495),
    _Anchor(5000, 80, 70, 465),
    _Anchor(10000, 75, 66, 445),
    _Anchor(25000, 68, 60, 415),
    _Anchor(50000, 60, 52, 385),
    _Anchor(100000, 50, 40, 340),
  ],
};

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

/// Sıralamaya göre ortalama yerleşen netleri (log-doğrusal ara değer).
NetTarget netsForRank(String type, int rank) {
  final c = _curves[type] ?? _curves['SAY']!;
  final r = rank.clamp(1, 2000000).toDouble();
  late double tyt, ayt, score;
  if (r <= c.first.rank) {
    final k = (math.log(c.first.rank / r) / math.ln10).clamp(0, 2);
    tyt = math.min(119.5, c.first.tyt + 2.5 * k);
    ayt = math.min(79.5, c.first.ayt + 1.0 * k);
    score = c.first.score + 15 * k;
  } else if (r >= c.last.rank) {
    final a = c[c.length - 2], b = c.last;
    final t = (math.log(r / a.rank) / math.log(b.rank / a.rank));
    tyt = math.max(10, a.tyt + (b.tyt - a.tyt) * t);
    ayt = math.max(0, a.ayt + (b.ayt - a.ayt) * t);
    score = math.max(150, a.score + (b.score - a.score) * t);
  } else {
    for (var i = 0; i < c.length - 1; i++) {
      final a = c[i], b = c[i + 1];
      if (r >= a.rank && r <= b.rank) {
        final t = math.log(r / a.rank) / math.log(b.rank / a.rank);
        tyt = a.tyt + (b.tyt - a.tyt) * t;
        ayt = a.ayt + (b.ayt - a.ayt) * t;
        score = a.score + (b.score - a.score) * t;
        break;
      }
    }
  }
  return NetTarget(tyt, ayt, score, splitNets(type, tyt, ayt));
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

// Kayıp ağırlıkları: toplam eksik netin bölümlere tipik dağılımı.
const _tytLoss = {
  'SAY': {'tur': .28, 'sos': .20, 'mat': .32, 'fen': .20},
  'EA': {'tur': .25, 'sos': .18, 'mat': .33, 'fen': .24},
  'SÖZ': {'tur': .20, 'sos': .12, 'mat': .40, 'fen': .28},
  'DİL': {'tur': .20, 'sos': .15, 'mat': .37, 'fen': .28},
};
const _aytLoss = {
  'SAY': {'mat': .45, 'fiz': .22, 'kim': .16, 'biy': .17},
  'EA': {'mat': .55, 'edb': .25, 'tar1': .12, 'cog1': .08},
  'SÖZ': {'edb': .28, 'tar1': .12, 'cog1': .07, 'tar2': .15, 'cog2': .13, 'fel': .17, 'din': .08},
  'DİL': {'ydt': 1.0},
};

Map<String, double> _distribute(Map<String, int> size, Map<String, double> w, double loss) {
  final out = {for (final k in size.keys) k: 0.0};
  var left = loss;
  var open = size.keys.toSet();
  for (var it = 0; it < 6 && left > 0.01 && open.isNotEmpty; it++) {
    final ws = open.fold(0.0, (a, k) => a + (w[k] ?? .1));
    var used = 0.0;
    for (final k in open.toList()) {
      final add = left * (w[k] ?? .1) / ws;
      final cap = size[k]! - out[k]!;
      final v = math.min(add, cap);
      out[k] = out[k]! + v;
      used += v;
      if (out[k]! >= size[k]! - 1e-6) open.remove(k);
    }
    left -= used;
  }
  return out;
}

List<SectionNeed> splitNets(String type, double tyt, double ayt) {
  final tl = _distribute({for (final s in _tytLayout) s.$1: s.$3}, _tytLoss[type]!, 120 - tyt);
  final al = _aytLayout[type]!;
  final aMax = al.fold(0, (a, s) => a + s.$3);
  final aLoss = _distribute({for (final s in al) s.$1: s.$3}, _aytLoss[type]!, aMax - ayt);
  double r1(double v) => (v * 2).round() / 2;
  return [
    for (final s in _tytLayout) SectionNeed('TYT', s.$1, s.$2, s.$3, r1(s.$3 - tl[s.$1]!), s.$4),
    for (final s in al) SectionNeed(type == 'DİL' ? 'YDT' : 'AYT', s.$1, s.$2, s.$3, r1(s.$3 - aLoss[s.$1]!), s.$4),
  ];
}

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

/// Netlerden yaklaşık sıralama ve puan (sıralama→net eğrisinin tersi).
/// AYT neti puanda TYT netinden ağır bastığı için 1,5 katı sayılır.
({int rank, double score}) rankForNets(String type, double tyt, double ayt) {
  final c = _curves[type] ?? _curves['SAY']!;
  double v(double t, double a) => t + 1.5 * a;
  final x = v(tyt, ayt);
  ({int rank, double score}) lerp(_Anchor a, _Anchor b) {
    final va = v(a.tyt, a.ayt), vb = v(b.tyt, b.ayt);
    final t = va == vb ? 0.0 : (va - x) / (va - vb);
    final r = math.exp(math.log(a.rank) + (math.log(b.rank) - math.log(a.rank)) * t);
    return (rank: r.round().clamp(50, 2000000), score: (a.score + (b.score - a.score) * t).clamp(100, 560).toDouble());
  }

  if (x >= v(c.first.tyt, c.first.ayt)) return lerp(c[0], c[1]);
  for (var i = 0; i < c.length - 1; i++) {
    if (x <= v(c[i].tyt, c[i].ayt) && x >= v(c[i + 1].tyt, c[i + 1].ayt)) return lerp(c[i], c[i + 1]);
  }
  return lerp(c[c.length - 2], c.last);
}
