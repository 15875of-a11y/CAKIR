// Yol haritası: tüm denemelerden "şimdi neredesin, eksikler kapanınca nereye gelirsin",
// konu konu sıra, takvim ve kapattıkların. Deneme girdikçe ve konu bitirdikçe kendiliğinden güncellenir.
import 'dart:math' as math;

import 'exam_analysis.dart';
import 'goal.dart';
import 'models.dart';
import 'rank_model.dart';
import 'rank_sim.dart';
import 'state.dart';
import 'util.dart';

class RoadGap {
  RoadGap(this.topic, this.count, this.exams, this.lastMissed, this.hours, this.gain, this.closed, this.info);
  final Topic topic;

  /// Kazancın nereden geldiği: soru sıklığı (kaynağıyla), hata oranın, öğrenme katsayısı.
  final TopicGain info;

  /// Denemelerde toplam kaçan soru ve kaç denemede kaçtığı.
  final int count, exams;
  final DateTime lastMissed;
  final double hours;

  /// Gerçek YKS'de beklenen net kazancı.
  final double gain;

  /// Son kaçtığı denemeden sonra çalışılıp bitirildi.
  final bool closed;
  bool get isTyt => topic.subject.id.startsWith('tyt');
}

class RoadStep {
  RoadStep(this.gap, this.hours, this.gain, this.rank, this.score, this.finish);
  final RoadGap gap;

  /// Bu adıma kadar (dahil) toplam süre ve YKS'de net.
  final double hours, gain;
  final int rank;
  final double score;

  /// Günde ayrılan süreyle bu adımın biteceği gün.
  final DateTime finish;
}

class RoadPoint {
  RoadPoint(this.exam, this.rank, this.score, this.tyt, this.ayt);
  final MockExam exam;
  final int rank;
  final double score, tyt, ayt;
}

class Roadmap {
  Roadmap({
    required this.type,
    required this.tytNow,
    required this.aytNow,
    required this.now,
    required this.banked,
    required this.withBanked,
    required this.tytAfter,
    required this.aytAfter,
    required this.after,
    required this.steps,
    required this.closed,
    required this.history,
    required this.focusMinutes,
    required this.notes,
    this.goal,
    this.goalNets,
    this.obp = 0,
    this.obpAssumed = true,
  });
  final String type;

  /// Hesapta kullanılan OBP ve tahmin mi (girilmediyse o sıradakilerin medyanı).
  final double obp;
  final bool obpAssumed;
  final double tytNow, aytNow, tytAfter, aytAfter;
  final ({int rank, double score}) now, after;

  /// Kapattığın konuların beklenen net kazancı ve onunla sıralama (sonraki denemede görünmeli).
  final double banked;
  final ({int rank, double score}) withBanked;
  final List<RoadStep> steps;
  final List<RoadGap> closed;
  final List<RoadPoint> history;
  final int focusMinutes;
  final List<String> notes;
  final Goal? goal;
  final ({double tyt, double ayt})? goalNets;

  double get openHours => steps.isEmpty ? 0 : steps.last.hours;
  DateTime? get finish => steps.isEmpty ? null : steps.last.finish;

  /// Hedefe eksikler kapandıktan sonra da kalan net.
  ({double tyt, double ayt})? get goalNeed {
    final g = goalNets;
    if (g == null) return null;
    return (tyt: math.max(0, g.tyt - tytAfter).toDouble(), ayt: math.max(0, g.ayt - aytAfter).toDouble());
  }

  /// Hedef sıralamaya hangi adımda girildiği (yoksa null).
  int? get goalStep {
    final g = goal;
    if (g == null) return null;
    if (now.rank <= g.rank) return 0;
    for (var i = 0; i < steps.length; i++) {
      if (steps[i].rank <= g.rank) return i + 1;
    }
    return null;
  }
}

