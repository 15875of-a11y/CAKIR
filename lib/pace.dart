import 'models.dart';
import 'state.dart';

/// Kişisel hız katsayısı: bitirdiğin görevlerde gerçek süre / planlanan süre (medyan).
/// 1,2 → görevlerin planın %20 fazlası sürüyor. En az 3 ölçüm yoksa 1.
double paceFactor(AppState s) {
  final done = [
    for (final t in s.tasks)
      if (t.done && t.minutes > 0 && t.spentSec >= 300 && t.kind != TaskKind.exam) t,
  ]..sort((a, b) => b.date.compareTo(a.date));
  final r = [for (final t in done.take(20)) t.spentSec / 60 / t.minutes]..sort();
  if (r.length < 3) return 1;
  final m = r.length.isOdd ? r[r.length ~/ 2] : (r[r.length ~/ 2 - 1] + r[r.length ~/ 2]) / 2;
  return m.clamp(0.6, 2.0).toDouble();
}

/// Gerçekçi süre: bittiyse gerçekten geçen, değilse plan × kişisel hız.
int realisticMinutes(PlanTask t, double pace) {
  if (t.done && t.spentSec > 0) return (t.spentSec / 60).round();
  return (t.minutes * pace).round();
}

/// Bir adım için süre aralığı (dakika): çok iyi ≤ fast, ideal ≈ ideal, uzun ≥ long.
({int fast, int ideal, int long}) stepRange(int minutes) =>
    (fast: (minutes * 0.75).round().clamp(1, 999), ideal: minutes, long: (minutes * 1.5).round().clamp(2, 999));

String fmtClock(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}
