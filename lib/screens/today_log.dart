import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

/// "Bugün yaptıkların": plan dışı da olsa bugün girilen tüm çalışmalar ve toplamları.
class TodayDoneCard extends StatelessWidget {
  const TodayDoneCard({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final logs = s.logsOn(day);
    var q = 0, m = 0, c = 0, w = 0;
    for (final l in logs) {
      q += l.questions;
      m += l.minutes;
      c += l.correct;
      w += l.wrong;
    }
    final doneTasks = s.tasksOn(day).where((t) => t.done).length;

    Widget total(String label, String value, Color color) => Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              total('soru', fmtInt(q), p.info),
              total('çalışma', m == 0 ? '0 dk' : fmtMinutes(m), p.success),
              total('D / Y', q == 0 ? '—' : '$c / $w', p.text),
              total('görev', '$doneTasks', p.accent),
            ],
          ),
          const SizedBox(height: 12),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Bugün henüz kayıt yok. Plandakini yapmak zorunda değilsin: '
                'ne çalıştıysan aşağıdan ekle, buraya ve istatistiklere yazılır.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
              ),
            )
          else
            for (final l in logs) _LogRow(log: l),
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            onPressed: () => showFreeLogSheet(context, day: day),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Kendi çalışmamı ekle'),
          ),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log});
  final StudyLog log;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final topic = log.topicId == null ? null : s.curriculum.topicById[log.topicId];
    final subject = topic?.unit.subject ?? (log.subjectId == null ? null : s.curriculum.subjectById[log.subjectId]);
    final color = subject?.color ?? p.muted;
    final parts = [
      if (log.questions > 0) '${log.questions} soru',
      if (log.minutes > 0) fmtMinutes(log.minutes),
      if (log.correct > 0 || log.wrong > 0) 'D ${log.correct} / Y ${log.wrong}',
    ];
    final time = fmtHm(log.date.hour * 60 + log.date.minute);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic?.name ?? subject?.fullName ?? 'Serbest çalışma',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                Text(
                  [if (topic != null && subject != null) subject.fullName, ...parts, time].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Kaydı sil',
            icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
            onPressed: () {
              s.removeLog(log.id);
              toast(context, 'Kayıt silindi');
            },
          ),
        ],
      ),
    );
  }
}

/// Plandan bağımsız çalışma kaydı: ders (+ isteğe bağlı konu), soru, süre, doğru/yanlış.
Future<void> showFreeLogSheet(BuildContext context, {required DateTime day}) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(
    state: AppScope.read(context),
    child: _FreeLogSheet(day: day),
  ),
);

class _FreeLogSheet extends StatefulWidget {
  const _FreeLogSheet({required this.day});
  final DateTime day;

  @override
  State<_FreeLogSheet> createState() => _FreeLogSheetState();
}

class _FreeLogSheetState extends State<_FreeLogSheet> {
  String? subjectId;
  String? topicId;
  int q = 0, m = 0, c = 0, w = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subjects = [for (final e in s.curriculum.exams) ...s.visibleSubjects(e)];
    final subject = subjectId == null ? null : s.curriculum.subjectById[subjectId];
    final topics = subject == null ? const <Topic>[] : subject.topics.toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Bugün ne çalıştın?', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Plana uymak zorunda değil. Girdiğin her şey bugünün toplamına yazılır.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: subjectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ders'),
                items: [
                  for (final sb in subjects)
                    DropdownMenuItem(
                      value: sb.id,
                      child: Text(sb.fullName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() {
                  subjectId = v;
                  topicId = null;
                }),
              ),
              if (topics.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  key: ValueKey(subjectId),
                  initialValue: topicId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Konu (isteğe bağlı)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Karışık / genel')),
                    for (final t in topics)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text('${t.code}  ${t.name}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => topicId = v),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Stepper2(label: 'Soru', value: q, step: 5, onChanged: (v) => setState(() => q = v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stepper2(label: 'Süre', value: m, step: 5, onChanged: (v) => setState(() => m = v)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Stepper2(
                      label: 'Doğru',
                      value: c,
                      color: p.success,
                      max: q - w,
                      onChanged: (v) => setState(() => c = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stepper2(
                      label: 'Yanlış',
                      value: w,
                      color: p.danger,
                      max: q - c,
                      onChanged: (v) => setState(() => w = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: (q == 0 && m == 0)
                    ? null
                    : () {
                        final now = DateTime.now();
                        final when = sameDay(widget.day, now)
                            ? now
                            : DateTime(widget.day.year, widget.day.month, widget.day.day, 20);
                        s.addLog(
                          StudyLog(
                            id: newId(),
                            date: when,
                            topicId: topicId,
                            subjectId: subjectId,
                            minutes: m,
                            questions: q,
                            correct: c.clamp(0, q),
                            wrong: w.clamp(0, q),
                          ),
                        );
                        if (topicId != null && s.statusOf(topicId!) == TopicStatus.none) {
                          s.setStatus(topicId!, TopicStatus.studying);
                        }
                        Navigator.pop(context);
                        toast(context, 'Bugüne eklendi');
                      },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
