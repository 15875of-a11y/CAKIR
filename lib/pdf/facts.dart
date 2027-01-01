// Analiz PDF'inin hesapları: buildLifetime toplamlarının üstüne sayfaların ihtiyacı olan dökümler
// (günlerin dağılımı, seri aralığı, ders–hafta, konu sınıfları, öncelik, 7 günlük taslak). Hepsi kayıtlardan.
import 'dart:math' as math;

import '../gamify.dart';
import '../lifetime.dart';
import '../mistakes.dart';
import '../models.dart';
import '../projections.dart';
import '../rank_sim.dart';
import '../screens/day_journal.dart' show logTimeline;
import '../state.dart';
import '../util.dart';
import '../week.dart';

/// Ders bölümü sayfasının verisi.
class SubFacts {
  SubFacts(this.ls, this.subject);
  final LifeSubject ls;
  final Subject? subject;

  /// Son haftaların dakikası (rapordaki haftalarla aynı sıra).
  List<int> weeks = const [];
  final LifeAgg now28 = LifeAgg(), prev28 = LifeAgg();
  List<LifeTopic> topics = const [];
  SubjectBudget? budget;
  int done = 0, studying = 0, topicCount = 0;
  int rank = 0;

  String get id => ls.id ?? 'karisik';
  String get name => ls.name;
  String get short => subject?.name ?? ls.name;
  LifeAgg get a => ls.a;

  /// Sonucu girilmiş en az [n] sorusu olan konular, doğruluğa göre artan.
  List<LifeTopic> graded(int n) => [for (final t in topics) if (t.a.gq >= n) t]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
  int daysSince(DateTime now) => ls.last == null ? 0 : daysBetween(ls.last!, dayOf(now));
}

/// Öncelikli konu: neden, ne yapmalı.
class Priority {
  Priority(this.topic, this.life, this.score, this.freq);
  final Topic topic;
  final LifeTopic life;
  final double score;
  final TopicFreq freq;
  double? get acc => life.a.acc;
}

/// 7 günlük taslağın bir günü.
class DraftDay {
  DraftDay(this.date, this.minutes);
  final DateTime date;
  final int minutes;
  final List<DraftTask> tasks = [];
}

class DraftTask {
  DraftTask(this.title, this.detail, this.minutes, {this.subjectId});

  /// Konu (ya da iş) ve ders + ne yapılacağı.
  final String title, detail;
  final int minutes;
  final String? subjectId;
}

/// Taslakta bir ders ve önündeki konular.
class _Lane {
  _Lane(this.id, this.name, this.topics);
  final String id, name;
  final List<Topic> topics;
}

/// Beş gösterge: hepsi kayıtlardan çıkan oran (0–1).
class Gauge {
  Gauge(this.name, this.v, this.note, this.dest);
  final String name, note, dest;
  final double v;
}

/// Denemedeki bir bölümün sıradaki küçük hedefi.
class NextNet {
  NextNet(this.name, this.last, this.goal, this.count);
  final String name;
  final double last, goal;
  final int count;
}

class Facts {
  Facts(this.s, this.now) : r = buildLifetime(s, now: now), mk = buildMistakes(s, now: now), game = buildGame(s) {
    if (!r.isEmpty) _compute();
  }

  final AppState s;
  final DateTime now;
  final LifetimeReport r;
  final MistakeReport mk;
  final GameReport game;

  late final DateTime t0 = dayOf(now);
  int get span => r.spanDays;
  int get target => s.hourTargets.target;
  int get minTarget => s.hourTargets.min;
  int get weekTarget => target * 7;

  /// Günlerin dağılımı: hedefi tuttu, asgariyi tuttu, altında, hiç yok (bugün hariç).
  int dTarget = 0, dMin = 0, dSome = 0, dZero = 0;

  DateTime? streakFrom, streakTo;
  int longestGap = 0;
  DateTime? gapFrom, gapTo;

  /// En uzun tek oturum.
  StudyLog? longest;
  int sessions = 0, avgSession = 0;

