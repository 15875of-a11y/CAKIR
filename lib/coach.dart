import 'dart:math' as math;

import 'exam_analysis.dart';
import 'models.dart';
import 'plotter.dart';
import 'routine.dart';
import 'school.dart';
import 'state.dart';
import 'util.dart';

// ---------------------------------------------------------------------------
// Kaynak aşamaları: konu anlatımından denemeye
// ---------------------------------------------------------------------------

class ResourceStage {
  const ResourceStage(this.name, this.what, this.when);
  final String name;
  final String what;
  final String when;
}

const resourceStages = [
  ResourceStage(
    'Konu anlatımı',
    'Okuldaki ders + konu anlatımlı kitap veya video. Kendi özetini çıkar.',
    'Konuya ilk kez başlıyorsan.',
  ),
  ResourceStage(
    'Başlangıç soru bankası',
    'Kolay, kazanım kazanım ilerleyen sorular. Her yanlışın nedenini yaz.',
    'Konuyu dinledin ama soru çözmeye yeni başladın.',
  ),
  ResourceStage(
    'Orta seviye',
    'Karışık sıralı, ÖSYM tarzına yakın sorular. Süre tutmaya başla.',
    'Başlangıç sorularında doğruluğun %70\'i geçince.',
  ),
  ResourceStage(
    'Zor seviye ve çıkmış sorular',
    'Zor soru bankası ve ÖSYM çıkmış soruları. Yeni nesil (Maarif) sorulara ağırlık ver.',
    'Orta seviyede doğruluğun %75\'i geçince.',
  ),
  ResourceStage(
    'Karma test ve deneme',
    'Konu bitti: branş denemesi, karma test ve aralıklı tekrar.',
    'Konuyu bitirdikten sonra unutmamak için.',
  ),
];

/// Konunun şu an hangi kaynak aşamasında olması gerektiği (0-4).
int resourceStageOf(AppState s, Topic t) {
  final st = s.statsOf(t.id);
  if (s.statusOf(t.id) == TopicStatus.done) return 4;
  if (st.questions == 0) return 0;
  final tq = math.max(1, s.targetQuestions(t));
  final answered = st.correct + st.wrong;
  final acc = answered == 0 ? null : st.correct / answered;
  if (st.questions < tq * 0.35 || (acc != null && acc < 0.6)) return 1;
  if (st.questions < tq * 0.75 || (acc != null && acc < 0.75)) return 2;
  return 3;
}

// ---------------------------------------------------------------------------
// Öneriler
// ---------------------------------------------------------------------------

enum AdviceKind { review, school, schoolExam, weak, thin, stalled, next, exam, section, homework, questions }

class Advice {
  Advice({
    required this.kind,
    required this.title,
    required this.body,
    this.topics = const [],
    this.subject,
    this.task,
    this.priority = 50,
  });

  final AdviceKind kind;
  final String title;
  final String body;
  final List<Topic> topics;
  final Subject? subject;

  /// Ajandaya eklenecek görev (bugün için).
  final PlanTask? task;
  final int priority;
}

PlanTask _task(TaskKind kind, String title, String subtitle, Topic? t, {Subject? subject, List<Topic>? topics, int minutes = 30, int questions = 20}) =>
    PlanTask(
      id: newId(),
      date: today(),
      kind: kind,
      title: title,
      subtitle: subtitle,
      subjectId: subject?.id ?? t?.subject.id,
      topicIds: [for (final x in (topics ?? [?t])) x.id],
      minutes: minutes,
      questions: questions,
      auto: false,
    );

bool _hasTaskToday(AppState s, String topicId) =>
    s.tasksOn(today()).any((t) => t.topicIds.contains(topicId));

