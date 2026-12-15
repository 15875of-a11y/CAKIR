import 'models.dart';
import 'routine.dart';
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
  final picks = s.picksOn(t0);
  final st = s.pickStats(t0);
  final pdone = picks.where((x) => s.pickDone(x, st)).length;
  final done = tasks.where((t) => t.done).length + pdone;
  final hw = s.homework.where((h) => !h.done && !dayOf(h.due).isAfter(t0)).length;
  final mins = tasks.where((t) => !t.done).fold(0, (a, t) => a + t.minutes) +
      picks.where((x) => !s.pickDone(x, st)).fold<int>(0, (a, x) => a + (x.minutes - st.of(x).minutes).clamp(0, x.minutes).toInt());
  return DayGate(tasks.length + picks.length, done, hw, mins);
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

/// Alarmın açıklaması: o bloğa yerleşen işler (başlık, dakika).
List<(String, int)> planFor(AppState s, AlarmSlot? slot, DateTime day) {
  final flow = buildDayFlow(s, dayOf(day));
  final b = slot?.block;
  if (b != null) {
    for (final it in flow.items) {
      if (identical(it.block, b) || (it.block.start == b.start && it.block.weekday == b.weekday)) {
        return [
          for (final t in it.tasks)
            if (!t.done) (t.title, t.minutes),
        ];
      }
    }
    return const [];
  }
  return [
    for (final it in flow.items)
      for (final t in it.tasks)
        if (!t.done) (t.title, t.minutes),
  ].take(5).toList();
}

/// Saat uygulamasındaki alarmın etiketi: "Çakır • Evde çalışma 3 sa: Çokgenler, Tepkime Hızı"
String clockLabel(AppState s, AlarmSlot a, DateTime day) {
  final b = a.block;
  final head = b == null ? 'Çakır • Çalışma saati' : 'Çakır • ${b.name} ${fmtMinutes(b.length)}';
  final plan = planFor(s, a, day);
  var label = plan.isEmpty ? head : '$head: ${plan.map((e) => e.$1).join(', ')}';
  if (label.length > 90) label = '${label.substring(0, 88)}…';
  return label.replaceAll('|', '/').replaceAll('\n', ' ');
}

/// Önümüzdeki 7 günün alarmları: 'YYYY-AA-GG' → [[dakika, etiket], ...]
Map<String, List<List<Object>>> weekAlarms(AppState s, {DateTime? from}) {
  final d0 = dayOf(from ?? DateTime.now());
  return {
    for (var i = 0; i < 7; i++)
      if (d0.add(Duration(days: i)) case final d)
        d.toIso8601String().substring(0, 10): [
          for (final a in alarmsFor(s, d)) [a.minute, clockLabel(s, a, d)],
        ],
  };
}

/// Kısayollar'a gidecek metin: her satır "SS:DD | etiket".
String clockShortcutText(AppState s, DateTime day) =>
    [for (final a in alarmsFor(s, day)) '${fmtHm(a.minute)} | ${clockLabel(s, a, day)}'].join('\n');

/// "Çakır Alarm" kısayolunun adı.
const clockShortcutName = 'Çakır Alarm';

/// Kısayolu metinle çalıştıran adres; bitince [back] adresine (Çakır'a) geri döner.
Uri clockShortcutUri(String text, {String? back}) {
  final q = StringBuffer('name=${Uri.encodeComponent(clockShortcutName)}&input=text&text=${Uri.encodeComponent(text)}');
  if (back != null) {
    final b = Uri.encodeComponent(back);
    q.write('&x-success=$b&x-cancel=$b&x-error=$b');
  }
  return Uri.parse('shortcuts://x-callback-url/run-shortcut?$q');
}