  /// Biten haftaların en iyisi (sırası) ve son 4 biten haftanın ortalaması (dk).
  int bestWeek = -1;
  int avgWeek = 0, avgWeekQ = 0, avgWeeksN = 0;

  /// Son 28 gün / önceki 28 gün (kısa geçmişte 14 ya da 7).
  int win = 0;
  late LifeAgg w1, w0;
  int active1 = 0, active0 = 0;

  final List<SubFacts> subs = [];
  final List<Priority> priorities = [];

  /// Emek–sonuç haritası: süre ortancası (dk) ve doğruluk eşiği.
  int midMinutes = 0;
  static const goodAcc = .70;
  List<LifeTopic> solid = [], easy = [], method = [], first = [];

  /// Doğruluğu düşük (en az 15 soru, %60'ın altı) ve uzun süredir bakılmamış konular.
  List<LifeTopic> weak = [], stale = [];

  /// Günün dilimlerine göre doğruluk: sabah (05–12), öğle (12–17), akşam (17–21), gece (21–05).
  final List<LifeAgg> slots = List.generate(4, (_) => LifeAgg());
  StudyBudget? budget;

  /// Haftanın ritmi: gün (0 Pzt) × saat, o günden başına ortalama dakika.
  final List<List<double>> rhythm = List.generate(7, (_) => List.filled(24, 0));
  final List<Gauge> gauges = [];

  /// Aynı derste aynı adı taşıyan konular ünitesiyle birlikte yazılır.
  late final Map<String, String> _labels = () {
    final n = <String, int>{};
    String key(Topic t) => '${t.subject.id}|${t.name}';
    for (final t in s.curriculum.topicById.values) {
      n[key(t)] = (n[key(t)] ?? 0) + 1;
    }
    return {for (final t in s.curriculum.topicById.values) if (n[key(t)]! > 1) t.id: '${t.name} (${t.unit.name})'};
  }();
  String label(LifeTopic t) => _labels[t.id] ?? t.name;
  String labelOf(Topic t) => _labels[t.id] ?? t.name;
  /// Yanlış kaydının adı; denemede "TYT • TYT 6" → "TYT 6", "AYT • Mart" → "AYT · Mart".
  String itemLabel(MistakeItem x) {
    if (!x.isExam) return _labels[x.log?.topicId ?? ''] ?? x.title;
    final p = x.title.split(' • ');
    if (p.length < 2) return x.title;
    final rest = p.sublist(1).join(' · ').trim();
    return rest.isEmpty ? '${p.first} denemesi' : (rest.toUpperCase().startsWith(p.first.toUpperCase()) ? rest : '${p.first} · $rest');
  }

  double? get acc => r.total.acc;
  List<MockExam> exams(String kind) => [for (final m in r.exams) if (m.kind == kind) m];

  (int, int)? get peak => r.peakHours;

  /// Haftanın günlerine göre ortalama dakika.
  late final List<double> dayAvg = [for (var i = 0; i < 7; i++) r.weekdayCount[i] == 0 ? 0.0 : r.weekdayMinutes[i] / r.weekdayCount[i]];
  int get bestWd => _arg((i) => dayAvg[i]);
  int get worstWd => _arg((i) => r.weekdayCount[i] == 0 ? -1e9 : -dayAvg[i]);
  int _arg(double Function(int) f) {
    var b = 0;
    for (var i = 1; i < 7; i++) {
      if (f(i) > f(b)) b = i;
    }
    return b;
  }

