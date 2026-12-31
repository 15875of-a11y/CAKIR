import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../lessons.dart';
import '../models.dart';
import '../place.dart';
import '../projections.dart' show subjectsOn, accVerdict, balanceTarget;
import '../sheet.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'stopwatch.dart' show moods, moodNames, ratings;
import 'log_time.dart' show showLogTimeSheet, logCrossesMidnight;
import 'log_edit.dart' show showLogEditSheet;

/// Kayıtların başlangıç–bitiş saatleri. Birlikte kaydedilen bölümler (kronometreden) arka arkaya dizilir.
List<(StudyLog, DateTime, DateTime)> logTimeline(List<StudyLog> logs) {
  final list = [...logs]..sort((a, b) => a.date.compareTo(b.date));
  final out = <(StudyLog, DateTime, DateTime)>[];
  DateTime? nextStart;
  DateTime? nextSaved;
  for (var i = list.length - 1; i >= 0; i--) {
    final l = list[i];
    final together = nextSaved != null && nextSaved.difference(l.date).inMilliseconds.abs() < 2000;
    final end = together ? nextStart! : l.date;
    final start = end.subtract(Duration(minutes: l.minutes));
    out.add((l, start, end));
    nextStart = start;
    nextSaved = l.date;
  }
  return out.reversed.toList();
}

String _hm(DateTime d) => fmtHm(d.hour * 60 + d.minute);

/// Ajanda: o gün ne çalıştın, ne yazdın, nasıl hissettin.
class DayJournal extends StatelessWidget {
  const DayJournal({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final logs = s.logsOn(day);
    final lessons = s.lessonsOn(day);
    var m = 0, q = 0, c = 0, w = 0;
    final moodsOf = <int>[];
    final bySubject = <String, (Color, int)>{};
    for (final l in logs) {
      m += l.minutes;
      q += l.questions;
      c += l.correct;
      w += l.wrong;
      if (l.mood != null && l.mood! >= 1 && l.mood! <= 5) moodsOf.add(l.mood!);
      final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
      final sb = t?.unit.subject ?? (l.subjectId == null ? null : s.curriculum.subjectById[l.subjectId]);
      final k = sb?.fullName ?? 'Diğer';
      final old = bySubject[k];
      bySubject[k] = (sb?.color ?? p.muted, (old?.$2 ?? 0) + l.minutes);
    }
    final mood = moodsOf.isEmpty ? null : (moodsOf.reduce((a, b) => a + b) / moodsOf.length).round();
    final net = c - w / 4;
    final sheet = s.sheets.where((x) => x.contains(day)).firstOrNull;
    final sheetItems = sheet?.itemsOn(daysBetween(sheet.start, dayOf(day))) ?? const <SheetItem>[];
    final rep = sheet == null || sheetItems.isEmpty ? null : sheetReport(s, sheet);

    Widget stat(String v, String label, Color col) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: col)),
            ),
            Text(label, style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
          ]),
        );

    if (logs.isEmpty && lessons.isEmpty && sheetItems.isEmpty) {
      return Panel(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            day.isAfter(today()) ? 'Henüz gelmedi.' : 'Bu güne çalışma kaydı yok.',
            style: TextStyle(color: p.muted),
          ),
        ),
      );
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          stat(m == 0 ? '0 dk' : fmtMinutes(m), 'çalışma', p.success),
          stat(fmtInt(q), 'soru', p.info),
          stat(q == 0 ? '—' : '$c / $w / ${q - c - w}', 'D / Y / B', p.text),
          stat(c + w == 0 ? '—' : net.toStringAsFixed(net == net.roundToDouble() ? 0 : 2).replaceAll('.', ','), 'net', p.accent),
          stat(mood == null ? '—' : moods[mood - 1], mood == null ? 'his' : moodNames[mood - 1], p.text),
        ]),
        if (bySubject.length > 1 && m > 0) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 9,
              child: Row(children: [
                for (final e in bySubject.values)
                  if (e.$2 > 0) Expanded(flex: e.$2, child: Container(color: e.$1)),
              ]),
            ),
          ),
          const SizedBox(height: 5),
          Wrap(spacing: 10, runSpacing: 2, children: [
            for (final e in bySubject.entries)
              if (e.value.$2 > 0)
                Text('${e.key} ${fmtMinutes(e.value.$2)}', style: TextStyle(color: e.value.$1, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
        ],
        if (logs.isNotEmpty) ...[
          const SizedBox(height: 10),
          SubjectRuleChip(day: day),
          const SizedBox(height: 10),
          Text('Ne çalıştın', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .5)),
          const SizedBox(height: 6),
          for (final (l, a, b) in logTimeline(logs)) _Entry(log: l, start: a, end: b),
        ],
        if (sheetItems.isNotEmpty && rep != null) ...[
          const SizedBox(height: 10),
          Text(
            'Dershane çizelgesi: ${sheetItems.where((x) => rep.items[x.id]?.done ?? false).length}/${sheetItems.length}',
            style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .5),
          ),
          const SizedBox(height: 4),
          for (final x in sheetItems)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(children: [
                Icon(
                  (rep.items[x.id]?.done ?? false) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 16,
                  color: (rep.items[x.id]?.done ?? false) ? p.success : p.faint,
                ),
                const SizedBox(width: 6),
                Expanded(child: Text(x.text, style: const TextStyle(fontSize: 13))),
              ]),
            ),
        ],
        if (lessons.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Okul / dershane dersleri: ${lessons.length} • ${fmtMinutes(lessons.fold<int>(0, (a, l) => a + l.minutes))}',
            style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .5),
          ),
          const SizedBox(height: 4),
          for (final l in lessons)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• ${l.subject} (${l.count} ders${l.place == 'dershane' ? ', dershane' : ''})'
                '${l.topic.isNotEmpty ? ' — ${l.topic}' : ''}'
                '${l.rating > 0 ? ' • ${ratingNames[l.rating]}' : ''}'
                '${l.note.isNotEmpty ? ' • ${l.note}' : ''}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ]),
    );
  }
}

