// Gerçek veriye dayalı sıralama motoru.
//
// Veri: assets/yks_data.json (tool/fetch_yks_data.py üretir).
//  - Net → puan: YÖK Atlas'ta her programa yerleşen son adayın netleri, OBP'si ve taban puanı ile
//    yıl yıl doğrusal regresyon (ÖSYM standart puanı doğrusal olduğu için puan netlerin doğrusal
//    fonksiyonudur). Katsayılar "o yıl 1 net kaç puan" demektir.
//  - Puan → sıra: YÖK Atlas tercih kılavuzundaki binlerce (en küçük puan, başarı sırası) çifti.
//  - OBP: yerleştirme puanı = sınav puanı + OBP × 0,12 (geçen yıl yerleştiysen 0,06).
// Elle girilmiş eğri ya da sabit net kazancı yoktur.
import 'dart:convert';
import 'dart:math' as math;

class RankBand {
  RankBand(this.rank, this.obp, this.score, this.nets, this.n);
  final int rank, n;
  final double obp, score;
  final Map<String, double> nets;
}

class RealCheck {
  RealCheck(this.university, this.program, this.nets, this.obp, this.score, this.rank);
  final String university, program;
  final Map<String, double> nets;
  final double obp, score;
  final int rank;
}

class YearModel {
  YearModel({
    required this.year,
    required this.b,
    required this.c,
    required this.mae,
    required this.p95,
    required this.r2,
    required this.n,
    required this.curve,
    required this.curveErr,
    required this.curveN,
    required this.bands,
    required this.checks,
  });
  final int year, n, curveN;
  final Map<String, double> b;
  final double c, mae, p95, r2;
  final double? curveErr;

  /// (yerleştirme puanı, başarı sırası), puana göre azalan.
  final List<(double, int)> curve;
  final List<RankBand> bands;
  final List<RealCheck> checks;

  /// OBP hariç sınav puanı.
  double examScore(Map<String, double> nets) {
    var v = c;
    for (final e in b.entries) {
      v += e.value * (nets[e.key] ?? 0);
    }
    return v;
  }

  double rankAt(double score) {
    final cv = curve;
    late (double, int) a, z;
    if (score >= cv.first.$1) {
      a = cv[0];
      z = cv[1];
    } else if (score <= cv.last.$1) {
      a = cv[cv.length - 2];
      z = cv.last;
    } else {
      for (var i = 0; i < cv.length - 1; i++) {
        if (cv[i].$1 >= score && score >= cv[i + 1].$1) {
          a = cv[i];
          z = cv[i + 1];
          break;
        }
      }
    }
    final t = (a.$1 - score) / (a.$1 - z.$1);
    final r = math.exp(math.log(a.$2) + (math.log(z.$2) - math.log(a.$2)) * t);
    return r.clamp(1, 3000000).toDouble();
  }

  /// Sıradan yerleştirme puanı (eğrinin tersi).
  double scoreAt(num rank) {
    final r = rank.toDouble().clamp(1, 3000000);
    final cv = curve;
    if (r <= cv.first.$2) return cv.first.$1;
    if (r >= cv.last.$2) return cv.last.$1;
    for (var i = 0; i < cv.length - 1; i++) {
      final a = cv[i], z = cv[i + 1];
      if (a.$2 <= r && r <= z.$2) {
        final t = (math.log(r) - math.log(a.$2)) / (math.log(z.$2) - math.log(a.$2));
        return a.$1 + (z.$1 - a.$1) * t;
      }
    }
    return cv.last.$1;
  }

  /// O sıraya yerleşen son adayların medyan netleri ve OBP'si (log-sıra ara değer).
  (Map<String, double>, double, double) bandAt(num rank) {
    final bs = bands;
    final r = math.log(rank.toDouble().clamp(1, 3000000));
    if (r <= math.log(bs.first.rank)) return (bs.first.nets, bs.first.obp, bs.first.score);
    if (r >= math.log(bs.last.rank)) return (bs.last.nets, bs.last.obp, bs.last.score);
    for (var i = 0; i < bs.length - 1; i++) {
      final a = bs[i], z = bs[i + 1];
      final la = math.log(a.rank), lz = math.log(z.rank);
      if (la <= r && r <= lz) {
        final t = (r - la) / (lz - la);
        return (
          {for (final k in a.nets.keys) k: a.nets[k]! + ((z.nets[k] ?? a.nets[k]!) - a.nets[k]!) * t},
          a.obp + (z.obp - a.obp) * t,
          a.score + (z.score - a.score) * t,
        );
      }
    }
    return (bs.last.nets, bs.last.obp, bs.last.score);
  }
}

