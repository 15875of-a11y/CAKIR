import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Günün kilidi: bugünkü görevler + bugün teslim ödevler bitmeden kilit kalkmaz.
class DayGate {
  DayGate(this.total, this.done, this.homeworkLeft, this.minutesLeft);
  final int total, done, homeworkLeft, minutesLeft;
  int get left => total - done + homeworkLeft;
  bool get open => left <= 0;
  double get progress => total + homeworkLeft == 0 ? 1 : done / (total + homeworkLeft);
}

DayGate gateOf(AppState s) {
  final t0 = today();
  final tasks = s.tasksOn(t0);
  final done = tasks.where((t) => t.done).length;
  final hw = s.homework.where((h) => !h.done && !dayOf(h.due).isAfter(t0)).length;
  final mins = tasks.where((t) => !t.done).fold(0, (a, t) => a + t.minutes);
  return DayGate(tasks.length, done, hw, mins);
}

/// Bugünün alarm saati (gece yarısından dakika): elle ayarlanan ya da rutindeki ilk çalışma bloğu.
int? alarmMinuteFor(AppState s, DateTime day) {
  final custom = s.settings.alarmTimes[day.weekday];
  if (custom != null) return custom < 0 ? null : custom;
  final study = [
    for (final b in s.blocksOn(day.weekday))
      if (isStudyBlock(b.kind)) b,
  ]..sort((a, b) => a.start.compareTo(b.start));
  return study.isEmpty ? null : study.first.start;
}

/// Bugün alarmdan sonra "oturdum" denildi mi.
bool satToday(AppState s) {
  final at = s.settings.sitAt;
  if (at == null) return false;
  final now = DateTime.now();
  if (!sameDay(at, now)) return false;
  final m = alarmMinuteFor(s, now);
  if (m == null) return true;
  return at.hour * 60 + at.minute >= m - 30;
}

/// Alarm şu an çalmalı mı: saati geldi, 2 saat geçmedi, oturulmadı.
bool alarmDue(AppState s, {DateTime? now}) {
  if (!s.settings.alarmOn) return false;
  final n = now ?? DateTime.now();
  final m = alarmMinuteFor(s, n);
  if (m == null) return false;
  final cur = n.hour * 60 + n.minute;
  return cur >= m && cur < m + 120 && !satToday(s);
}

/// "oturuyorum" yazıldı mı (büyük/küçük harf ve Türkçe karakter farkı önemsiz).
bool isSitWord(String v) {
  final n = v
      .trim()
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z ]'), '');
  return n == 'oturuyorum' || n == 'tamam oturuyorum' || n == 'oturdum';
}
