import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../place.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'today_log.dart';

/// "Okulda yaptıkların": derslerde, boş derste, teneffüste çözdüklerin.
/// Günün büyük kısmı okulda geçiyor; orada yaptığın her soru eve kalan yükü azaltır.
class SchoolDayCard extends StatelessWidget {
  const SchoolDayCard({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final all = s.logsOn(day);
    final school = [for (final l in all) if (l.place == 'okul') l];
    final sm = school.fold<int>(0, (a, l) => a + l.minutes);
    final sq = school.fold<int>(0, (a, l) => a + l.questions);
    final lm = s.settings.lessonMin;

    // Yerlere göre bugün
    final byPlace = <String, int>{};
    for (final l in all) {
      final k = l.place.isEmpty ? '' : l.place;
      byPlace[k] = (byPlace[k] ?? 0) + l.minutes;
    }
    final totalMin = byPlace.values.fold<int>(0, (a, b) => a + b);

    // Bu hafta okulda
    final ws = addDays(dayOf(day), -(day.weekday - 1));
    var wm = 0, wq = 0;
    for (final l in s.logs) {
      if (l.place != 'okul') continue;
      final d = dayOf(l.date);
      if (d.isBefore(ws) || d.isAfter(dayOf(day))) continue;
      wm += l.minutes;
      wq += l.questions;
    }

    Widget stat(String v, String label, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
            ),
            Text(label, style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
          ]),
        );

    const colors = {'okul': Color(0xFFF59E0B), 'ev': Color(0xFF60A5FA), 'dershane': Color(0xFFA78BFA), 'kurs': Color(0xFF34D399), 'kutuphane': Color(0xFFF472B6), '': Color(0xFF64748B)};

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            stat(sm == 0 ? '0 dk' : fmtMinutes(sm), 'okulda çalışma', const Color(0xFFF59E0B)),
            stat('$sq', 'soru', p.info),
            stat(sm == 0 ? '—' : '≈ ${(sm / lm).toStringAsFixed(sm % lm == 0 ? 0 : 1).replaceAll('.', ',')}', 'ders', p.text),
          ]),
          if (totalMin > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(children: [
                  for (final e in byPlace.entries)
                    if (e.value > 0) Expanded(flex: e.value, child: Container(color: colors[e.key] ?? p.muted)),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 12, runSpacing: 4, children: [
              for (final e in byPlace.entries)
                if (e.value > 0)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: colors[e.key], shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    Text('${e.key.isEmpty ? 'Yer yok' : placeOf(e.key)!.label} ${fmtMinutes(e.value)}',
                        style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
                  ]),
            ]),
          ],
          const SizedBox(height: 12),
          if (school.isEmpty)
            Text(
              'Önemsiz derslerde, boş derste, teneffüste çözdüklerini söyle: "okulda 2 ders geometri çözdüm" yeter. '
              'Süreyi ders sayısından, soruyu test sayısından ben hesaplarım. Okulda yaptığın her şey eve daha az iş bırakır.',
              style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
            )
          else
            for (final l in school) _SchoolRow(log: l),
          if (wm > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Bu hafta okulda: ${fmtMinutes(wm)} • $wq soru',
                  style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => showDictationSheet(context, done: true, day: day, place: 'okul'),
                icon: const Icon(Icons.mic_rounded),
                label: const Text('Okulda ne yaptın?'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: () => showFreeLogSheet(context, day: day, place: 'okul', title: 'Okulda ne çalıştın?'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Elle'),
            ),
          ]),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                const opts = [30, 35, 40, 45, 50];
                final i = opts.indexOf(lm);
                final next = opts[(i + 1) % opts.length];
                s.updateSettings((x) => x.lessonMin = next);
                toast(context, '1 ders = $next dk');
              },
              icon: Icon(Icons.timer_outlined, size: 16, color: p.muted),
              label: Text('1 ders = $lm dk (değiştir)', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SchoolRow extends StatelessWidget {
  const _SchoolRow({required this.log});
  final StudyLog log;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final topic = log.topicId == null ? null : s.curriculum.topicById[log.topicId];
    final subject = topic?.unit.subject ?? (log.subjectId == null ? null : s.curriculum.subjectById[log.subjectId]);
    final label = topic?.name ?? (log.note.split(' • ').first.isNotEmpty && !RegExp(r'^\d').hasMatch(log.note) ? log.note.split(' • ').first : null) ?? subject?.fullName ?? 'Serbest çalışma';
    final info = [
      if (subject != null && label != subject.fullName) subject.fullName,
      if (log.questions > 0) '${log.questions} soru',
      if (log.minutes > 0) fmtMinutes(log.minutes),
      if (RegExp(r'\d+ ders').hasMatch(log.note)) RegExp(r'\d+ ders').firstMatch(log.note)!.group(0)!,
      if (log.correct > 0 || log.wrong > 0) 'D ${log.correct} / Y ${log.wrong}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Container(width: 4, height: 32, decoration: BoxDecoration(color: subject?.color ?? p.muted, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            Text(info.join(' • '), style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ),
        IconButton(
          tooltip: 'Sil',
          icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
          onPressed: () {
            s.removeLog(log.id);
            toast(context, 'Kayıt silindi');
          },
        ),
      ]),
    );
  }
}
