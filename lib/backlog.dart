import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Biriken işler: geçmiş günlerden kalan görevler, zamanı gelen tekrarlar, geciken ödevler.
class Backlog {
  Backlog({required this.missed, required this.reviews, required this.lateHomework, required this.todayLeft});

  /// Geçmiş günlerde yapılmamış görevler (en eskisi önce).
  final List<PlanTask> missed;

  /// Tekrar zamanı gelmiş ya da geçmiş konular.
  final List<Topic> reviews;

  /// Teslim günü geçmiş ödevler.
  final List<Homework> lateHomework;

  /// Bugünün henüz yapılmamış görevleri.
  final List<PlanTask> todayLeft;

  int get missedMinutes => missed.fold(0, (a, t) => a + t.minutes);
  int get todayMinutes => todayLeft.fold(0, (a, t) => a + t.minutes);
  bool get isEmpty => missed.isEmpty && reviews.isEmpty && lateHomework.isEmpty;
  int get count => missed.length + reviews.length + lateHomework.length;

  /// Ders bazında biriken dakika (çoktan aza).
  List<(String subjectId, int minutes, int tasks)> bySubject() {
    final m = <String, (int, int)>{};
    for (final t in missed) {
      final k = t.subjectId ?? '';
      final v = m[k] ?? (0, 0);
      m[k] = (v.$1 + t.minutes, v.$2 + 1);
    }
    final out = [for (final e in m.entries) (e.key, e.value.$1, e.value.$2)];
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  /// Kaç güne bölmek mantıklı: günlük ek yük en fazla ~1 saat olsun.
  int suggestedDays() {
    final mins = missedMinutes;
    if (mins <= 60) return 1;
    return (mins / 60).ceil().clamp(2, 7);
  }
}

Backlog backlogOf(AppState s) {
  final t0 = today();
  final missed = [
    for (final t in s.tasks)
      if (!t.done && t.date.isBefore(t0) && t.kind != TaskKind.exam && s.taskVisible(t)) t,
  ]..sort((a, b) => a.date.compareTo(b.date));
  return Backlog(
    missed: missed,
    reviews: s.dueReviews(t0),
    lateHomework: [for (final h in s.homework) if (!h.done && h.due.isBefore(t0)) h],
    todayLeft: [for (final t in s.tasksOn(t0)) if (!t.done) t],
  );
}

/// Biriken görevleri bugünden başlayarak [days] güne dağıtır: her gün en az yüklü
/// güne bir sonraki görev eklenir (en eski görev önce). Uygulanmadan önizleme verir.
List<(DateTime day, List<PlanTask> tasks)> splitPlan(AppState s, List<PlanTask> missed, int days) {
  final t0 = today();
  final load = <int>[
    for (var i = 0; i < days; i++) s.tasksOn(addDays(t0, i)).where((t) => !t.done).fold(0, (a, t) => a + t.minutes),
  ];
  final out = [for (var i = 0; i < days; i++) (addDays(t0, i), <PlanTask>[])];
  for (final t in missed) {
    var best = 0;
    for (var i = 1; i < days; i++) {
      if (load[i] < load[best]) best = i;
    }
    out[best].$2.add(t);
    load[best] += t.minutes == 0 ? 20 : t.minutes;
  }
  return out;
}
