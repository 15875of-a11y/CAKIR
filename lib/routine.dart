import 'models.dart';
import 'pace.dart';
import 'state.dart';
import 'util.dart';
import 'week.dart' show planWeekStart;

/// Çalışma bloğunun verimli kısmı: her 50 dakikaya 10 dakika mola.
const studyEfficiency = 5 / 6;

/// Bir hafta günündeki kendi çalışma süren (molalar düşülmüş, dakika).
int studyMinutesOn(AppState s, int weekday) {
  final raw = s.blocksOn(weekday).where((b) => isStudyBlock(b.kind)).fold<int>(0, (a, b) => a + b.length);
  return (raw * studyEfficiency).round();
}

int weeklyStudyMinutes(AppState s) => [for (var w = 1; w <= 7; w++) studyMinutesOn(s, w)].fold(0, (a, b) => a + b);

/// Planın o güne ayırabileceği süre: program varsa programdan, yoksa ayardan.
int studyBudgetOn(AppState s, DateTime day) =>
    s.routine.isEmpty ? s.settings.dailyMinutes : studyMinutesOn(s, day.weekday);

DateTime weekStartOf(DateTime d) => addDays(dayOf(d), -(d.weekday - 1));

// ---------------------------------------------------------------------------
// Ödevlerin güne düşen payı
// ---------------------------------------------------------------------------

/// Bitmemiş bir ödevin [day] gününe düşen süresi: kalan günlere eşit bölünür.
int homeworkShare(Homework h, DateTime day) {
  final d = dayOf(day), due = dayOf(h.due), t0 = today();
  if (h.done || d.isAfter(due)) return 0;
  final from = t0.isAfter(d) ? d : t0;
  if (d.isBefore(from)) return 0;
  final days = daysBetween(from, due) + 1;
  return (h.minutes / days).ceil();
}

int homeworkMinutesOn(AppState s, DateTime day) => s.homework.fold(0, (a, h) => a + homeworkShare(h, day));

// ---------------------------------------------------------------------------
// Günün akışı
// ---------------------------------------------------------------------------

class FlowTask {
  FlowTask({required this.title, required this.minutes, this.subtitle = '', this.task, this.homework, this.done = false});
  final String title;
  final String subtitle;
  final int minutes;
  final PlanTask? task;
  final Homework? homework;
  final bool done;

  /// Bloktaki sırası (1, 2, 3...). Saat değil: iş bittikçe sıradakine geçilir.
  int order = 0;
}

class FlowItem {
  FlowItem(this.block);
  final RoutineBlock block;
  final List<FlowTask> tasks = [];
  int get used => tasks.fold(0, (a, t) => a + t.minutes);
}

class DayFlow {
  DayFlow(this.items, this.overflow, this.capacity, this.planned);
  final List<FlowItem> items;

  /// Çalışma bloklarına sığmayan işler.
  final List<FlowTask> overflow;
  final int capacity;
  final int planned;
}

/// Günün programını kurar: sabit bloklar + çalışma bloklarına yerleşen ödev ve görevler.
DayFlow buildDayFlow(AppState s, DateTime day) {
  final items = [for (final b in s.blocksOn(day.weekday)) FlowItem(b)];
  final pace = paceFactor(s);
  final queue = <FlowTask>[
    for (final h in s.homework)
      if (homeworkShare(h, day) > 0)
        FlowTask(
          title: 'Ödev: ${h.title}',
          subtitle: sameDay(h.due, day) ? 'Bugün teslim' : '${fmtDateShort(h.due)} teslim • bugünkü payı',
          minutes: homeworkShare(h, day),
          homework: h,
        ),
    for (final t in s.tasksOn(day))
      FlowTask(title: t.title, subtitle: t.subtitle, minutes: realisticMinutes(t, pace), task: t, done: t.done),
    if (s.selfPlan)
      for (final x in s.picksOn(day))
        FlowTask(title: s.pickTitle(x), subtitle: s.pickSubtitle(x), minutes: x.minutes, done: s.pickDone(x)),
  ];
  // Yapılmamışlar önce yerleşsin, yapılanlar sona.
  queue.sort((a, b) => (a.done ? 1 : 0).compareTo(b.done ? 1 : 0));

  final study = [for (final i in items) if (isStudyBlock(i.block.kind)) i];
  final capacity = [for (final i in study) (i.block.length * studyEfficiency).round()].fold(0, (a, b) => a + b);
  final overflow = <FlowTask>[];
  var bi = 0;
  for (final t in queue) {
    var placed = false;
    while (bi < study.length) {
      final it = study[bi];
      final cap = (it.block.length * studyEfficiency).round();
      final left = cap - it.used;
      // Yarısından fazlası sığıyorsa bu bloğa koy (biraz taşabilir).
      if (left >= 15 && left >= t.minutes * 0.5) {
        it.tasks.add(t);
        placed = true;
        break;
      }
      bi++;
    }
    // Bitmiş işler yer bulamazsa uyarı vermesin.
    if (!placed && !t.done) overflow.add(t);
  }
  // Saat yok, sıra var: iş bittikçe sıradakine geçilir.
  for (final it in study) {
    for (var i = 0; i < it.tasks.length; i++) {
      it.tasks[i].order = i + 1;
    }
  }
  return DayFlow(items, overflow, capacity, queue.fold(0, (a, t) => a + t.minutes));
}

