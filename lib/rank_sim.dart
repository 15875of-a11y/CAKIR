// Kişisel sıralama simülatörü: senin denemelerin + OBP'n + konu kazançların → gerçek veriyle sıralama aralığı.
//
// Konu kazancı (sabit "1–2 net" YOK):
//   E[Δnet] = q × p × k × c
//   q: konudan yılda çıkan soru (2018–2026 çıkmış sorular, 9 sınav, assets/topic_weights.json)
//   p: senin o konudaki hata oranın (kendi soruların + denemede kaçanlar + ders ortalaması, Bayes)
//   k: konu bitince kapanan hata payı (öğrenme katsayısı, 0,5; aralık 0,3–0,7)
//   c: yanlış→doğru 1,25 net, boş→doğru 1 net (senin yanlış/boş oranınla)
// Her YKS sorusu tek bir konuya yazılır; bir bölümün toplam kazancı boş kalan neti geçemez.
import 'dart:convert';
import 'dart:math' as math;

import 'exam_analysis.dart' show studyBetween;
import 'goal.dart' show fmtRank;
import 'models.dart';
import 'rank_model.dart';
import 'state.dart';
import 'util.dart';
import 'week.dart';

/// YKS'de dersin yıllık soru sayısı.
const yksQuestions = {
  'tyt-tur': 40, 'tyt-mat': 40, 'tyt-fiz': 7, 'tyt-kim': 7, 'tyt-biy': 6,
  'tyt-tar': 5, 'tyt-cog': 5, 'tyt-fel': 5, 'tyt-din': 5,
  'ayt-mat': 40, 'ayt-fiz': 14, 'ayt-kim': 13, 'ayt-biy': 13, 'ayt-edb': 24,
  'ayt-tar': 21, 'ayt-cog': 17, 'ayt-fel': 12, 'ayt-din': 6,
};

/// Konu dersinin simülasyondaki bölümü.
String sectionKeyOfSubject(String subjectId) {
  switch (subjectId) {
    case 'tyt-fiz':
    case 'tyt-kim':
    case 'tyt-biy':
      return 'tyt-fen';
    case 'tyt-tar':
    case 'tyt-cog':
    case 'tyt-fel':
    case 'tyt-din':
      return 'tyt-sos';
    case 'ayt-tar':
      return 'ayt-tar1';
    case 'ayt-cog':
      return 'ayt-cog1';
    default:
      return subjectId;
  }
}

String rankType(AppState s) => s.settings.field == 'TYT' ? 'SAY' : s.settings.field;

TypeModel? modelOf(AppState s) => YksData.instance?.model(rankType(s));

// ---------------------------------------------------------------------------
// Netlerin: son denemelerden bölüm bölüm, tam sınava oranlanmış
// ---------------------------------------------------------------------------

class NetProfile {
  NetProfile(this.nets, this.notes, this.sigmaTyt, this.sigmaAyt, this.sigmaNote, this.lastTyt, this.lastAyt);
  final Map<String, double> nets;
  final List<String> notes;
  final double sigmaTyt, sigmaAyt;
  final String sigmaNote;
  final MockExam? lastTyt, lastAyt;
  double get tyt => nets.entries.where((e) => e.key.startsWith('tyt')).fold(0.0, (a, e) => a + e.value);
  double get ayt => nets.entries.where((e) => !e.key.startsWith('tyt')).fold(0.0, (a, e) => a + e.value);
}