/// Kural tabanlı "editörün önerileri". Önceliğe göre sıralı döner.
List<Advice> buildAdvice(AppState s) {
  final out = <Advice>[];
  final now = today();
  final cur = s.curriculum;

  // 1) Tekrar zamanı geçen / gelen konular — unutmamak için.
  final due = [for (final t in s.dueReviews(now)) if (!_hasTaskToday(s, t.id)) t];
  if (due.isNotEmpty) {
    final overdue = due.where((t) => s.progressOf(t.id).nextReview!.isBefore(now)).length;
    final pick = due.take(3).toList();
    out.add(Advice(
      kind: AdviceKind.review,
      title: overdue == 0
          ? '${due.length} konunun tekrarı bugün'
          : overdue == due.length
              ? '$overdue konunun tekrar zamanı geçti'
              : '${due.length} konu tekrar bekliyor ($overdue tanesi gecikmiş)',
      body: 'Bitirdiğin konular aralıklı tekrar edilmezse birkaç haftada unutulur. '
          'Her biri için 15-20 dk özetine bak, sonra 10-15 karma soru çöz.',
      topics: due,
      task: _task(TaskKind.review, 'Tekrar: ${pick.map((t) => t.name).join(', ')}',
          'Özet + karma soru', pick.first,
          topics: pick, minutes: 20 * pick.length, questions: 15 * pick.length),
      priority: overdue > 0 ? 100 : 90,
    ));
  }

  // 2) Okulda işlenen konu — aynı gün pekiştir.
  for (final e in s.school.entries) {
    final t = cur.topicById[e.value.topicId];
    if (t == null || _hasTaskToday(s, t.id)) continue;
    final last = s.lastActivity(t.id);
    if (last != null && daysBetween(dayOf(last), now) <= 2) continue;
    out.add(Advice(
      kind: AdviceKind.school,
      title: 'Okulda: ${t.name}',
      body: 'Hocanın anlattığı konuyu aynı gün 25 dk tekrar edip 15 soru çözersen '
          'derste anlattıklarının çoğu kalıcı olur. Ders öncesi "Ön bilgi" kısmına da göz at.',
      topics: [t],
      task: _task(TaskKind.study, 'Okul pekiştirme: ${t.name}', 'Ders notu + 15 soru', t,
          minutes: 25, questions: 15),
      priority: 85,
    ));
  }

  // 2b) Yaklaşan okul sınavları.
  for (final x in upcomingSchoolExams(s, days: 10)) {
    final left = daysBetween(now, dayOf(x.date));
    final topics = [for (final id in x.topicIds) if (cur.topicById[id] != null) cur.topicById[id]!];
    final notReady = [
      for (final t in topics)
        if (s.checklistProgress(t.id).done < s.checklistProgress(t.id).total) t,
    ];
    out.add(Advice(
      kind: AdviceKind.schoolExam,
      title: '${x.course} ${x.label}: ${left == 0 ? 'bugün' : '$left gün kaldı'}',
      body: topics.isEmpty
          ? 'Sınav konularını girersen hangi konuda eksik olduğunu gösterip hazırlık planı çıkarırım.'
          : '${topics.length} konudan sorumlusun'
              '${notReady.isEmpty ? '; kontrol listeleri tamam, soru çözerek pekiştir.' : ', ${notReady.length} tanesinin kontrol listesi eksik. Önce onlara bak.'}',
      topics: notReady.isEmpty ? topics : notReady,
      task: topics.isEmpty
          ? null
          : _task(TaskKind.study, 'Okul sınavı: ${x.course} ${x.label}', 'Sınav konuları + soru',
              topics.first,
              topics: topics.take(4).toList(), minutes: 30 * math.min(4, topics.length), questions: 15 * math.min(4, topics.length)),
      priority: left <= 3 ? 95 : 70,
    ));
  }

  // 2c) Okul sınavında düşük not alınan konular (son 45 gün).
  for (final x in s.schoolExams) {
    if (x.pending || x.score! >= 60 || x.topicIds.isEmpty) continue;
    if (daysBetween(dayOf(x.date), now) > 45) continue;
    final topics = [for (final id in x.topicIds) if (cur.topicById[id] != null) cur.topicById[id]!];
    if (topics.isEmpty || topics.every((t) => _hasTaskToday(s, t.id))) continue;
    out.add(Advice(
      kind: AdviceKind.schoolExam,
      title: '${x.course} ${x.label}: ${fmtScore(x.score!)} aldın',
      body: 'Bu sınavın konuları YKS\'de de çıkıyor. Notu düzeltmek kadar konuyu kapatmak da önemli: '
          'her konunun rehberine bakıp başlangıç seviyesinden soru çöz.',
      topics: topics,
      task: _task(TaskKind.study, 'Okul sınavı telafisi: ${topics.first.name}', 'Rehber + başlangıç soruları',
          topics.first,
          minutes: 40, questions: 20),
      priority: 65,
    ));
  }

  // Konu bazlı taramalar
  final weak = <(Topic, double)>[];
  final thin = <Topic>[];
  final stalled = <Topic>[];
  for (final e in s.progress.entries) {
    final t = cur.topicById[e.key];
    if (t == null) continue;
    final st = s.statsOf(t.id);
    final answered = st.correct + st.wrong;
    if (answered >= 10) {
      final acc = st.correct / answered;
      if (acc < 0.6) weak.add((t, acc));
    }
    final tq = s.targetQuestions(t);
    if (e.value.status == TopicStatus.done && st.questions < tq * 0.5) thin.add(t);
    if (e.value.status == TopicStatus.studying) {
      final last = s.lastActivity(t.id);
      if (last == null || daysBetween(dayOf(last), now) > 7) stalled.add(t);
    }
  }

  // 3) Doğruluğu düşük konular.
  weak.sort((a, b) => a.$2.compareTo(b.$2));
  for (final (t, acc) in weak.take(2)) {
    if (_hasTaskToday(s, t.id)) continue;
    out.add(Advice(
      kind: AdviceKind.weak,
      title: '${t.name}: doğruluk %${(acc * 100).round()}',
      body: 'Bu oranla zor sorulara geçmek zaman kaybı. Konu özetine dön, '
          '"Sık hatalar" kısmına bak ve başlangıç seviyesinde 20 soru daha çöz.',
      topics: [t],
      task: _task(TaskKind.study, 'Güçlendir: ${t.name}', 'Özet + başlangıç seviyesi', t,
          minutes: 35, questions: 20),
      priority: 80,
    ));
  }

  // 4) Bitti ama az soru çözülmüş.
  if (thin.isNotEmpty) {
    final t = thin.first;
    out.add(Advice(
      kind: AdviceKind.thin,
      title: thin.length == 1 ? '${t.name}: az soru çözülmüş' : '${thin.length} bitmiş konuda soru az',
      body: 'Konuyu bitirdin ama hedef sorunun yarısına bile ulaşmadın. '
          'Bir konu ancak yeterli soru çözünce gerçekten oturur.',
      topics: thin,
      task: _task(TaskKind.study, 'Soru tamamla: ${t.name}', 'Orta seviye', t,
          minutes: 30, questions: 25),
      priority: 60,
    ));
  }

  // 5) Yarım kalan konular.
  if (stalled.isNotEmpty) {
    final t = stalled.first;
    out.add(Advice(
      kind: AdviceKind.stalled,
      title: stalled.length == 1 ? '${t.name} yarım kaldı' : '${stalled.length} konu bir haftadır yarım',
      body: 'Başlayıp bıraktığın konular en çabuk unutulanlardır. '
          'Yeni konu açmadan önce bunları bitirmeyi dene.',
      topics: stalled,
      task: _task(TaskKind.study, 'Devam: ${t.name}', 'Kaldığın yerden', t, minutes: 40, questions: 25),
      priority: 55,
    ));
  }

  // 6) Nereden başlamalı / sıradaki konu — öncelikli derslerde.
  final order = <String>[
    'tyt-mat',
    'tyt-tur',
    ...switch (s.settings.field) {
      'SAY' => ['ayt-mat', 'tyt-fiz', 'tyt-kim', 'tyt-biy'],
      'EA' => ['ayt-mat', 'ayt-edb', 'tyt-tar', 'tyt-cog'],
      'SÖZ' => ['ayt-edb', 'ayt-tar', 'ayt-cog', 'tyt-tar'],
      _ => ['tyt-tar', 'tyt-cog'],
    },
  ];
  var nextCount = 0;
  for (final sid in order) {
    if (nextCount >= 2) break;
    final sub = cur.subjectById[sid];
    if (sub == null) continue;
    final next = nextTopicFor(s, sub);
    if (next == null || _hasTaskToday(s, next.id)) continue;
    final started = s.subjectProgress(sub).done > 0;
    out.add(Advice(
      kind: AdviceKind.next,
      title: started ? '${sub.fullName}: sıradaki konu' : '${sub.fullName}: buradan başla',
      body: started
          ? '${next.code} ${next.name}. Önceki konuların üstüne kurulur, sırayı bozma.'
          : '${next.code} ${next.name}. Bu dersin temeli; sonraki konuların çoğu buna dayanır.',
      topics: [next],
      subject: sub,
      task: _task(TaskKind.study, next.name, 'Konu anlatımı + başlangıç soruları', next,
          minutes: s.targetMinutes(next), questions: (s.targetQuestions(next) * 0.4).round()),
      priority: 40 - nextCount,
    ));
    nextCount++;
  }

  // 7) Deneme analizi: en zayıf bölüm.
  final recent = [...s.mockExams]..sort((a, b) => b.date.compareTo(a.date));
  for (final kind in const ['TYT', 'AYT']) {
    final list = recent.where((m) => m.kind == kind).take(3).toList();
    if (list.isEmpty) continue;
    ExamSection? worst;
    var worstRatio = 2.0;
    for (final sec in sectionsFor(kind, s.settings.field)) {
      var net = 0.0, n = 0, cnt = 0;
      for (final m in list) {
        final sc = m.scores[sec.key];
        if (sc == null) continue;
        net += sc.net;
        cnt += m.countOf(sec);
        n++;
      }
      if (n == 0 || cnt == 0) continue;
      final r = net / cnt;
      if (r < worstRatio) {
        worstRatio = r;
        worst = sec;
      }
    }
    if (worst != null && worstRatio < 0.6) {
      out.add(Advice(
        kind: AdviceKind.section,
        title: '$kind ${worst.name}: son denemelerde en düşük',
        body: 'Son ${list.length} denemede bu bölümde net oranın yüzde '
            '${(math.max(0, worstRatio) * 100).round()} civarında. '
            'Deneme analizinde bu bölümün yanlışlarını konu konu ayır.',
        priority: 45,
      ));
    }
  }

  // 7b) Denemelerde en çok kaçan konular.
  final gaps = [for (final g in gapMap(s)) if (!_hasTaskToday(s, g.topic.id)) g];
  if (gaps.isNotEmpty) {
    final g = gaps.first;
    out.add(Advice(
      kind: AdviceKind.section,
      title: 'Denemelerde en çok kaçan: ${g.topic.name}',
      body: 'Son denemelerde bu konudan ${g.count} soru kaçırdın. '
          '${g.done ? 'Konuyu bitirmişsin ama oturmamış; özetine dönüp karma soru çöz.' : 'Konu henüz bitmemiş; önce bunu kapat.'}'
          '${gaps.length > 1 ? ' Toplam ${gaps.length} eksik konu var, Denemeler sekmesindeki eksik haritasına bak.' : ''}',
      topics: [for (final x in gaps.take(6)) x.topic],
      task: _task(g.done ? TaskKind.review : TaskKind.study, 'Deneme eksiği: ${g.topic.name}',
          g.done ? 'Özet + 25 karma soru' : 'Konuyu kapat', g.topic,
          minutes: 45, questions: 25),
      priority: 75,
    ));
  }

  // 8) Uzun süredir deneme yok.
  final doneCount = s.progress.values.where((p) => p.status == TopicStatus.done).length;
  final lastExam = recent.isEmpty ? null : recent.first.date;
  if (doneCount >= 10 && (lastExam == null || daysBetween(dayOf(lastExam), now) > 14)) {
    out.add(Advice(
      kind: AdviceKind.exam,
      title: lastExam == null ? 'İlk denemeni çöz' : '${daysBetween(dayOf(lastExam), now)} gündür deneme yok',
      body: '$doneCount konu bitirdin. Denemesiz çalışma, sınav temposunu ve süre yönetimini geliştirmez. '
          'Haftada en az bir deneme çöz ve netini buraya gir.',
      priority: 50,
    ));
  }

  // 8b) Okul sınavında zayıf kalan kazanımlar (OYS raporu).
  final weakOc = [
    for (final w in weakOutcomes(s))
      if (daysBetween(dayOf(w.exam.date), now) <= 60) w,
  ];
  if (weakOc.isNotEmpty) {
    final w = weakOc.first;
    final topic = w.outcome.topicId == null ? null : cur.topicById[w.outcome.topicId!];
    final others = weakOc.length - 1;
    out.add(Advice(
      kind: AdviceKind.schoolExam,
      title: '${w.exam.course}: kazanımda %${(w.outcome.ratio * 100).round()}',
      body: '"${w.outcome.name}" kazanımından ${fmtScore(w.outcome.got)}/${fmtScore(w.outcome.max)} aldın. '
          'Bu konu 2. yazılıda ve YKS\'de yine gelir: konuyu özetle, aynı tipte 20-25 soru çöz, '
          'yanlışlarını hocana sor.${others > 0 ? ' Toplam ${weakOc.length} zayıf kazanımın var; Okul notları ekranında hepsi duruyor.' : ''}',
      topics: [?topic],
      task: topic == null
          ? null
          : _task(TaskKind.review, 'Okul kazanımı: ${topic.name}', 'Özet + 25 soru • ${w.exam.course} ${w.exam.label}', topic,
              minutes: 40, questions: 25),
      priority: 72,
    ));
  }

  // 8b2) Yaklaşan performans/proje: plotter'la hazırla.
  if (s.settings.hasPlotter) {
    for (final x in s.schoolExams) {
      if (!x.pending || !isPlotterKind(x.kind)) continue;
      final left = daysBetween(now, dayOf(x.date));
      if (left < 0 || left > 14) continue;
      out.add(Advice(
        kind: AdviceKind.schoolExam,
        title: '${x.course} ${x.label}: ${left == 0 ? 'bugün' : '$left gün'} kaldı',
        body: 'Plotter\'la yapılacak: önce içeriği yaz (kaynak + kendi cümlelerin), sonra sınav editöründeki '
            '"Plotter\'la yaz" ile Plotter Studio\'da aç, önizlemeyi kontrol et ve çizdir. '
            'Çizim süresini hesaba kat; son güne bırakma.',
        task: PlanTask(
          id: newId(),
          date: now,
          kind: TaskKind.custom,
          title: '${x.course} ${x.label}: içerik + plotter',
          subtitle: 'Metni hazırla, Plotter Studio\'da çizdir',
          minutes: 60,
        ),
        priority: left <= 3 ? 88 : 66,
      ));
    }
  }

  // 8c) Devamsızlık sınırına yaklaşma.
  final total = s.absentExcused + s.absentUnexcused;
  if (s.absentUnexcused >= absentUnexcusedLimit - 3 || total >= absentTotalLimit - 6) {
    out.add(Advice(
      kind: AdviceKind.schoolExam,
      title: 'Devamsızlık sınıra yaklaşıyor',
      body: 'Özürsüz ${fmtScore(s.absentUnexcused)}/${absentUnexcusedLimit.round()}, toplam ${fmtScore(total)}/${absentTotalLimit.round()} gün. '
          'Sınırı aşarsan sınıfta kalırsın; deneme ya da dershane için okul kaçırma.',
      priority: 90,
    ));
  }

  // 9) Dershane ödevleri: teslimi yaklaşan / geçen.
  for (final h in s.homework) {
    if (h.done) continue;
    final left = daysBetween(now, dayOf(h.due));
    if (left > 2) continue;
    out.add(Advice(
      kind: AdviceKind.homework,
      title: left < 0
          ? 'Ödev gecikti: ${h.title}'
          : left == 0
              ? 'Bugün teslim: ${h.title}'
              : 'Ödev ${left == 1 ? 'yarın' : '$left gün sonra'} teslim: ${h.title}',
      body: '${h.questions > 0 ? '${h.questions} soru, ' : ''}yaklaşık ${fmtMinutes(h.minutes)}. '
          'Kütüphane bloğunun başına koy; bitirince işaretle, soruları haftalık sayaca eklenir. '
          'Takıldığın soruları koçluk görüşmesinde ya da boş bir hocaya sor.',
      priority: left <= 0 ? 96 : 85,
    ));
  }

  // 10) Haftalık soru hedefinin gerisinde mi?
  final wq = weekQuestions(s, now);
  if (daysBetween(wq.start, dayOf(now)) >= 2 && wq.total < wq.target && wq.behind(now)) {
    out.add(Advice(
      kind: AdviceKind.questions,
      title: 'Haftalık soruda gerisin: ${wq.total}/${wq.target}',
      body: 'Bu hafta bitmeden ${wq.remaining} soru daha lazım, yani kalan ${wq.daysLeft(now)} günde '
          'günde yaklaşık ${wq.perDayNeeded(now)} soru. Kütüphanede ilk 45 dakikayı sadece soruya ayır; '
          'zayıf dersten başla, yanlışlarını not et.',
      priority: 80,
    ));
  }

  out.sort((a, b) => b.priority.compareTo(a.priority));
  return out;
}