  void _compute() {
    // günler
    DateTime? runFrom, last;
    var run = 0, best = 0;
    for (var d = r.first!; !d.isAfter(t0); d = addDays(d, 1)) {
      final a = r.byDay[d];
      final m = a?.minutes ?? 0;
      final act = a != null && (a.minutes > 0 || a.questions > 0);
      if (!sameDay(d, t0)) {
        if (m >= s.targetFor(d)) {
          dTarget++;
        } else if (minTarget > 0 && m >= minTarget) {
          dMin++;
        } else if (act) {
          dSome++;
        } else {
          dZero++;
        }
      }
      if (act) {
        if (last != null) {
          final g = daysBetween(last, d) - 1;
          if (g > longestGap) {
            longestGap = g;
            gapFrom = addDays(last, 1);
            gapTo = addDays(d, -1);
          }
        }
        last = d;
        if (run == 0) runFrom = d;
        run++;
        if (run > best) {
          best = run;
          streakFrom = runFrom;
          streakTo = d;
        }
      } else if (!sameDay(d, t0)) {
        run = 0;
      }
    }

    // oturumlar: arka arkaya kaydedilen bölümler tek oturum sayılır
    final perDay = <DateTime, List<StudyLog>>{};
    for (final l in s.logs) {
      if (dayOf(l.date).isAfter(t0)) continue;
      perDay.putIfAbsent(dayOf(l.date), () => []).add(l);
      if (longest == null || l.minutes > longest!.minutes) longest = l;
    }
    var sm = 0;
    for (final ls in perDay.values) {
      DateTime? prevEnd;
      for (final (l, a, b) in logTimeline(ls)) {
        if (l.minutes > 0) {
          if (prevEnd == null || a.difference(prevEnd).inMinutes.abs() > 3) sessions++;
          sm += l.minutes;
          prevEnd = b;
          // Saatlere böl; gün, saatin kendi günüdür.
          for (var t = a; t.isBefore(b);) {
            final cut = DateTime(t.year, t.month, t.day, t.hour + 1);
            final e = cut.isBefore(b) ? cut : b;
            rhythm[t.weekday - 1][t.hour] += e.difference(t).inSeconds / 60;
            t = e;
          }
        }
        if (l.correct + l.wrong > 0) {
          final h = b.subtract(const Duration(minutes: 1)).hour;
          slots[h >= 5 && h < 12 ? 0 : (h >= 12 && h < 17 ? 1 : (h >= 17 && h < 21 ? 2 : 3))].add(l);
        }
      }
    }
    avgSession = sessions == 0 ? 0 : (sm / sessions).round();
    for (var d = 0; d < 7; d++) {
      for (var h = 0; h < 24; h++) {
        rhythm[d][h] /= math.max(1, r.weekdayCount[d]);
      }
    }

    // haftalar
    final past = r.weeks.length - 1;
    for (var i = 0; i < r.weeks.length; i++) {
      if (bestWeek < 0 || r.weeks[i].a.minutes > r.weeks[bestWeek].a.minutes) bestWeek = i;
    }
    // İlk hafta yarım olabilir: tam geçen son 4 hafta.
    final full = [for (var i = 0; i < past; i++) if (!r.weeks[i].start.isBefore(r.first!)) r.weeks[i]];
    final lastFull = full.length > 4 ? full.sublist(full.length - 4) : full;
    avgWeeksN = lastFull.length;
    if (lastFull.isNotEmpty) {
      avgWeek = (lastFull.fold(0, (a, w) => a + w.a.minutes) / lastFull.length).round();
      avgWeekQ = (lastFull.fold(0, (a, w) => a + w.a.questions) / lastFull.length).round();
    } else {
      avgWeek = (r.total.minutes / math.max(1, span) * 7).round();
      avgWeekQ = (r.total.questions / math.max(1, span) * 7).round();
    }

    final qGoal = s.settings.weeklyQuestions;
    gauges
      ..add(Gauge('Düzen', r.activeDays / math.max(1, span), 'çalışılan gün', 'zaman'))
      ..add(Gauge('Süre', avgWeek / math.max(1, weekTarget), 'haftalık hedefe göre', 'zaman'));
    if (qGoal > 0 && r.total.questions > 0) gauges.add(Gauge('Soru', avgWeekQ / qGoal, 'haftalık hedefe göre', 'soru'));
    if (r.total.acc != null && r.total.gq >= 20) gauges.add(Gauge('İsabet', r.total.acc!, 'doğru / sonuçlu soru', 'soru'));
    if (mk.todo > 0) gauges.add(Gauge('Geri dönüş', mk.done / mk.todo, 'kontrol edilen yanlış', 'yanlis'));

    // İki dönem de baştan sona kayıtlı olmalı; yoksa kıyas haksız olur.
    win = span >= 56 ? 28 : (span >= 28 ? 14 : (span >= 14 ? 7 : 0));
    final (a, b) = r.window(win == 0 ? 7 : win);
    w1 = a;
    w0 = b;
    final ww = win == 0 ? 7 : win;
    for (var i = 0; i < 2 * ww; i++) {
      final x = r.byDay[addDays(t0, -i)];
      if (x == null || (x.minutes <= 0 && x.questions <= 0)) continue;
      i < ww ? active1++ : active0++;
    }

    // dersler
    try {
      budget = studyBudget(s);
    } catch (_) {
      budget = null;
    }
    final wi = {for (var i = 0; i < r.weeks.length; i++) r.weeks[i].start: i};
    final map = <String?, SubFacts>{};
    for (final ls in r.subjects) {
      final sf = SubFacts(ls, ls.id == null ? null : s.curriculum.subjectById[ls.id])
        ..weeks = List.filled(r.weeks.length, 0)
        ..budget = budget?.subjects.where((x) => x.subject.id == ls.id).firstOrNull;
      final sb = sf.subject;
      if (sb != null) {
        sf.topicCount = sb.topicCount;
        for (final t in sb.topics) {
          final st = s.statusOf(t.id);
          if (st == TopicStatus.done) sf.done++;
          if (st == TopicStatus.studying) sf.studying++;
        }
      }
      map[ls.id] = sf;
      subs.add(sf);
    }
    for (var i = 0; i < subs.length; i++) {
      subs[i].rank = i + 1;
    }
    for (final l in s.logs) {
      final d = dayOf(l.date);
      if (d.isAfter(t0)) continue;
      final sid = l.subjectId ?? s.curriculum.topicById[l.topicId]?.subject.id;
      final sf = map[sid];
      if (sf == null) continue;
      final w = wi[planWeekStart(s, d)];
      if (w != null) sf.weeks[w] += math.max(0, l.minutes);
      final back = daysBetween(d, t0);
      if (back < 28) {
        sf.now28.add(l);
      } else if (back < 56) {
        sf.prev28.add(l);
      }
    }
    for (final sf in subs) {
      sf.topics = [
        for (final t in r.topics)
          if (sf.ls.topics.contains(t.id)) t,
      ];
    }

    // konular
    final g = [for (final t in r.topics) if (t.a.gq >= 10) t];
    final ms = [for (final t in g) t.a.minutes]..sort();
    midMinutes = ms.isEmpty ? 0 : ms[ms.length ~/ 2];
    for (final t in g) {
      final hi = t.a.acc! >= goodAcc, much = t.a.minutes >= midMinutes;
      (hi ? (much ? solid : easy) : (much ? method : first)).add(t);
    }
    solid.sort((a, b) => b.a.acc!.compareTo(a.a.acc!));
    easy.sort((a, b) => b.a.acc!.compareTo(a.a.acc!));
    method.sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
    first.sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
    weak = [for (final t in r.topics) if (t.a.gq >= 15 && t.a.acc! < .6) t]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
    stale = [for (final t in r.topics) if (t.last != null && daysBetween(t.last!, t0) >= 21 && t.a.minutes >= 30) t]
      ..sort((a, b) => b.a.minutes.compareTo(a.a.minutes));

    for (final t in r.topics) {
      final tp = s.curriculum.topicById[t.id];
      if (tp == null || t.a.gq < 10 || t.a.acc! >= .75) continue;
      final f = topicFreq(s, tp);
      // Kaçan soru oranı × YKS ağırlığı; ağırlığı bilinmeyen konuya küçük pay.
      final w = math.max(.35, f.perExam + math.min(3.0, f.dep) * .25);
      final sure = (t.a.gq / (t.a.gq + 12)).toDouble();
      priorities.add(Priority(tp, t, (1 - t.a.acc!) * w * sure, f));
    }
    priorities.sort((a, b) => b.score.compareTo(a.score));
  }