/// Denemenin bölüm netleri, tam sınav soru sayısına oranlanmış. Girilmeyen bölüm: denemedeki ortalama oranla.
Map<String, double> examSectionNets(AppState s, MockExam m, {List<String>? notes}) {
  final out = <String, double>{};
  final secs = sectionsFor(m.kind, s.settings.field);
  var have = 0.0, cnt = 0;
  final missing = <ExamSection>[];
  for (final sec in secs) {
    final sc = m.scores[sec.key];
    final asked = m.countOf(sec);
    if (sc == null || asked == 0) {
      missing.add(sec);
      continue;
    }
    final v = sc.net * sec.count / asked;
    out['${m.kind == 'TYT' ? 'tyt' : 'ayt'}-${sec.key}'] = v;
    have += v;
    cnt += sec.count;
  }
  if (missing.isNotEmpty && cnt > 0) {
    final ratio = have / cnt;
    for (final sec in missing) {
      out['${m.kind == 'TYT' ? 'tyt' : 'ayt'}-${sec.key}'] = ratio * sec.count;
    }
    notes?.add('${m.kind} denemende girilmeyen bölüm(ler) (${missing.map((x) => x.name).join(', ')}) denemedeki ortalama başarınla dolduruldu');
  }
  return out;
}

NetProfile netProfile(AppState s, {int? upto}) {
  final exams = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  final last = upto ?? exams.length - 1;
  MockExam? t, a;
  for (var i = 0; i <= last && i < exams.length; i++) {
    if (exams[i].kind == 'TYT') t = exams[i];
    if (exams[i].kind == 'AYT') a = exams[i];
  }
  final notes = <String>[];
  final nets = <String, double>{};
  if (t != null) nets.addAll(examSectionNets(s, t, notes: notes));
  if (a != null) nets.addAll(examSectionNets(s, a, notes: notes));
  final field = s.settings.field;
  double ratioOf(String prefix) {
    final ks = nets.keys.where((k) => k.startsWith(prefix));
    final c = ks.fold(0, (x, k) => x + (sectionMax[k] ?? 0));
    return c == 0 ? 0 : ks.fold(0.0, (x, k) => x + nets[k]!) / c;
  }

  if (t == null && a != null) {
    final r = ratioOf('ayt');
    for (final sec in tytSections) {
      nets['tyt-${sec.key}'] = r * sec.count;
    }
    notes.add('TYT denemen yok: TYT\'yi AYT\'deki başarı oranınla yaptığın varsayıldı (tahmin)');
  }
  if (a == null && t != null) {
    final r = ratioOf('tyt');
    for (final sec in sectionsFor('AYT', field)) {
      nets['ayt-${sec.key}'] = r * sec.count;
    }
    notes.add('AYT denemen yok: AYT\'yi TYT\'deki başarı oranınla yaptığın varsayıldı (tahmin)');
  }
  if (t != null) notes.add('TYT: ${fmtDateShort(t.date)} denemen');
  if (a != null) notes.add('AYT: ${fmtDateShort(a.date)} denemen');

  // Kişisel dalgalanma: aynı tür denemelerin toplam netlerinin standart sapması.
  double? sd(String kind) {
    final v = [
      for (var i = 0; i <= last && i < exams.length; i++)
        if (exams[i].kind == kind) examSectionNets(s, exams[i]).values.fold(0.0, (x, y) => x + y),
    ];
    if (v.length < 3) return null;
    final m = v.reduce((x, y) => x + y) / v.length;
    return math.sqrt(v.fold(0.0, (x, y) => x + (y - m) * (y - m)) / (v.length - 1));
  }

  final st = sd('TYT'), sa = sd('AYT');
  final note = (st == null || sa == null)
      ? 'Dalgalanma için en az 3 TYT ve 3 AYT denemesi gerekir; eksik olanda varsayılan kullanıldı (TYT ±6, AYT ±5 net, model varsayımı). Deneme girdikçe aralık daralır.'
      : 'Dalgalanma senin denemelerinden: TYT ±${st.toStringAsFixed(1)}, AYT ±${sa.toStringAsFixed(1)} net.';
  return NetProfile(nets, notes, (st ?? 6).clamp(2.5, 15).toDouble(), (sa ?? 5).clamp(2.5, 15).toDouble(), note, t, a);
}

// ---------------------------------------------------------------------------
// Konu soru sıklığı
// ---------------------------------------------------------------------------