class Backtest {
  Backtest(this.label, this.n, this.scoreMeanErr, this.scoreMAE, this.rankMedianAbsPct, this.rankP90AbsPct, this.rankMedianPct);
  final String label;
  final int n;
  final double scoreMeanErr, scoreMAE, rankMedianAbsPct, rankP90AbsPct, rankMedianPct;
}

class TypeModel {
  TypeModel(this.type, this.keys, this.years, this.backtest);
  final String type;
  final List<String> keys;
  final Map<int, YearModel> years;
  final Backtest? backtest;
  List<int> get yearList => years.keys.toList()..sort();
}

class FreqGroup {
  FreqGroup(this.subject, this.name, this.total, this.topics);
  final String subject, name;
  final int total;
  final List<String> topics;
}

class YksData {
  YksData({required this.fetched, required this.sources, required this.types, required this.groups, required this.freqLabel, required this.freqExams, required this.osym});
  final String fetched;
  final Map<String, String> sources;
  final Map<String, TypeModel> types;
  final List<FreqGroup> groups;
  final String freqLabel;
  final int freqExams;
  final Map<String, dynamic> osym;

  static YksData? instance;

  TypeModel model(String type) => types[type] ?? types['SAY']!;

  factory YksData.parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    Map<String, double> m(dynamic x) => {for (final e in (x as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()};
    final types = <String, TypeModel>{};
    for (final te in (j['types'] as Map<String, dynamic>).entries) {
      final td = te.value as Map<String, dynamic>;
      final years = <int, YearModel>{};
      for (final ye in (td['years'] as Map<String, dynamic>).entries) {
        final y = ye.value as Map<String, dynamic>;
        final b = m(y['b']);
        final c = b.remove('c')!;
        years[int.parse(ye.key)] = YearModel(
          year: int.parse(ye.key),
          b: b,
          c: c,
          mae: (y['mae'] as num).toDouble(),
          p95: (y['p95'] as num).toDouble(),
          r2: (y['r2'] as num).toDouble(),
          n: y['n'] as int,
          curveN: (y['curveN'] ?? 0) as int,
          curveErr: (y['curveErr'] as num?)?.toDouble(),
          curve: [for (final p in y['curve'] as List) ((p[0] as num).toDouble(), (p[1] as num).toInt())],
          bands: [
            for (final bd in y['bands'] as List)
              RankBand(bd['rank'] as int, (bd['obp'] as num).toDouble(), (bd['score'] as num).toDouble(), m(bd['nets']), bd['n'] as int),
          ],
          checks: [
            for (final c in (y['checks'] ?? const []) as List)
              RealCheck(c['uni'] as String, c['prog'] as String, m(c['nets']), (c['obp'] as num).toDouble(), (c['score'] as num).toDouble(),
                  c['rank'] as int),
          ],
        );
      }
      final bt = td['backtest'] as Map<String, dynamic>?;
      types[te.key] = TypeModel(
        te.key,
        [for (final k in td['keys'] as List) k as String],
        years,
        bt == null
            ? null
            : Backtest(bt['label'] as String, bt['n'] as int, (bt['scoreMeanErr'] as num).toDouble(), (bt['scoreMAE'] as num).toDouble(),
                (bt['rankMedianAbsPct'] as num).toDouble(), (bt['rankP90AbsPct'] as num).toDouble(), (bt['rankMedianPct'] as num).toDouble()),
      );
    }
    final tf = j['topicFreq'] as Map<String, dynamic>;
    return YksData(
      fetched: j['fetched'] as String,
      sources: {for (final e in (j['sources'] as Map<String, dynamic>).entries) e.key: e.value as String},
      types: types,
      groups: [
        for (final g in tf['groups'] as List)
          FreqGroup(g['subject'] as String, g['name'] as String, g['total'] as int, [for (final t in g['topics'] as List) t as String]),
      ],
      freqLabel: tf['label'] as String,
      freqExams: tf['exams'] as int,
      osym: j['osym2026'] as Map<String, dynamic>,
    );
  }
}

// ---------------------------------------------------------------------------
// Simülasyon
// ---------------------------------------------------------------------------

/// Bölüm anahtarının soru sayısı (ÖSYM YKS).
const sectionMax = {
  'tyt-tur': 40, 'tyt-sos': 20, 'tyt-mat': 40, 'tyt-fen': 20,
  'ayt-mat': 40, 'ayt-fiz': 14, 'ayt-kim': 13, 'ayt-biy': 13,
  'ayt-edb': 24, 'ayt-tar1': 10, 'ayt-cog1': 6, 'ayt-tar2': 11, 'ayt-cog2': 11, 'ayt-fel': 12, 'ayt-din': 6,
  'ydt-ydt': 80,
};

const sectionLabel = {
  'tyt-tur': 'TYT Türkçe', 'tyt-sos': 'TYT Sosyal', 'tyt-mat': 'TYT Matematik', 'tyt-fen': 'TYT Fen',
  'ayt-mat': 'AYT Matematik', 'ayt-fiz': 'AYT Fizik', 'ayt-kim': 'AYT Kimya', 'ayt-biy': 'AYT Biyoloji',
  'ayt-edb': 'AYT Edebiyat', 'ayt-tar1': 'AYT Tarih-1', 'ayt-cog1': 'AYT Coğrafya-1', 'ayt-tar2': 'AYT Tarih-2',
  'ayt-cog2': 'AYT Coğrafya-2', 'ayt-fel': 'AYT Felsefe Grubu', 'ayt-din': 'AYT Din Kültürü', 'ydt-ydt': 'YDT',
};

/// Simülasyondaki bir konu kazancı: bölüm, beklenen net ve öğrenme katsayısı aralığındaki uçlar.
class GainItem {
  GainItem(this.key, this.mean, this.lo, this.hi);
  final String key;
  final double mean, lo, hi;
}

class RankRange {
  RankRange({
    required this.best,
    required this.mid,
    required this.worst,
    required this.scoreLo,
    required this.scoreMid,
    required this.scoreHi,
    required this.byYear,
    required this.obpPoints,
    required this.nets,
  });