  // -------------------------------------------------------------------------
  // 7 günlük taslak
  // -------------------------------------------------------------------------

  /// Yarından başlayan 7 gün: zayıf konular, yanlış kontrolü, geride kalan dersler, tekrar, deneme.
  /// Aynı konu haftada en çok iki kez ve en az üç gün arayla gelir.
  List<DraftDay> draft() {
    final out = <DraftDay>[];
    if (r.isEmpty) return out;
    // Gerçekçi süre: o günün hedefi, ama alışkanlığının en çok 1,35 katı.
    final cap = math.max(90, (r.avgActive * 1.35).round());
    final lanes = _lanes();
    final pend = [...mk.pending];
    final dusty = [...stale];
    final used = <String, int>{}, lastDay = <String, int>{};
    bool free(String id, int day) => (used[id] ?? 0) < 2 && day - (lastDay[id] ?? -9) >= 3;
    var bi = 0, pi = 0, di = 0;
    for (var i = 1; i <= 7; i++) {
      final d = addDays(t0, i);
      final m = (math.min(s.targetFor(d), cap) / 10).round() * 10;
      final day = DraftDay(d, m);
      var left = m;
      void put(String t, String what, int mm, {String? sub, String? key}) {
        if (left < 20) return;
        final x = math.min(mm, left);
        day.tasks.add(DraftTask(t, what, x, subjectId: sub));
        left -= x;
        if (key == null) return;
        used[key] = (used[key] ?? 0) + 1;
        lastDay[key] = i;
      }

      // Denemesi olan, pazar günü bir deneme
      if (d.weekday == DateTime.sunday && r.exams.isNotEmpty) {
        final k = r.exams.last.kind == 'TYT' && exams('AYT').isNotEmpty ? 'AYT' : 'TYT';
        day.tasks.add(DraftTask('$k denemesi', 'gerçek saatinde, süre tutarak', k == 'TYT' ? 165 : 180));
        day.tasks.add(DraftTask('Deneme yanlışları', 'aynı gün bak, nedenini yaz', 30));
        left = math.max(0, left - 195);
      }
      if (day.tasks.isEmpty) {
        final p = priorities.where((p) => !used.containsKey(p.topic.id)).firstOrNull ?? priorities.where((p) => free(p.topic.id, i)).firstOrNull;
        if (p != null) {
          final what = used.containsKey(p.topic.id) ? 'ikinci tur: 20 karma soru' : ((p.acc ?? 0) < .5 ? 'konu özeti + 15 kolay soru' : '20 soru + yanlış notu');
          put(labelOf(p.topic), '${p.topic.subject.fullName} · $what', 50, sub: p.topic.subject.id, key: p.topic.id);
        }
      }
      for (var guard = 0; left >= 40 && day.tasks.length < 3 && guard < lanes.length; guard++) {
        final x = lanes[bi++ % lanes.length];
        if (day.tasks.any((t) => t.subjectId == x.id)) continue;
        final mm = left >= 100 ? 60 : 50;
        final t = x.topics.where((t) => free(t.id, i)).firstOrNull;
        if (t != null) {
          final start = !used.containsKey(t.id) && s.statusOf(t.id) == TopicStatus.none;
          put(labelOf(t), '${x.name} · ${start ? 'konu anlatımı + 10 soru' : 'konuyu bitir + 20 soru'}', mm, sub: x.id, key: t.id);
        } else if (free('karma-${x.id}', i)) {
          put(x.name, 'karma test, 25 soru', mm, sub: x.id, key: 'karma-${x.id}');
        }
      }
      if (day.tasks.length < 4) {
        if (i.isOdd && pi < pend.length) {
          final x = pend[pi++];
          put(itemLabel(x), '${x.isExam ? 'deneme yanlışları' : 'yanlış kontrolü'} · ${x.left > 15 ? '${x.left} sorudan ilk 12\'si' : '${x.left} soru'}', 30);
        } else if (di < dusty.length) {
          final t = dusty[di++];
          put(label(t), '${t.subject} · tozunu al: 10 soru', 20);
        }
      }
      out.add(day);
    }
    return out;
  }

