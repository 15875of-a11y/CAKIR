import '../util.dart';

/// Otomatik takipte izlenen uygulama (deneme: tek uygulama).
const trackedApp = 'Notes+';

/// Kısayollardan gelen tek kayıt: uygulama açıldı / kapandı.
class AppEvent {
  AppEvent({required this.app, required this.open, required this.at});
  final String app;
  final bool open;
  final DateTime at;

  factory AppEvent.fromJson(Map<String, dynamic> j) => AppEvent(
        app: (j['app'] ?? '') as String,
        open: j['kind'] == 'open',
        at: DateTime.parse(j['at'] as String).toLocal(),
      );
}

/// Bir çalışma aralığı (uygulama açık kaldığı süre).
class UsageSpan {
  UsageSpan(this.app, this.start, this.end, {this.live = false, this.capped = false});
  final String app;
  final DateTime start;
  DateTime end;
  final bool live; // hâlâ açık
  final bool capped; // kapanış kaydı yoktu, süre tahmini kesildi
  int get seconds => end.difference(start).inSeconds;
  int get minutes => (seconds / 60).round();
}

/// Açılış/kapanış kayıtlarını aralıklara çevirir.
/// * Kapanışsız açılış: [maxSpan] ile sınırlanır (hâlâ açıksa "şu an" sayılır).
/// * [mergeGap]'ten kısa kesintiler (bölünmüş ekran titremesi) birleştirilir.
/// * 30 saniyeden kısa aralıklar atılır.
List<UsageSpan> buildSpans(
  List<AppEvent> events,
  DateTime now, {
  Duration mergeGap = const Duration(minutes: 2),
  Duration maxSpan = const Duration(hours: 4),
}) {
  final byApp = <String, List<AppEvent>>{};
  for (final e in events) {
    (byApp[e.app] ??= []).add(e);
  }
  final out = <UsageSpan>[];
  for (final entry in byApp.entries) {
    final evs = [...entry.value]..sort((a, b) => a.at.compareTo(b.at));
    final spans = <UsageSpan>[];
    DateTime? start;
    void closeAt(DateTime end, {bool live = false}) {
      final s = start!;
      var capped = false;
      if (end.difference(s) > maxSpan) {
        end = s.add(maxSpan);
        capped = true;
        live = false;
      }
      spans.add(UsageSpan(entry.key, s, end, live: live, capped: capped));
      start = null;
    }

    for (final e in evs) {
      if (e.open) {
        // Kapanışı gelmemiş eski açılış: arada uzun boşluk varsa onu kapat.
        if (start != null && e.at.difference(start!) > maxSpan) closeAt(start!.add(maxSpan));
        start ??= e.at;
      } else if (start != null) {
        closeAt(e.at);
      }
    }
    if (start != null) closeAt(now, live: true);

    // Kısa kesintileri birleştir.
    for (final s in spans) {
      final last = out.isNotEmpty && out.last.app == entry.key ? out.last : null;
      if (last != null && !last.live && s.start.difference(last.end) <= mergeGap) {
        out[out.length - 1] = UsageSpan(entry.key, last.start, s.end, live: s.live, capped: last.capped || s.capped);
      } else {
        out.add(s);
      }
    }
  }
  out.removeWhere((s) => s.seconds < 30 && !s.live);
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

/// Tek günün özeti.
class DayUsage {
  DayUsage(this.day, this.spans);
  final DateTime day;
  final List<UsageSpan> spans;

  int get minutes => (spans.fold(0, (a, s) => a + s.seconds) / 60).round();
  int get sessions => spans.length;
  DateTime? get first => spans.isEmpty ? null : spans.first.start;
  DateTime? get last => spans.isEmpty ? null : spans.last.end;
  int get longest => spans.fold(0, (a, s) => s.minutes > a ? s.minutes : a);

  /// Aralıklar arasındaki aralar (dakika).
  List<int> get breaks => [
        for (var i = 1; i < spans.length; i++) (spans[i].start.difference(spans[i - 1].end).inSeconds / 60).round(),
      ];
}

DayUsage usageOn(List<UsageSpan> spans, DateTime day) =>
    DayUsage(day, [for (final s in spans) if (sameDay(s.start, day)) s]);

/// Son [days] günün dakikaları (en eski → bugün).
List<int> dailyUsageMinutes(List<UsageSpan> spans, DateTime now, {int days = 7}) {
  final d0 = dayOf(now);
  return [for (var i = days - 1; i >= 0; i--) usageOn(spans, addDays(d0, -i)).minutes];
}