class TopicFreq {
  TopicFreq(this.perExam, this.label, this.group, this.compiled, {this.years, this.kind = 'model', this.note, this.dep = 0, this.depNames});

  /// Yılda (sınav başına) beklenen soru.
  final double perExam;
  final String label;
  final String? group;

  /// true: çıkmış soru verisi (resmî değil). false: model payı.
  final bool compiled;

  /// 2026 → 2018 yıl yıl soru (konuya düşen pay). Veri yoksa null.
  final List<double>? years;

  /// data | moved (Maarif'te sınıfı değişti) | new (Maarif'le gelen) | none (sorulmadı/ayrı sınıflanmıyor) | model
  final String kind;
  final String? note;

  /// Bu konuyu bilmeyi gerektiren ünitelerin yıllık sorusu ve adları.
  final double dep;
  final String? depNames;

  /// Kaç sınavda bu konudan soru çıktı.
  int get hits => years == null ? 0 : years!.where((y) => y > 0.001).length;
}

/// assets/topic_weights.json: Maarif konularına eşlenmiş 2018–2026 çıkmış soru sayıları (tool/topic_weights.py).
class TopicWeights {
  TopicWeights(this.label, this.years, this.sources, this.topics);
  final String label;
  final List<int> years;
  final Map<String, String> sources;
  final Map<String, Map<String, dynamic>> topics;

  static TopicWeights? instance;

  factory TopicWeights.parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return TopicWeights(
      j['label'] as String,
      [for (final y in j['years'] as List) y as int],
      {for (final e in (j['sources'] as Map<String, dynamic>).entries) e.key: e.value as String},
      {for (final e in (j['topics'] as Map<String, dynamic>).entries) e.key: e.value as Map<String, dynamic>},
    );
  }

  TopicFreq? freqOf(String id) {
    final r = topics[id];
    if (r == null) return null;
    final q = (r['q'] as num).toDouble();
    final kind = r['k'] as String;
    final src = r['s'] as String?;
    return TopicFreq(
      q,
      src == null ? '$label: ayrı soru yok' : '$label · $src',
      null,
      true,
      years: [for (final y in r['y'] as List) (y as num).toDouble()],
      kind: kind,
      note: r['n'] as String?,
      dep: (r['d'] as num?)?.toDouble() ?? 0,
      depNames: r['dn'] as String?,
    );
  }
}

final Expando<Map<String, TopicFreq>> _freqCache = Expando();

/// Konunun YKS'de yılda beklenen soru sayısı ve kaynağı.
TopicFreq topicFreq(AppState s, Topic t) {
  final cache = _freqCache[s.curriculum] ??= _buildFreq(s);
  return cache[t.id] ?? TopicFreq(0, 'Veri yok', null, false);
}

