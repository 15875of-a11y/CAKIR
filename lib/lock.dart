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

/// Günün bir alarmı: genel çalışma alarmı ya da haftalık programdaki bir blok.
class AlarmSlot {
  AlarmSlot(this.minute, this.title, {this.block});
  final int minute;
  final String title;
  final RoutineBlock? block;

  bool get isStudy => block == null || isStudyBlock(block!.kind);

  /// Susturmak için yazılacak kelime.
  String get word => isStudy ? 'oturuyorum' : 'hazırım';

  /// "Evde: ödev + soru • 16:00–18:00 • 2 sa"
  String get detail {
    final b = block;
    if (b == null) return 'Çalışma saati';
    return '${blockLabels[b.kind]} • ${fmtHm(b.start)}–${fmtHm(b.end)} • ${fmtMinutes(b.length)}';
  }
}

/// Bir günün alarmları (saat sırasıyla).
List<AlarmSlot> alarmsFor(AppState s, DateTime day) {
  final out = <int, AlarmSlot>{};
  if (s.settings.alarmOn) {
    final m = alarmMinuteFor(s, day);
    if (m != null) out[m] = AlarmSlot(m, 'Çalışma saati');
  }
  for (final b in s.blocksOn(day.weekday)) {
    if (b.alarm) out[b.start] = AlarmSlot(b.start, b.name, block: b);
  }
  return out.values.toList()..sort((a, b) => a.minute.compareTo(b.minute));
}

/// Şu an çalması gereken (saati gelmiş, 2 saat geçmemiş) en son alarm.
AlarmSlot? currentSlot(AppState s, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final cur = n.hour * 60 + n.minute;
  AlarmSlot? hit;
  for (final a in alarmsFor(s, n)) {
    if (a.minute <= cur && cur < a.minute + 120) hit = a;
  }
  return hit;
}

/// Bu alarm için "oturuyorum" denildi mi.
bool satFor(AppState s, AlarmSlot a, {DateTime? now}) {
  final at = s.settings.sitAt;
  final n = now ?? DateTime.now();
  if (at == null || !sameDay(at, n)) return false;
  return at.hour * 60 + at.minute >= a.minute - 30;
}

/// Şu anki alarm susturuldu mu (alarm yoksa evet).
bool satToday(AppState s) {
  final a = currentSlot(s);
  return a == null || satFor(s, a);
}

/// Alarm şu an çalmalı mı: saati geldi, 2 saat geçmedi, susturulmadı.
bool alarmDue(AppState s, {DateTime? now}) {
  final a = currentSlot(s, now: now);
  return a != null && !satFor(s, a, now: now);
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
  return n == 'oturuyorum' || n == 'tamam oturuyorum' || n == 'oturdum' || n == 'hazirim' || n == 'tamam hazirim';
}