/// "Bugün 2/2 ders" — günde en fazla 1-2 ders kuralı.
class SubjectRuleChip extends StatelessWidget {
  const SubjectRuleChip({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final n = subjectsOn(s, day).length;
    final mx = s.settings.maxSubjects;
    if (n == 0) return const SizedBox.shrink();
    final over = n > mx;
    final c = over ? p.danger : p.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.withValues(alpha: .13), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Icon(over ? Icons.warning_amber_rounded : Icons.center_focus_strong_rounded, size: 16, color: c),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            over ? '$n farklı ders: kuralın günde en fazla $mx ders. Dağılma, birini bitir.' : '$n/$mx ders • odaklı gün',
            style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
      ]),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.log, required this.start, required this.end});
  final StudyLog log;
  final DateTime start, end;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final l = log;
    final topic = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
    final subject = topic?.unit.subject ?? (l.subjectId == null ? null : s.curriculum.subjectById[l.subjectId]);
    final color = subject?.color ?? p.muted;
    const kinds = {'video': 'Konu videosu', 'vsoru': 'Videodan soru', 'kitap': 'Kitap / PDF', 'diger': 'Diğer'};
    final blank = l.questions - l.correct - l.wrong;
    final facts = [
      if (kinds[l.kind] != null) kinds[l.kind]!,
      if (l.minutes > 0) fmtMinutes(l.minutes),
      if (l.questions > 0) '${l.questions} soru',
      if (l.correct > 0 || l.wrong > 0) 'D ${l.correct} • Y ${l.wrong}${blank > 0 ? ' • B $blank' : ''}',
      if (l.place.isNotEmpty) placeLabel(l.place),
    ];
    final feel = [
      if (l.mood != null && l.mood! >= 1 && l.mood! <= 5) '${moods[l.mood! - 1]} ${moodNames[l.mood! - 1]}',
      if (l.rating != null && l.rating! >= 1 && l.rating! <= 4) ratings[l.rating! - 1],
    ];
    final cross = logCrossesMidnight(start, end);
    const amber = Color(0xFFF59E0B);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showLogEditSheet(context, l),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 46,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (cross) const Text('önceki gün', style: TextStyle(color: amber, fontSize: 9.5, fontWeight: FontWeight.w800)),
              Text(_hm(start), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: cross ? amber : null)),
              Text(_hm(end), style: TextStyle(color: p.faint, fontSize: 11.5)),
            ]),
          ),
          Container(width: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(topic?.name ?? subject?.fullName ?? 'Serbest çalışma', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              if (topic != null && subject != null) Text(subject.fullName, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
              Text(facts.join(' • '), style: TextStyle(color: p.muted, fontSize: 12.5)),
              if (l.kazanim != null && l.kazanim!.isNotEmpty)
                Text('Kazanım: ${l.kazanim}', style: TextStyle(color: p.faint, fontSize: 11.5)),
              if (feel.isNotEmpty) Text(feel.join(' • '), style: TextStyle(color: p.text, fontSize: 12.5)),
              if (l.note.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                  decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(10)),
                  child: Text(l.note, style: const TextStyle(fontSize: 13, height: 1.35, fontStyle: FontStyle.italic)),
                ),
              if (cross)
                InkWell(
                  onTap: () => showLogTimeSheet(context, l),
                  child: const Padding(
                    padding: EdgeInsets.only(top: 3),
                    child: Text('Önceki gün başlamış, hepsi bu güne yazılmış • dokun: gece yarısından böl',
                        style: TextStyle(color: amber, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
          ),
          IconButton(
            tooltip: 'Düzenle (saat, konu, soru)',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.edit_rounded, size: 18, color: p.accent),
            onPressed: () => showLogEditSheet(context, l),
          ),
        ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ay takvimi: hangi gün ne kadar çalıştın
// ---------------------------------------------------------------------------

Future<DateTime?> showJournalCalendar(BuildContext context, DateTime selected) => showDialog<DateTime>(
      context: context,
      builder: (_) => AppScope(state: AppScope.read(context), child: _MonthDialog(selected: selected)),
    );

class _MonthDialog extends StatefulWidget {
  const _MonthDialog({required this.selected});
  final DateTime selected;

  @override
  State<_MonthDialog> createState() => _MonthDialogState();
}

class _MonthDialogState extends State<_MonthDialog> {
  late DateTime month = DateTime(widget.selected.year, widget.selected.month);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final lead = month.weekday - 1;
    final mins = <int, int>{};
    var total = 0;
    for (final l in s.logs) {
      if (l.date.year == month.year && l.date.month == month.month) {
        mins[l.date.day] = (mins[l.date.day] ?? 0) + l.minutes;
        total += l.minutes;
      }
    }
    final maxM = mins.values.fold<int>(60, (a, b) => a > b ? a : b);
    final t0 = today();
    const months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              IconButton(
                onPressed: () => setState(() => month = DateTime(month.year, month.month - 1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Column(children: [
                  Text('${months[month.month - 1]} ${month.year}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('Toplam ${fmtMinutes(total)} • ${mins.length} gün çalıştın', style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
              ),
              IconButton(
                onPressed: DateTime(month.year, month.month + 1).isAfter(t0) ? null : () => setState(() => month = DateTime(month.year, month.month + 1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              for (final d in const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'])
                Expanded(child: Text(d, textAlign: TextAlign.center, style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                for (var d = 1; d <= days; d++)
                  () {
                    final date = DateTime(month.year, month.month, d);
                    final v = mins[d] ?? 0;
                    final sel = sameDay(date, widget.selected);
                    final future = date.isAfter(t0);
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.pop(context, date),
                      child: Container(
                        decoration: BoxDecoration(
                          color: v == 0 ? p.card : p.success.withValues(alpha: 0.18 + 0.67 * (v / maxM).clamp(0.0, 1.0)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: sel ? p.accent : (sameDay(date, t0) ? p.text : p.border), width: sel ? 2 : 1),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('$d', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: future ? p.faint : p.text)),
                          if (v > 0)
                            Text(v >= 60 ? '${(v / 60).toStringAsFixed(1).replaceAll('.', ',')}s' : '${v}dk',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: p.text)),
                        ]),
                      ),
                    );
                  }(),
              ],
            ),
          ])),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Soru tablosu: gün / hafta / ay — hangi konudan kaç soru, doğru yüzdesi
// ---------------------------------------------------------------------------

class _Agg {
  int q = 0, c = 0, w = 0, m = 0;
  int get b => math.max(0, q - c - w);
  void add(StudyLog l) {
    q += l.questions;
    c += l.correct;
    w += l.wrong;
    m += l.minutes;
  }
}

/// (başlangıç, bitiş dahil) aralığı: 0 gün, 1 hafta (hafta başı ayarından: [weekStart], 1 Pzt … 7 Paz), 2 ay.
(DateTime, DateTime) tableRange(DateTime day, int mode, {int weekStart = DateTime.monday}) {
  final d = dayOf(day);
  final ws = addDays(d, -((d.weekday - weekStart + 7) % 7));
  return switch (mode) {
    0 => (d, d),
    1 => (ws, addDays(ws, 6)),
    _ => (DateTime(d.year, d.month), DateTime(d.year, d.month + 1, 0)),
  };
}

class StudyTable extends StatefulWidget {
  const StudyTable({super.key, required this.day});
  final DateTime day;

  @override
  State<StudyTable> createState() => _StudyTableState();
}

class _StudyTableState extends State<StudyTable> {
  int mode = 1;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final (from, to) = tableRange(widget.day, mode, weekStart: s.settings.planDay);
    final bySub = <String, _Agg>{};
    final byTopic = <String, Map<String, _Agg>>{};
    final subColor = <String, Color>{};
    final total = _Agg();
    for (final l in s.logs) {
      final d = dayOf(l.date);
      if (d.isBefore(from) || d.isAfter(to)) continue;
      final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
      final sb = t?.unit.subject ?? (l.subjectId == null ? null : s.curriculum.subjectById[l.subjectId]);
      final sk = sb?.fullName ?? 'Diğer';
      subColor[sk] = sb?.color ?? p.muted;
      (bySub[sk] ??= _Agg()).add(l);
      ((byTopic[sk] ??= {})[t?.name ?? 'Genel (konu seçilmedi)'] ??= _Agg()).add(l);
      total.add(l);
    }
    final subs = bySub.keys.toList()..sort((a, b) => bySub[b]!.q.compareTo(bySub[a]!.q));
    const months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    final title = switch (mode) {
      0 => '${from.day} ${months[from.month - 1]}',
      1 => '${from.day} ${months[from.month - 1]} – ${to.day} ${months[to.month - 1]}',
      _ => '${months[from.month - 1]} ${from.year}',
    };

    Widget pct(_Agg a) {
      if (a.q == 0 || a.c + a.w == 0) return Text('—', textAlign: TextAlign.right, style: TextStyle(color: p.faint));
      final v = a.c / a.q;
      final (_, lv) = accVerdict(v);
      final col = switch (lv) { 3 => p.success, 2 => const Color(0xFF84CC16), 1 => const Color(0xFFF59E0B), _ => p.danger };
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: col.withValues(alpha: .16), borderRadius: BorderRadius.circular(6)),
          child: Text('%${(v * 100).round()}', style: TextStyle(color: col, fontWeight: FontWeight.w900, fontSize: 12.5)),
        ),
      );
    }

    TableRow row(String name, _Agg a, {bool head = false, bool bold = false, Color? color, bool sub = false}) {
      TextStyle st([Color? c]) => TextStyle(
            fontSize: head ? 11 : 12.5,
            fontWeight: head || bold ? FontWeight.w800 : FontWeight.w500,
            color: c ?? (head ? p.muted : p.text),
          );
      Widget num(String v, [Color? c]) => Text(v, textAlign: TextAlign.right, style: st(c));
      return TableRow(
        decoration: sub ? BoxDecoration(color: (color ?? p.muted).withValues(alpha: .10)) : null,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(sub || head || bold ? 6 : 16, 6, 4, 6),
            child: Text(name, style: st(sub ? color : null), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          if (head) ...[
            for (final h in const ['Soru', 'D', 'Y', 'B', '%']) Padding(padding: const EdgeInsets.fromLTRB(2, 6, 6, 6), child: num(h)),
          ] else ...[
            Padding(padding: const EdgeInsets.fromLTRB(2, 6, 6, 6), child: num('${a.q}')),
            Padding(padding: const EdgeInsets.fromLTRB(2, 6, 6, 6), child: num('${a.c}', p.success)),
            Padding(padding: const EdgeInsets.fromLTRB(2, 6, 6, 6), child: num('${a.w}', p.danger)),
            Padding(padding: const EdgeInsets.fromLTRB(2, 6, 6, 6), child: num('${a.b}', p.faint)),
            Padding(padding: const EdgeInsets.fromLTRB(2, 4, 6, 4), child: pct(a)),
          ],
        ],
      );
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Soru tablosu', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 0, label: Text('Gün')),
              ButtonSegment(value: 1, label: Text('Hafta')),
              ButtonSegment(value: 2, label: Text('Ay')),
            ],
            selected: {mode},
            onSelectionChanged: (v) => setState(() => mode = v.first),
          ),
        ]),
        const SizedBox(height: 4),
        Text('$title • ${fmtMinutes(total.m)} çalışma', style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(height: 8),
        if (subs.isEmpty)
          Padding(padding: const EdgeInsets.all(8), child: Text('Bu aralıkta kayıt yok.', style: TextStyle(color: p.muted)))
        else
          Table(
            columnWidths: const {
              0: FlexColumnWidth(),
              1: FixedColumnWidth(48),
              2: FixedColumnWidth(38),
              3: FixedColumnWidth(38),
              4: FixedColumnWidth(36),
              5: FixedColumnWidth(54),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(horizontalInside: BorderSide(color: p.border.withValues(alpha: .6))),
            children: [
              row('Ders / konu', _Agg(), head: true),
              for (final sk in subs) ...[
                row('$sk • ${fmtMinutes(bySub[sk]!.m)}', bySub[sk]!, bold: true, sub: true, color: subColor[sk]),
                for (final e in (byTopic[sk]!.entries.toList()..sort((a, b) => b.value.q.compareTo(a.value.q)))) row(e.key, e.value),
              ],
              row('TOPLAM', total, bold: true),
            ],
          ),
        if (total.m > 0) ...[const SizedBox(height: 12), _Balance(minutes: total.m, q: total.q, c: total.c, w: total.w)],
      ]),
    );
  }
}