Roadmap? roadmap(AppState s, {DateTime? now}) {
  final exams = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  final tm = modelOf(s);
  if (exams.isEmpty || tm == null) return null;
  final when = now ?? DateTime.now();
  final type = rankType(s);
  final broken = s.settings.obpBroken;

  final cur = netProfile(s);
  final obp = obpOrBand(s, tm, cur.nets);
  ({int rank, double score}) rankOf(Map<String, double> n) => quickRank(tm, n, obp, broken: broken);

  final history = <RoadPoint>[];
  for (var i = 0; i < exams.length; i++) {
    final n = netProfile(s, upto: i);
    final r = rankOf(n.nets);
    history.add(RoadPoint(exams[i], r.rank, r.score, n.tyt, n.ayt));
  }

  // Tüm denemelerde kaçan konular.
  final count = <String, int>{}, seen = <String, int>{}, last = <String, DateTime>{};
  for (final m in exams) {
    for (final e in m.missed.entries) {
      count[e.key] = (count[e.key] ?? 0) + e.value;
      seen[e.key] = (seen[e.key] ?? 0) + 1;
      last[e.key] = m.date;
    }
  }
  final gaps = <RoadGap>[];
  for (final id in count.keys) {
    final t = s.curriculum.topicById[id];
    if (t == null) continue;
    // Kazanç yalnızca netlerin alındığı son denemeden SONRA kapandıysa "kazanılmış" sayılır;
    // daha önce kapandıysa zaten o denemenin netinde var (iki kez sayılmaz).
    final kindExam = t.subject.id.startsWith('tyt') ? cur.lastTyt : cur.lastAyt;
    var from = dayOf(last[id]!);
    if (kindExam != null && kindExam.date.isAfter(from)) from = dayOf(kindExam.date);
    final since = studyBetween(s, id, addDays(from, 1), addDays(dayOf(when), 1));
    final closed = s.statusOf(id) == TopicStatus.done && (since.minutes > 0 || since.questions > 0);
    final g = topicGain(s, t);
    gaps.add(RoadGap(t, count[id]!, seen[id]!, last[id]!, hoursToClose(s, t), g.mean, closed, g));
  }
  final closed = [
    for (final g in gaps)
      if (g.closed) g,
  ]..sort((a, b) => b.gain.compareTo(a.gain));
  final open =
      [
          for (final g in gaps)
            if (!g.closed) g,
        ]
        // Önce birden çok denemede kaçanlar biraz öne, sonra saat başına en çok net.
        ..sort((a, b) => (b.gain * (b.exams > 1 ? 1.25 : 1) / b.hours).compareTo(a.gain * (a.exams > 1 ? 1.25 : 1) / a.hours));

  final bankedItems = [for (final g in closed) g.info.item];
  final nets0 = addGains(cur.nets, bankedItems);
  final banked = closed.fold(0.0, (a, g) => a + g.gain);

  final focus = math.max(30, (s.settings.dailyMinutes * gapShare).round());
  final steps = <RoadStep>[];
  final items = <GainItem>[];
  var h = 0.0;
  for (final g in open) {
    h += g.hours;
    items.add(g.info.item);
    final n = addGains(cur.nets, [...bankedItems, ...items]);
    final r = rankOf(n);
    final days = math.max(1, (h * 60 / focus).ceil());
    final tot = n.values.fold(0.0, (a, b) => a + b) - cur.nets.values.fold(0.0, (a, b) => a + b);
    steps.add(RoadStep(g, h, tot, r.rank, r.score, addDays(dayOf(when), days - 1)));
  }
  final after = addGains(cur.nets, [...bankedItems, ...items]);
  double sum(Map<String, double> n, bool tyt) => n.entries.where((e) => e.key.startsWith('tyt') == tyt).fold(0.0, (a, e) => a + e.value);

  final goal = s.settings.goal;
  final gn = goal == null ? null : netsForRank(goal.type, goal.rank);
  return Roadmap(
    type: type,
    tytNow: cur.tyt,
    aytNow: cur.ayt,
    now: rankOf(cur.nets),
    banked: banked,
    withBanked: rankOf(nets0),
    tytAfter: sum(after, true),
    aytAfter: sum(after, false),
    after: rankOf(after),
    steps: steps,
    closed: closed,
    history: history,
    focusMinutes: focus,
    notes: cur.notes,
    goal: goal,
    goalNets: gn == null ? null : (tyt: gn.tyt.toDouble(), ayt: gn.ayt.toDouble()),
    obp: obp,
    obpAssumed: obpOf(s).$1 == null,
  );
}

/// Gemini / NotebookLM için hazır istek: açık eksik konular için YouTube anlatım videosu.
String videoPrompt(AppState s, Roadmap r, {int limit = 20}) {
  final b = StringBuffer()
    ..writeln('YKS\'ye hazırlanan 11. sınıf öğrencisiyim. Aşağıdaki her konu için YouTube\'da Türkçe, güncel (Maarif müfredatı) '
        've kısa-öz bir KONU ANLATIMI videosu seç. Mümkünse 15–45 dakikalık, çok izlenen kanallardan olsun '
        '(ör. Rehber Matematik, Tonguç, Benim Hocam, Hocalara Geldik, Kimya Adası, Fizik Ailesi).')
    ..writeln('Videoyu gerçekten aç ve linkin çalıştığından, süresinin doğru olduğundan emin ol. Uydurma link yazma; bulamazsan o satırı yazma.')
    ..writeln()
    ..writeln('Cevabını SADECE şu biçimde ver, başka hiçbir şey yazma:')
    ..writeln('#ÇAKIR-VİDEO')
    ..writeln('konu-kodu | video linki | süre (dakika, sadece sayı) | kanal – video adı')
    ..writeln()
    ..writeln('Konular (konu-kodu: konu adı, ders):');
  for (final st in r.steps.take(limit)) {
    final t = st.gap.topic;
    b.writeln('${t.id}: ${t.name}, ${t.subject.id.startsWith('tyt') ? 'TYT' : 'AYT'} ${t.subject.name}');
  }
  return b.toString();
}

/// "#ÇAKIR-VİDEO" metnini okuyup konulara video sabitler. Kaç konuya eklendiğini döner.
int importVideos(AppState s, String text) {
  var n = 0;
  for (final raw in text.split('\n')) {
    final parts = raw.split('|').map((x) => x.trim()).toList();
    if (parts.length < 2) continue;
    final id = s.curriculum.resolveTopicId(parts[0].replaceAll(RegExp(r'^[-*•\d.)\s]+'), ''));
    final url = RegExp(r'https?://\S+').firstMatch(parts[1])?.group(0);
    if (id == null || url == null) continue;
    final mins = parts.length > 2 ? int.tryParse(RegExp(r'\d+').firstMatch(parts[2])?.group(0) ?? '') : null;
    s.setTopicVideo(id, url, title: parts.length > 3 ? parts.sublist(3).join(' | ') : '', minutes: mins);
    n++;
  }
  return n;
}