Map<String, TopicFreq> _buildFreq(AppState s) {
  final data = YksData.instance;
  final out = <String, TopicFreq>{};
  final tw = TopicWeights.instance;
  if (tw != null) {
    for (final ex in s.curriculum.exams) {
      for (final sb in ex.subjects) {
        for (final t in sb.topics) {
          final f = tw.freqOf(t.id);
          if (f != null) out[t.id] = f;
        }
      }
    }
  }
  final bySubject = <String, List<Topic>>{};
  for (final ex in s.curriculum.exams) {
    for (final sb in ex.subjects) {
      bySubject[sb.id] = sb.topics.toList();
    }
  }
  final label = data?.freqLabel ?? 'Derleme';
  final exams = data?.freqExams ?? 9;
  for (final e in bySubject.entries) {
    final ids = {for (final t in e.value) t.id};
    var used = 0.0;
    for (final g in data?.groups ?? const <FreqGroup>[]) {
      if (g.subject != e.key) continue;
      final present = [for (final id in g.topics) if (ids.contains(id) && !out.containsKey(id)) id];
      if (present.isEmpty) continue;
      final per = g.total / exams;
      used += per;
      for (final id in present) {
        out[id] = TopicFreq(per / present.length, '$label · "${g.name}" yılda ~${per.toStringAsFixed(1)} soru', g.name, true);
      }
    }
    final rest = [for (final t in e.value) if (!out.containsKey(t.id)) t];
    if (rest.isEmpty) continue;
    final q = (yksQuestions[e.key] ?? 0).toDouble();
    final cover = e.key.startsWith('ayt') ? 0.5 : 0.85;
    final per = math.max(0.0, q - used) * cover / rest.length;
    for (final t in rest) {
      out[t.id] = TopicFreq(
        per,
        'Model varsayımı: derlemede ayrı adı geçmeyen konu, dersin kalan sorusundan eşit pay'
        '${e.key.startsWith('ayt') ? ' (AYT\'de payın yarısı henüz programa gelmeyen 12. sınıf konularına bırakıldı)' : ''}',
        null,
        false,
      );
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Konu kazancı
// ---------------------------------------------------------------------------

class TopicGain {
  TopicGain({
    required this.topic,
    required this.key,
    required this.freq,
    required this.p,
    required this.pNote,
    required this.c,
    required this.mean,
    required this.lo,
    required this.hi,
  });
  final Topic topic;
  final String key;
  final TopicFreq freq;
  final double p, c, mean, lo, hi;
  final String pNote;

  GainItem get item => GainItem(key, mean, lo, hi);
}

const learnK = 0.5, learnLo = 0.3, learnHi = 0.7;

TopicGain topicGain(AppState s, Topic t) {
  final sid = t.unit.subject.id;
  final kind = sid.startsWith('tyt') ? 'TYT' : 'AYT';
  final key = sectionKeyOfSubject(sid);
  final f = topicFreq(s, t);

  // Kendi soruların
  final st = s.statsOf(t.id);
  final ownN = st.questions;
  final ownMiss = math.max(0, st.questions - st.correct);

  // Denemeler: bu konudan kaçan / beklenen soru
  final exams = s.examsOf(kind);
  var missed = 0;
  for (final m in exams) {
    missed += m.missed[t.id] ?? 0;
  }
  final asked = math.max(missed.toDouble(), exams.length * f.perExam);

  // Ders ortalaması (önsel): son denemede dersin/bölümün hata oranı.
  var prior = 0.5;
  var wrongShare = 0.5;
  if (exams.isNotEmpty) {
    final last = (exams.toList()..sort((a, b) => a.date.compareTo(b.date))).last;
    final sub = last.sub[sid];
    final secKey = key.substring(4);
    final sec = last.scores[secKey];
    final total = sub?.total ?? (sec == null ? null : last.countOf(sectionsFor(kind, s.settings.field).firstWhere((x) => x.key == secKey, orElse: () => ExamSection(secKey, secKey, 1))));
    final sc = sub ?? sec;
    if (sc != null && total != null && total > 0) {
      prior = (1 - sc.correct / total).clamp(0.05, 0.98);
      final wb = total - sc.correct;
      if (wb > 0) wrongShare = (sc.wrong / wb).clamp(0.0, 1.0);
    }
  }
  const a = 3.0;
  final p = ((ownMiss + missed + a * prior) / (ownN + asked + a)).clamp(0.0, 1.0);
  final c = 1.25 * wrongShare + 1.0 * (1 - wrongShare);
  final base = f.perExam * p * c;
  final parts = <String>[
    if (ownN > 0) 'kendi sorularında $ownMiss/$ownN kaçtı',
    if (exams.isNotEmpty) '${exams.length} $kind denemesinde $missed soru kaçtı',
    'ders ortalaman %${(prior * 100).round()} hata',
  ];
  return TopicGain(
    topic: t,
    key: key,
    freq: f,
    p: p,
    pNote: parts.join(', '),
    c: c,
    mean: base * learnK,
    lo: base * learnLo,
    hi: base * learnHi,
  );
}

/// Bölüm başına toplam kazanç boş kalan neti geçmesin (aynı soru iki kez kazanılmaz).
List<GainItem> capGains(Map<String, double> nets, List<GainItem> gains) {
  final sum = <String, double>{};
  for (final g in gains) {
    sum[g.key] = (sum[g.key] ?? 0) + g.hi;
  }
  return [
    for (final g in gains)
      () {
        final room = math.max(0.0, (sectionMax[g.key] ?? 0) - (nets[g.key] ?? 0));
        final tot = sum[g.key]!;
        final f = tot <= room || tot == 0 ? 1.0 : room / tot;
        return GainItem(g.key, g.mean * f, g.lo * f, g.hi * f);
      }(),
  ];
}

Map<String, double> addGains(Map<String, double> nets, List<GainItem> gains) {
  final out = Map<String, double>.of(nets);
  for (final g in capGains(nets, gains)) {
    out[g.key] = (out[g.key] ?? 0) + g.mean;
  }
  return out;
}

// ---------------------------------------------------------------------------
// OBP
// ---------------------------------------------------------------------------

/// Kullanılacak OBP: girildiyse o; yoksa (null, not).
(double?, String) obpOf(AppState s) {
  final d = s.settings.diplomaEstimate;
  if (d == null) return (null, 'OBP girilmedi: sıralama OBP\'siz hesaplanırsa gerçekte olduğundan çok kötü görünür. Diploma notunu gir.');
  final obp = (d.$1 * 5).clamp(250, 500).toDouble();
  final k = s.settings.obpBroken ? '0,06 (kırık OBP)' : '0,12';
  return (
    obp,
    'Diploma ${d.$1.toStringAsFixed(1)}${d.$2 ? ' (tahmin)' : ''} → OBP ${obp.toStringAsFixed(0)} × $k = +${(obp * obpCoef(s.settings.obpBroken)).toStringAsFixed(1)} puan'
  );
}

/// OBP yoksa: o sıradaki yerleşenlerin medyan OBP'si (gerçek veri) varsayılır.
double obpOrBand(AppState s, TypeModel tm, Map<String, double> nets) {
  final (o, _) = obpOf(s);
  if (o != null) return o;
  final r = quickRank(tm, nets, 380).rank;
  return netsAtRank(tm, r).$2;
}

// ---------------------------------------------------------------------------
// Senaryolar
// ---------------------------------------------------------------------------

class Scenario {
  Scenario(this.code, this.title, this.range, this.nets, this.note, {this.gains = const []});
  final String code, title, note;
  final RankRange range;
  final Map<String, double> nets;
  final List<TopicGain> gains;
}

class SimResult {
  SimResult({
    required this.type,
    required this.model,
    required this.profile,
    required this.obp,
    required this.obpNote,
    required this.obpAssumed,
    required this.broken,
    required this.a,
    this.bDone,
    this.bPlan,
    this.c,
  });
  final String type;
  final TypeModel model;
  final NetProfile profile;
  final double obp;
  final String obpNote;
  final bool obpAssumed, broken;
  final Scenario a;
  final Scenario? bDone, bPlan, c;
}

/// Son denemesinden sonra bitirilip çalışılan konular (kazancı henüz denemede görünmedi).
List<Topic> completedSinceExam(AppState s, NetProfile p, {DateTime? now}) {
  final when = addDays(dayOf(now ?? DateTime.now()), 1);
  final out = <Topic>[];
  for (final t in s.curriculum.topicById.values) {
    if (s.statusOf(t.id) != TopicStatus.done) continue;
    final kind = t.unit.subject.id.startsWith('tyt') ? 'TYT' : 'AYT';
    final last = kind == 'TYT' ? p.lastTyt : p.lastAyt;
    if (last == null) continue;
    final st = studyBetween(s, t.id, addDays(dayOf(last.date), 1), when);
    if (st.minutes > 0 || st.questions > 0) out.add(t);
  }
  return out;
}

/// Planladıkların: denemelerde kaçıp henüz kapanmamış konular + bu haftanın konu hedefleri.
List<Topic> plannedTopics(AppState s, Set<String> exclude) {
  final ids = <String>{};
  for (final m in s.mockExams) {
    ids.addAll(m.missed.keys);
  }
  for (final g in s.thisWeek?.goals ?? const <WeekGoal>[]) {
    if (g.topicId != null) ids.add(g.topicId!);
  }
  return [
    for (final id in ids)
      if (!exclude.contains(id) && s.curriculum.topicById[id] != null && s.statusOf(id) != TopicStatus.done) s.curriculum.topicById[id]!,
  ];
}

SimResult? simulate(AppState s, {DateTime? now, int draws = 1200}) {
  final tm = modelOf(s);
  if (tm == null || s.mockExams.isEmpty) return null;
  final p = netProfile(s);
  final (o, oNote) = obpOf(s);
  final broken = s.settings.obpBroken;
  final obp = o ?? obpOrBand(s, tm, p.nets);
  final assumed = o == null;
  final note = assumed ? 'OBP girmedin: o sıradaki yerleşenlerin medyan OBP\'si (${obp.toStringAsFixed(0)}) varsayıldı. Kendi notunu gir.' : oNote;

  RankRange run(Map<String, double> nets, List<GainItem> g) =>
      simulateRank(tm, nets, obp: obp, broken: broken, sigmaTyt: p.sigmaTyt, sigmaAyt: p.sigmaAyt, gains: capGains(nets, g), draws: draws);

  final a = Scenario('A', 'Şu anki netlerinle', run(p.nets, const []), p.nets, p.notes.join(' · '));

  final done = [for (final t in completedSinceExam(s, p, now: now)) topicGain(s, t)];
  final bDone = done.isEmpty
      ? null
      : Scenario('B', 'Tamamladığın konularla', run(p.nets, [for (final g in done) g.item]), addGains(p.nets, [for (final g in done) g.item]),
          'Son denemenden sonra bitirdiğin ${done.length} konu', gains: done);

  final plan = [for (final t in plannedTopics(s, {for (final g in done) g.topic.id})) topicGain(s, t)];
  final all = [...done, ...plan];
  final bPlan = plan.isEmpty
      ? null
      : Scenario('B+', 'Planladıkların da bitince', run(p.nets, [for (final g in all) g.item]), addGains(p.nets, [for (final g in all) g.item]),
          '${plan.length} açık eksik / bu haftanın konuları da kapanınca', gains: plan);

  Scenario? c;
  final tn = s.settings.targetNets;
  if (tn.isNotEmpty) {
    final nets = {for (final k in tm.keys) k: tn[k] ?? p.nets[k] ?? 0};
    c = Scenario('C', 'Hedef netlerinle', run(nets, const []), nets, 'Kendi girdiğin hedef netler');
  } else if (s.settings.goal case final g?) {
    final (nets, bandObp, _) = netsAtRank(tm, g.rank);
    c = Scenario('C', 'Hedef netlerinle', run(nets, const []), nets,
        '"${g.program}" hedefin (${fmtRank(g.rank)}. sıra): o sıraya yerleşen son adayların gerçek medyan netleri (OBP\'leri ~${bandObp.toStringAsFixed(0)})');
  }
  return SimResult(type: rankType(s), model: tm, profile: p, obp: obp, obpNote: note, obpAssumed: assumed, broken: broken, a: a, bDone: bDone, bPlan: bPlan, c: c);
}

/// Denemenin tam sınav ölçeğindeki toplam neti (geri uyum için).
double fullNetOf(AppState s, MockExam m) => examSectionNets(s, m).values.fold(0.0, (a, b) => a + b);
