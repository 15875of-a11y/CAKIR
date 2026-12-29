import 'daily.dart' show isParagraphTopic;
import 'models.dart';
import 'sheet.dart';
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
  return isParagraphTopic(l.topicId);
}

/// [startDay] (1 Pzt … 7 Paz) ile başlayan haftalarda [day] gününün haftasının ilk günü.
DateTime weekStartOn(int startDay, DateTime day) {
  final d = dayOf(day);
  return addDays(d, -((d.weekday - startDay + 7) % 7));
}

/// [day] hangi haftaya düşer: hafta başı ayarındaki en son gün (varsayılan cumartesi).
DateTime planWeekStart(AppState s, DateTime day) => weekStartOn(s.settings.planDay, day);

/// Hafta başı ayarındaki gün adı ("Cumartesi").
String weekStartName(AppState s) => trWeekdays[s.settings.planDay - 1];

/// Hafta başı değişince eski haftalık planları ve dershane çizelgelerini yeni haftalara taşır.
/// Plan: ilk gününü içeren yeni haftaya (hafta ortasında kurulduysa kurulduğu günün haftasına).
/// Çizelge: her madde aynı haftanın aynı gününde kalır (cumartesi maddesi yeni haftanın cumartesisi).
void reanchorWeeks(AppState s, int startDay) {
  final plans = <WeekPlan>[];
  for (final w in [...s.weekPlans]..sort((a, b) => a.start.compareTo(b.start))) {
    final mid = !sameDay(w.from, w.start);
    final st = weekStartOn(startDay, mid ? w.from : w.start);
    plans.removeWhere((x) => sameDay(x.start, st));
    plans.add(WeekPlan(start: st, dailyMinutes: w.dailyMinutes, goals: w.goals, note: w.note, from: mid ? w.from : st));
  }
  s.weekPlans
    ..clear()
    ..addAll(plans);
  for (var i = 0; i < s.sheets.length; i++) {
    final w = s.sheets[i];
    final st = weekStartOn(startDay, w.start);
    if (sameDay(st, w.start)) continue;
    s.sheets[i] = WeekSheet(
      id: w.id,
      start: st,
      goals: w.goals,
      note: w.note,
      items: [for (final x in w.items) x.withDay((addDays(w.start, x.day).weekday - st.weekday + 7) % 7)],
    );
  }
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

  /// Hafta başını değiştirir (1 Pzt … 7 Paz); planlar ve çizelgeler yeni haftalara taşınır.
  void setWeekStartDay(int day) {
    if (day == settings.planDay) return;
    reanchorWeeks(this, day);
    settings.planDay = day;
    notifyChanged();
  }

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