/// Konu–soru dengesi: bu aralıkta ne yaptın, optimum ne.
class _Balance extends StatelessWidget {
  const _Balance({required this.minutes, required this.q, required this.c, required this.w});
  final int minutes, q, c, w;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = balanceTarget(s);
    final hours = minutes / 60;
    final qMin = math.min(minutes.toDouble(), q * 1.5);
    final myQ = minutes == 0 ? 0.0 : qMin / minutes;
    final want = b.questionsFor(hours);
    final acc = q == 0 ? null : c / q;
    const amber = Color(0xFFF59E0B);
    Widget split(String label, double qs, Color col) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            SizedBox(width: 62, child: Text(label, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 16,
                  child: Row(children: [
                    if (qs < 1) Expanded(flex: ((1 - qs) * 100).round().clamp(1, 100), child: Container(color: p.info, alignment: Alignment.center,
                        child: Text('konu %${((1 - qs) * 100).round()}', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF))))),
                    if (qs > 0) Expanded(flex: (qs * 100).round().clamp(1, 100), child: Container(color: col, alignment: Alignment.center,
                        child: Text('soru %${(qs * 100).round()}', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF000000))))),
                  ]),
                ),
              ),
            ),
          ]),
        );
    final okQ = q >= want * .85;
    final okA = acc != null && acc >= b.accTarget;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Konu–soru dengesi', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))),
          Text(b.phase, style: TextStyle(color: p.muted, fontSize: 11.5)),
        ]),
        const SizedBox(height: 8),
        split('Senin', myQ, okQ ? p.success : amber),
        split('Optimum', b.questionShare, p.success),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: _Mini(
              label: '${fmtMinutes(minutes)} için soru',
              value: '$q / $want',
              ok: okQ,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Mini(
              label: 'doğru oranı (hedef %${(b.accTarget * 100).round()})',
              value: acc == null ? '—' : '%${(acc * 100).round()}',
              ok: okA,
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          'Ölçü: toplam saatin başına ~${b.qPerHour.round()} soru (200 saat → ~${fmtInt(b.questionsFor(200))} soru). '
          'Soru başına ~1,5 dk sayıldı (TYT\'de 120 soru 165 dk). ${b.accNote}',
          style: TextStyle(color: p.faint, fontSize: 10.5, height: 1.35),
        ),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.ok});
  final String label, value;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = ok ? p.success : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 16)),
        Text(label, style: TextStyle(color: p.muted, fontSize: 11)),
      ]),
    );
  }
}