  /// Taslağın ders sırası: haftalık gerekenin en çok altında kalan ders önce.
  /// Az dersle başlayanda, hiç dokunulmamış dersler de araya girer.
  List<_Lane> _lanes() {
    final t = budget;
    if (t == null) return [for (final x in subs) if (x.subject != null) _Lane(x.subject!.id, x.name, ahead(x.subject!, x.topics))];
    final all = [...t.subjects]..sort((a, b) => (b.minH / t.weeks - b.recentWeekH).compareTo(a.minH / t.weeks - a.recentWeekH));
    final mine = {for (final x in subs) x.ls.id: x};
    final seen = <_Lane>[], fresh = <_Lane>[];
    for (final b in all) {
      final x = mine[b.subject.id];
      (x == null ? fresh : seen).add(_Lane(b.subject.id, b.subject.fullName, ahead(b.subject, x?.topics ?? const [])));
    }
    if (seen.length >= 6) return [...seen, ...fresh];
    return [
      for (var i = 0; i < math.max(seen.length, fresh.length); i++) ...[
        if (i < seen.length) seen[i],
        if (i < fresh.length) fresh[i],
      ],
    ];
  }

  /// Sıradaki denemede bölüm bölüm küçük hedef: son net + hedefe kalan yolun altıda biri (en az bir soru),
  /// hedef yoksa son net + 1,25.
  List<NextNet> nextNets(String kind, Map<String, double> target) {
    final e = exams(kind);
    if (e.isEmpty) return const [];
    final out = <NextNet>[];
    for (final z in sectionsFor(kind, s.settings.field)) {
      final x = e.last.scores[z.key];
      if (x == null) continue;
      final t = target[z.key];
      final step = t == null ? 1.25 : ((t - x.net) / 6).clamp(0.0, 4.0);
      final g = math.min(z.count.toDouble(), ((x.net + math.max(t != null && t <= x.net ? 0 : 1.0, step)) * 4).round() / 4);
      out.add(NextNet(z.name, x.net, g, z.count));
    }
    return out;
  }