// ---------------------------------------------------------------------------
// Haftalık soru takibi
// ---------------------------------------------------------------------------

class WeekQuestions {
  WeekQuestions({
    required this.start,
    required this.target,
    required this.perDay,
    required this.bySubject,
    required this.correct,
    required this.wrong,
  });

  /// Haftanın ilk günü (hafta başı ayarı, varsayılan cumartesi).
  final DateTime start;
  final int target;

  /// Haftanın ilk gününden itibaren gün gün (cumartesi başlayan haftada Cmt, Paz, Pzt…).
  final List<int> perDay;
  final Map<String?, int> bySubject;
  final int correct;
  final int wrong;

  int get total => perDay.fold(0, (a, b) => a + b);

  /// [i]. günün kısa adı ("Cmt") ve tam adı ("Cumartesi").
  String dayShort(int i) => trWeekdaysShort[addDays(start, i).weekday - 1];
  String dayLong(int i) => trWeekdays[addDays(start, i).weekday - 1];

  /// [day] haftanın kaçıncı günü (0 …); hafta dışındaysa -1.
  int indexOf(DateTime day) {
    final i = daysBetween(start, dayOf(day));
    return i >= 0 && i < 7 ? i : -1;
  }
  int get remaining => (target - total).clamp(0, 1 << 30);
  double get ratio => target == 0 ? 0 : (total / target).clamp(0, 1).toDouble();

  /// Bugün dahil kalan gün sayısı.
  int daysLeft(DateTime day) => (7 - daysBetween(start, dayOf(day))).clamp(1, 7);

  int perDayNeeded(DateTime day) => (remaining / daysLeft(day)).ceil();

  /// Bugüne kadar olması gereken (dünün sonuna göre).
  int expectedBy(DateTime day) => (target * daysBetween(start, dayOf(day)) / 7).round();
  bool behind(DateTime day) => total < expectedBy(day) * 0.85;
}

/// Haftalık soru sayacı: hafta başı ayarından (dershane ödevleri gibi cumartesiden) sayılır.
WeekQuestions weekQuestions(AppState s, [DateTime? day]) {
  final start = planWeekStart(s, day ?? today());
  final end = addDays(start, 7);
  final perDay = List<int>.filled(7, 0);
  final by = <String?, int>{};
  var c = 0, w = 0;
  for (final l in s.logs) {
    if (l.questions <= 0) continue;
    final d = dayOf(l.date);
    if (d.isBefore(start) || !d.isBefore(end)) continue;
    perDay[daysBetween(start, d)] += l.questions;
    final sub = l.subjectId ?? (l.topicId == null ? null : s.curriculum.topicById[l.topicId!]?.subject.id);
    by[sub] = (by[sub] ?? 0) + l.questions;
    c += l.correct;
    w += l.wrong;
  }
  return WeekQuestions(
    start: start,
    target: s.settings.weeklyQuestions,
    perDay: perDay,
    bySubject: by,
    correct: c,
    wrong: w,
  );
}


/// Dershane listesine yazmak / koça göndermek için haftalık soru özeti.
String weekQuestionsText(AppState s, WeekQuestions w) {
  final b = StringBuffer()
    ..writeln('Haftalık soru • ${fmtDateShort(w.start)} – ${fmtDateShort(addDays(w.start, 6))}')
    ..writeln('Toplam: ${w.total} / ${w.target}');
  for (var i = 0; i < 7; i++) {
    if (w.perDay[i] > 0) b.writeln('${w.dayLong(i)}: ${w.perDay[i]}');
  }
  b.writeln('Derslere göre:');
  final entries = w.bySubject.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  for (final e in entries) {
    b.writeln('• ${subjectName(s, e.key)}: ${e.value}');
  }
  if (w.correct + w.wrong > 0) b.writeln('Doğru ${w.correct} • Yanlış ${w.wrong}');
  return b.toString().trim();
}

String subjectName(AppState s, String? id) {
  if (id == null) return 'Karışık';
  for (final e in s.curriculum.exams) {
    for (final sub in e.subjects) {
      if (sub.id == id) return sub.fullName;
    }
  }
  return id;
}