/// Derste müfredat sırasına göre bitmemiş ilk konu.
Topic? nextTopicFor(AppState s, Subject sub) {
  for (final t in sub.topics) {
    if (s.statusOf(t.id) != TopicStatus.done) return t;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Durum raporu: "böyle gidersek ne olur?"
// ---------------------------------------------------------------------------

enum Verdict { none, good, warn, bad }

class SubjectPace {
  SubjectPace(this.subject, this.done, this.total, this.recent);
  final Subject subject;
  final int done;
  final int total;

  /// Son 28 günde biten konu sayısı.
  final int recent;
  int get remaining => total - done;
}

class StatusReport {
  StatusReport({
    required this.daysLeft,
    required this.finishBy,
    required this.weeksToFinish,
    required this.done,
    required this.total,
    required this.pacePerWeek,
    required this.neededPerWeek,
    required this.projectedFinish,
    required this.verdict,
    required this.headline,
    required this.lines,
    required this.minutes7,
    required this.questions7,
    required this.targetMinutes7,
    required this.planDone7,
    required this.planTotal7,
    required this.overdueReviews,
    required this.netTrend,
    required this.subjects,
  });

  final int daysLeft;
  final DateTime finishBy;
  final double weeksToFinish;
  final int done;
  final int total;
  final double pacePerWeek;
  final double neededPerWeek;
  final DateTime? projectedFinish;
  final Verdict verdict;
  final String headline;
  final List<String> lines;
  final int minutes7;
  final int questions7;
  final int targetMinutes7;
  final int planDone7;
  final int planTotal7;
  final int overdueReviews;

  /// TYT için son 3 deneme ortalaması − önceki 3 deneme ortalaması.
  final ({String kind, double last, double? diff})? netTrend;
  final List<SubjectPace> subjects;
}

/// Konuların bitmesi gereken tarih: son 4 ay deneme ve tekrar için ayrılır.
const reserveDays = 120;

StatusReport buildReport(AppState s) {
  final now = today();
  final exam = dayOf(s.settings.examDate);
  final daysLeft = math.max(0, daysBetween(now, exam));
  var finishBy = addDays(exam, -reserveDays);
  if (finishBy.isBefore(addDays(now, 14))) finishBy = addDays(now, math.min(14, daysLeft));
  final weeksToFinish = math.max(1, daysBetween(now, finishBy)) / 7;

  // Konu ilerlemesi (alana göre görünen dersler)
  final subjects = <SubjectPace>[];
  var done = 0, total = 0;
  final windowStart = addDays(now, -28);
  DateTime? firstDone;
  var recentDone = 0;
  var known = 0;
  for (final e in s.curriculum.exams) {
    for (final sub in s.visibleSubjects(e)) {
      var d = 0, r = 0;
      for (final t in sub.topics) {
        final p = s.progress[t.id];
        if (p?.status != TopicStatus.done) {
          // Seviyesi "orta" ve üstü olan konu baştan çalışılmaz: kalan yükten düşülür.
          if ((p?.level ?? 0) >= 3) known++;
          continue;
        }
        d++;
        final at = p!.doneAt;
        if (at != null) {
          if (firstDone == null || at.isBefore(firstDone)) firstDone = at;
          if (!dayOf(at).isBefore(windowStart)) r++;
        }
      }
      done += d;
      total += sub.topicCount;
      recentDone += r;
      subjects.add(SubjectPace(sub, d, sub.topicCount, r));
    }
  }

  // Haftalık hız: son 28 gün (ya da ilk bitirilen konudan bu yana)
  double pace = 0;
  if (recentDone > 0) {
    final span = firstDone != null && dayOf(firstDone).isAfter(windowStart)
        ? math.max(7, daysBetween(dayOf(firstDone), now) + 1)
        : 28;
    pace = recentDone / span * 7;
  }
  final remaining = math.max(0, total - done - known);
  final needed = remaining / weeksToFinish;
  final projected = pace > 0 ? addDays(now, (remaining / pace * 7).ceil()) : null;

  Verdict verdict;
  String headline;
  if (remaining == 0) {
    verdict = Verdict.good;
    headline = 'Bütün konular bitti. Artık deneme ve tekrar zamanı.';
  } else if (pace == 0) {
    verdict = Verdict.none;
    headline = 'Henüz yeterli veri yok. Konu bitirdikçe tahmin netleşecek.';
  } else if (pace >= needed) {
    verdict = Verdict.good;
    headline = 'Yolundasın. Bu hızla konular ${fmtDate(projected!)} civarı biter.';
  } else if (pace >= needed * 0.7) {
    verdict = Verdict.warn;
    headline = 'Biraz hızlanman lazım. Bu hızla konular ${fmtDate(projected!)} civarı biter.';
  } else {
    verdict = Verdict.bad;
    headline = 'Geride kalıyorsun. Bu hızla konular ${fmtDate(projected!)} civarı biter.';
  }

  // Son 7 gün
  final from7 = addDays(now, -6);
  final t7 = s.totalsBetween(from7, now);
  var planDone = 0, planTotal = 0;
  for (final t in s.tasks) {
    final d = dayOf(t.date);
    if (d.isBefore(from7) || d.isAfter(now)) continue;
    planTotal++;
    if (t.done) planDone++;
  }
  final overdue = s.dueReviews(addDays(now, -1)).length;

  // Net eğilimi (önce TYT, yoksa AYT)
  ({String kind, double last, double? diff})? trend;
  for (final kind in const ['TYT', 'AYT']) {
    final list = [...s.mockExams.where((m) => m.kind == kind)]..sort((a, b) => b.date.compareTo(a.date));
    if (list.isEmpty) continue;
    double avg(Iterable<MockExam> l) => l.fold(0.0, (a, m) => a + m.net) / l.length;
    final last = avg(list.take(3));
    final prev = list.length > 3 ? avg(list.skip(3).take(3)) : null;
    trend = (kind: kind, last: last, diff: prev == null ? null : last - prev);
    break;
  }

  // Açıklama satırları
  final lines = <String>[];
  if (remaining > 0) {
    lines.add('Kalan $remaining konuyu ${fmtDate(finishBy)} tarihine kadar bitirmek için '
        'haftada ${needed.toStringAsFixed(1).replaceAll('.', ',')} konu gerekiyor'
        '${pace > 0 ? '; şu anki hızın haftada ${pace.toStringAsFixed(1).replaceAll('.', ',')} konu' : ''}.');
    if (projected != null && projected.isAfter(exam)) {
      lines.add('Bu hızla bazı konular sınava yetişmez. Günlük süreyi artırmak ya da '
          'zayıf derslere öncelik vermek gerekiyor.');
    } else if (projected != null) {
      final spare = daysBetween(projected, exam);
      lines.add('Konular bittikten sonra sınava $spare gün kalıyor; bu süre deneme ve tekrar için.');
    }
  }
  final target7 = s.settings.dailyMinutes * 7;
  if (t7.minutes > 0 || planTotal > 0) {
    final pct = (t7.minutes / math.max(1, target7) * 100).round();
    lines.add('Son 7 günde ${fmtMinutes(t7.minutes)} çalıştın; bu, haftalık hedefinin yüzde $pct kadarı.'
        '${pct < 70 ? ' Hedefe yaklaşmadan hız artmaz.' : ''}');
  }
  if (overdue > 0) {
    lines.add('$overdue konunun tekrarı gecikmiş. Bunlar unutulmaya başlıyor.');
  }
  final behind = [...subjects.where((p) => p.remaining > 0)]
    ..sort((a, b) => (b.remaining / math.max(1, b.total)).compareTo(a.remaining / math.max(1, a.total)));
  if (behind.isNotEmpty && done > 0) {
    lines.add('En geride kalan ders: ${behind.first.subject.fullName} '
        '(${behind.first.done}/${behind.first.total}).');
  }

  return StatusReport(
    daysLeft: daysLeft,
    finishBy: finishBy,
    weeksToFinish: weeksToFinish,
    done: done,
    total: total,
    pacePerWeek: pace,
    neededPerWeek: needed,
    projectedFinish: projected,
    verdict: verdict,
    headline: headline,
    lines: lines,
    minutes7: t7.minutes,
    questions7: t7.questions,
    targetMinutes7: target7,
    planDone7: planDone,
    planTotal7: planTotal,
    overdueReviews: overdue,
    netTrend: trend,
    subjects: subjects,
  );
}