  /// %10 (iyi gün), %50, %90 (kötü gün) başarı sırası.
  final int best, mid, worst;

  /// Yerleştirme puanı (OBP dahil) aralığı.
  final double scoreLo, scoreMid, scoreHi;

  /// Ortalama netlerle yıl yıl (yerleştirme puanı, sıra).
  final Map<int, (double, int)> byYear;
  final double obpPoints;
  final Map<String, double> nets;
}

double obpCoef(bool broken) => broken ? 0.06 : 0.12;

Map<String, double> _capNets(Map<String, double> n) => {for (final e in n.entries) e.key: e.value.clamp(0, (sectionMax[e.key] ?? 120).toDouble()).toDouble()};

/// Ortalama netlerle iki yılın sırasının geometrik ortalaması (hızlı, deterministik).
({int rank, double score}) quickRank(TypeModel tm, Map<String, double> nets, double? obp, {bool broken = false}) {
  final n = _capNets(nets);
  var lr = 0.0, sc = 0.0;
  for (final y in tm.years.values) {
    final s = y.examScore(n) + (obp ?? 0) * obpCoef(broken);
    sc += s;
    lr += math.log(y.rankAt(s));
  }
  final k = tm.years.length;
  return (rank: math.exp(lr / k).round(), score: sc / k);
}

/// Monte Carlo: kişisel net dalgalanması (oturum başına σ), konu kazancında öğrenme katsayısı aralığı,
/// veri yılı (2024/2025) ve regresyon hatası birlikte çekilir. Sonuç %10–%50–%90 sırası.
RankRange simulateRank(
  TypeModel tm,
  Map<String, double> nets, {
  double? obp,
  bool broken = false,
  double sigmaTyt = 6,
  double sigmaAyt = 5,
  List<GainItem> gains = const [],
  int draws = 1200,
  int seed = 2028,
}) {
  final rnd = math.Random(seed);
  double gauss() {
    final u = math.max(1e-12, rnd.nextDouble()), v = rnd.nextDouble();
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }

  final years = tm.yearList;
  final keys = tm.keys;
  final tytKeys = [for (final k in keys) if (k.startsWith('tyt')) k];
  final aytKeys = [for (final k in keys) if (!k.startsWith('tyt')) k];
  int tot(List<String> ks) => ks.fold(0, (a, k) => a + (sectionMax[k] ?? 0));
  final tT = tot(tytKeys), tA = math.max(1, tot(aytKeys));
  final obpPts = (obp ?? 0) * obpCoef(broken);

  final ranks = <double>[], scores = <double>[];
  for (var d = 0; d < draws; d++) {
    final y = tm.years[years[d % years.length]]!;
    final zt = gauss() * sigmaTyt, za = gauss() * sigmaAyt;
    final k = rnd.nextDouble(); // öğrenme katsayısı: lo..hi arasında
    final n = <String, double>{};
    for (final key in keys) {
      final share = (sectionMax[key] ?? 0) / (key.startsWith('tyt') ? tT : tA);
      n[key] = (nets[key] ?? 0) + (key.startsWith('tyt') ? zt : za) * share;
    }
    for (final g in gains) {
      n[g.key] = (n[g.key] ?? 0) + g.lo + (g.hi - g.lo) * k;
    }
    final s = y.examScore(_capNets(n)) + obpPts + gauss() * y.mae * 1.25;
    scores.add(s);
    ranks.add(y.rankAt(s));
  }
  ranks.sort();
  scores.sort();
  double q(List<double> v, double p) => v[(p * (v.length - 1)).round()];

  final mean = Map<String, double>.of(nets);
  for (final g in gains) {
    mean[g.key] = (mean[g.key] ?? 0) + g.mean;
  }
  final capped = _capNets(mean);
  return RankRange(
    best: q(ranks, .1).round(),
    mid: q(ranks, .5).round(),
    worst: q(ranks, .9).round(),
    scoreLo: q(scores, .1),
    scoreMid: q(scores, .5),
    scoreHi: q(scores, .9),
    byYear: {
      for (final yr in years)
        yr: (
          tm.years[yr]!.examScore(capped) + obpPts,
          tm.years[yr]!.rankAt(tm.years[yr]!.examScore(capped) + obpPts).round(),
        ),
    },
    obpPoints: obpPts,
    nets: capped,
  );
}

/// Bir bölümde 1 net daha: kaç puan, şu anki yerinde kaç kişi öne geçersin (iki yılın ortalaması).
({double points, int people}) oneNet(TypeModel tm, Map<String, double> nets, double? obp, String key, {bool broken = false}) {
  var pts = 0.0, ppl = 0.0;
  for (final y in tm.years.values) {
    final s = y.examScore(_capNets(nets)) + (obp ?? 0) * obpCoef(broken);
    final b = y.b[key] ?? 0;
    pts += b;
    ppl += y.rankAt(s) - y.rankAt(s + b);
  }
  final k = tm.years.length;
  return (points: pts / k, people: (ppl / k).round());
}

/// Bir sıraya yerleşen son adayların gerçek medyan netleri (iki yılın ortalaması) ve OBP'si.
(Map<String, double>, double, double) netsAtRank(TypeModel tm, num rank) {
  final out = <String, double>{};
  var obp = 0.0, sc = 0.0;
  for (final y in tm.years.values) {
    final (n, o, s) = y.bandAt(rank);
    for (final e in n.entries) {
      out[e.key] = (out[e.key] ?? 0) + e.value / tm.years.length;
    }
    obp += o / tm.years.length;
    sc += s / tm.years.length;
  }
  return (out, obp, sc);
}