  /// Önceki 28 günlük dönemin kayıtlı gün sayısı (kısa geçmişte daha az).
  int get prevDays => math.max(0, math.min(28, span - 28));

  /// Dersin haftalık süresi (dk): son 28 gün ve önceki dönem; kıyas için veri azsa null.
  (double, double)? weekly(SubFacts x) => prevDays < 14 ? null : (x.now28.minutes / 4, x.prev28.minutes / prevDays * 7);

  double needMin(SubjectBudget b) => b.minH / (budget?.weeks ?? 1);
  double needMax(SubjectBudget b) => b.maxH / (budget?.weeks ?? 1);

  /// Dersin önündeki konular: önce çalışılanlar (en son dokunulan başta), sonra müfredat sırasıyla başlanmamışlar.
  List<Topic> ahead(Subject sb, List<LifeTopic> seen) {
    final recent = [...seen]..sort((a, b) => (b.last ?? t0).compareTo(a.last ?? t0));
    return [
      for (final t in recent)
        if (s.statusOf(t.id) == TopicStatus.studying && s.curriculum.topicById[t.id] != null) s.curriculum.topicById[t.id]!,
      for (final t in sb.topics)
        if (s.statusOf(t.id) == TopicStatus.none) t,
    ];
  }

  /// Dersin sıradaki konusu: çalışılıyorsa o, yoksa bitmemiş ilk konu.
  Topic? nextTopic(SubFacts x) => x.subject == null ? null : ahead(x.subject!, x.topics).firstOrNull;

  /// Bu haftanın uygulamadaki planı (varsa).
  WeekPlan? get weekPlan => s.weekOf(t0);
}
