import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Haftalık hedefin türü.
enum WeekKind { topic, paragraph, tytMath, exam, custom }

/// Bu haftanın bir hedefi. Görev değil: ilerleme çalışma kayıtlarından kendiliğinden hesaplanır.
class WeekGoal {
  WeekGoal({required this.id, required this.kind, required this.title, this.topicId, this.target = 0, this.done = false, this.examKind});

  final String id;
  final WeekKind kind;
  final String title;
  final String? topicId;

  /// Konu: hedef soru. Paragraf: günde soru. TYT Matematik: günde dakika. Deneme/diğer: 0.
  final int target;
  final String? examKind;

  /// Elle işaretlenen (diğer).
  bool done;

  factory WeekGoal.fromJson(Map<String, dynamic> j) => WeekGoal(
        id: j['id'] as String,
        kind: WeekKind.values[(j['k'] ?? 0) as int],
        title: (j['t'] ?? '') as String,
        topicId: j['tp'] as String?,
        target: (j['n'] ?? 0) as int,
        done: (j['d'] ?? false) as bool,
        examKind: j['ek'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'k': kind.index,
        't': title,
        if (topicId != null) 'tp': topicId,
        if (target != 0) 'n': target,
        if (done) 'd': true,
        if (examKind != null) 'ek': examKind,
      };
}

class WeekPlan {
  WeekPlan({required this.start, required this.dailyMinutes, required this.goals, this.note = '', DateTime? from})
      : from = from ?? start;

  /// Planın yapıldığı gün: hafta ortasında kurulduysa önceki günler sayılmaz.
  final DateTime from;

  /// Haftanın ilk günü (planlama günü).
  final DateTime start;
  int dailyMinutes;
  final List<WeekGoal> goals;
  String note;

  DateTime get end => addDays(start, 7);

  factory WeekPlan.fromJson(Map<String, dynamic> j) => WeekPlan(
        start: DateTime.parse(j['s'] as String),
        dailyMinutes: (j['dm'] ?? 180) as int,
        goals: [for (final g in (j['g'] ?? const [])) WeekGoal.fromJson(g as Map<String, dynamic>)],
        note: (j['no'] ?? '') as String,
        from: DateTime.tryParse((j['f'] ?? '') as String),
      );

  Map<String, dynamic> toJson() => {
        's': start.toIso8601String(),
        'dm': dailyMinutes,
        'g': [for (final g in goals) g.toJson()],
        if (note.isNotEmpty) 'no': note,
        if (!sameDay(from, start)) 'f': from.toIso8601String(),
      };
}

/// Bir hedefin bu haftaki durumu.
class GoalStatus {
  GoalStatus(this.value, this.label, {this.days});

  /// 0–1.
  final double value;
  final String label;

  /// Günlük alışkanlıklarda: haftanın her günü tuttu mu (gelecek ve plandan önceki günler null).
  final List<bool?>? days;

  bool get done => value >= 1;
}

bool isParagraphLog(AppState s, StudyLog l) {
  final id = l.topicId ?? '';
  if (id.contains('paragraf')) return true;
  return false;
}

/// [day] hangi haftaya düşer: en son planlama günü.
DateTime planWeekStart(AppState s, DateTime day) {
  final d = dayOf(day);
  final back = (d.weekday - s.settings.planDay + 7) % 7;
  return addDays(d, -back);
}

extension WeekState on AppState {
  WeekPlan? weekOf(DateTime day) {
    final st = planWeekStart(this, day);
    for (final w in weekPlans) {
      if (sameDay(w.start, st)) return w;
    }
    return null;
  }

  WeekPlan? get thisWeek => weekOf(today());
  WeekPlan? get lastWeek => weekOf(addDays(planWeekStart(this, today()), -1));

  /// Bugün planlama günü mü?
  bool get isPlanDay => today().weekday == settings.planDay;

  void saveWeek(WeekPlan w) {
    weekPlans.removeWhere((x) => sameDay(x.start, w.start));
    weekPlans.add(w);
    settings.dailyMinutes = w.dailyMinutes;
    notifyChanged();
  }

  GoalStatus goalStatus(WeekPlan w, WeekGoal g) {
    final t0 = today();
    final inWeek = [for (final l in logs) if (!l.date.isBefore(w.start) && l.date.isBefore(w.end)) l];
    List<bool?> daily(bool Function(DateTime d) ok) => [
          for (var i = 0; i < 7; i++)
            addDays(w.start, i).isAfter(t0) || addDays(w.start, i).isBefore(dayOf(w.from)) ? null : ok(addDays(w.start, i)),
        ];
    final active = 7 - daysBetween(w.start, dayOf(w.from)).clamp(0, 6);
    switch (g.kind) {
      case WeekKind.topic:
        var q = 0, m = 0;
        for (final l in inWeek) {
          if (l.topicId != g.topicId) continue;
          q += l.questions;
          m += l.minutes;
        }
        final target = g.target <= 0 ? 40 : g.target;
        final closed = g.topicId != null && statusOf(g.topicId!) == TopicStatus.done && (q > 0 || m > 0);
        return GoalStatus(closed ? 1 : (q / target).clamp(0, 1).toDouble(),
            q == 0 && m == 0 ? 'Henüz başlamadın • hedef $target soru' : '$q / $target soru${m > 0 ? ' • ${fmtMinutes(m)}' : ''}');
      case WeekKind.paragraph:
        final per = g.target <= 0 ? 20 : g.target;
        final days = daily((d) => inWeek.where((l) => sameDay(l.date, d) && isParagraphLog(this, l)).fold<int>(0, (a, l) => a + l.questions) >= per);
        final hit = days.where((x) => x == true).length;
        return GoalStatus(hit / active, '$hit / $active gün • günde $per soru', days: days);
      case WeekKind.tytMath:
        final per = g.target <= 0 ? 60 : g.target;
        final days = daily((d) => inWeek.where((l) => sameDay(l.date, d) && (l.subjectId == 'tyt-mat' || (l.topicId ?? '').startsWith('tyt-mat'))).fold<int>(0, (a, l) => a + l.minutes) >= per);
        final hit = days.where((x) => x == true).length;
        return GoalStatus(hit / active, '$hit / $active gün • günde ${fmtMinutes(per)}', days: days);
      case WeekKind.exam:
        final m = mockExams.where((x) => x.kind == g.examKind && !x.date.isBefore(w.start) && x.date.isBefore(w.end)).firstOrNull;
        return GoalStatus(m == null ? 0 : 1, m == null ? 'Henüz girilmedi' : '${fmtDateShort(m.date)} • ${fmtNet(m.net)} net');
      case WeekKind.custom:
        return GoalStatus(g.done ? 1 : 0, g.done ? 'Tamam' : 'Bitince işaretle');
    }
  }

  /// Haftanın genel ilerlemesi (0–1) ve çalışılan süre.
  ({double value, int done, int total, int minutes, int hourDays}) weekSummary(WeekPlan w) {
    var sum = 0.0, done = 0;
    for (final g in w.goals) {
      final st = goalStatus(w, g);
      sum += st.value;
      if (st.done) done++;
    }
    var minutes = 0, hourDays = 0;
    for (var i = 0; i < 7; i++) {
      final d = addDays(w.start, i);
      if (d.isBefore(dayOf(w.from))) continue;
      final m = totalsBetween(d, d).minutes;
      minutes += m;
      if (m >= w.dailyMinutes) hourDays++;
    }
    return (value: w.goals.isEmpty ? 0.0 : sum / w.goals.length, done: done, total: w.goals.length, minutes: minutes, hourDays: hourDays);
  }
}
