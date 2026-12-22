// Yol haritası: tüm denemelerden "şimdi neredesin, eksikler kapanınca nereye gelirsin",
// konu konu sıra, takvim ve kapattıkların. Deneme girdikçe ve konu bitirdikçe kendiliğinden güncellenir.
import 'dart:math' as math;

import 'exam_analysis.dart';
import 'goal.dart';
import 'models.dart';
import 'state.dart';
import 'util.dart';

class RoadGap {
  RoadGap(this.topic, this.count, this.exams, this.lastMissed, this.hours, this.gain, this.closed);
  final Topic topic;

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
  });
  final String type;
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

/// Denemenin tam sınava oranlanmış neti.
double _fullNet(AppState s, MockExam m, Map<String, int> fullOf) {
  final asked = analyzeExam(s, m).total;
  return asked == 0 ? 0 : m.net * fullOf[m.kind]! / asked;
}

Roadmap? roadmap(AppState s, {DateTime? now}) {
  final exams = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  if (exams.isEmpty) return null;
  final when = now ?? DateTime.now();
  final field = s.settings.field;
  final type = field == 'TYT' ? 'SAY' : field;
  final fullOf = <String, int>{
    for (final k in ['TYT', 'AYT']) k: sectionsFor(k, field).fold<int>(0, (x, sec) => x + sec.count),
  };
  double cap(double v, String k) => v.clamp(0, fullOf[k]!.toDouble()).toDouble();

  // Bir ana kadar son TYT ve son AYT: yoksa diğerinin başarı oranı.
  ({double tyt, double ayt, List<String> notes}) netsAt(int upto) {
    MockExam? t, a;
    for (var i = 0; i <= upto; i++) {
      if (exams[i].kind == 'TYT') t = exams[i];
      if (exams[i].kind == 'AYT') a = exams[i];
    }
    final notes = <String>[];
    double? tyt = t == null ? null : _fullNet(s, t, fullOf), ayt = a == null ? null : _fullNet(s, a, fullOf);
    if (tyt == null && ayt != null) {
      tyt = ayt / fullOf['AYT']! * fullOf['TYT']!;
      notes.add('TYT denemen olmadığı için TYT\'yi AYT\'deki başarı oranınla yaptığın varsayıldı');
    }
    if (ayt == null && tyt != null) {
      ayt = tyt / fullOf['TYT']! * fullOf['AYT']!;
      notes.add('AYT denemen olmadığı için AYT\'yi TYT\'deki başarı oranınla yaptığın varsayıldı');
    }
    if (t != null) notes.add('TYT: ${fmtDateShort(t.date)} denemen');
    if (a != null) notes.add('AYT: ${fmtDateShort(a.date)} denemen');
    return (tyt: cap(tyt ?? 0, 'TYT'), ayt: cap(ayt ?? 0, 'AYT'), notes: notes);
  }

  final history = <RoadPoint>[];
  for (var i = 0; i < exams.length; i++) {
    final n = netsAt(i);
    final r = rankForNets(type, n.tyt, n.ayt);
    history.add(RoadPoint(exams[i], r.rank, r.score, n.tyt, n.ayt));
  }
  final cur = netsAt(exams.length - 1);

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
    final since = studyBetween(s, id, dayOf(last[id]!), addDays(dayOf(when), 1));
    final closed = s.statusOf(id) == TopicStatus.done && (since.minutes > 0 || since.questions > 0);
    final g = yksGainOf(s, GapTopic(t, count[id]!, 0, false));
    gaps.add(RoadGap(t, count[id]!, seen[id]!, last[id]!, hoursToClose(s, t), g, closed));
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

  var bT = 0.0, bA = 0.0;
  for (final g in closed) {
    if (g.isTyt) {
      bT += g.gain;
    } else {
      bA += g.gain;
    }
  }
  final tyt0 = cap(cur.tyt + bT, 'TYT'), ayt0 = cap(cur.ayt + bA, 'AYT');

  final focus = math.max(30, (s.settings.dailyMinutes * gapShare).round());
  final steps = <RoadStep>[];
  var h = 0.0, gT = 0.0, gA = 0.0;
  for (final g in open) {
    h += g.hours;
    if (g.isTyt) {
      gT += g.gain;
    } else {
      gA += g.gain;
    }
    final r = rankForNets(type, cap(tyt0 + gT, 'TYT'), cap(ayt0 + gA, 'AYT'));
    final days = math.max(1, (h * 60 / focus).ceil());
    steps.add(RoadStep(g, h, bT + bA + gT + gA, r.rank, r.score, addDays(dayOf(when), days - 1)));
  }
  final tytAfter = cap(tyt0 + gT, 'TYT'), aytAfter = cap(ayt0 + gA, 'AYT');

  final goal = s.settings.goal;
  final gn = goal == null ? null : netsForRank(goal.type, goal.rank);
  return Roadmap(
    type: type,
    tytNow: cur.tyt,
    aytNow: cur.ayt,
    now: rankForNets(type, cur.tyt, cur.ayt),
    banked: bT + bA,
    withBanked: rankForNets(type, tyt0, ayt0),
    tytAfter: tytAfter,
    aytAfter: aytAfter,
    after: rankForNets(type, tytAfter, aytAfter),
    steps: steps,
    closed: closed,
    history: history,
    focusMinutes: focus,
    notes: cur.notes,
    goal: goal,
    goalNets: gn == null ? null : (tyt: gn.tyt.toDouble(), ayt: gn.ayt.toDouble()),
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
