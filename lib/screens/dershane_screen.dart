import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../routine.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'plotter_sheet.dart';
import 'routine_screen.dart';

void openDershaneScreen(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DershaneScreen()));

List<Subject> _subjects(AppState s) => [
      for (final e in s.curriculum.exams)
        if (e.id == 'tyt' || s.settings.field != 'DİL') ...s.visibleSubjects(e),
    ];

class DershaneScreen extends StatelessWidget {
  const DershaneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = weekQuestions(s);
    final pending = [for (final h in s.homework) if (!h.done) h];
    final done = [for (final h in s.homework.reversed) if (h.done) h].take(8).toList();
    final t0 = today();
    final coach = [for (final b in s.routine) if (b.kind == BlockKind.coach) b];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dershane'),
        actions: [
          IconButton(
            tooltip: 'Haftalık program',
            icon: const Icon(Icons.view_week_rounded),
            onPressed: () => openRoutineScreen(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showLogQuestionsSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Soru ekle'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 100),
            children: [
              WeekQuestionsCard(week: w, expanded: true),
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Derslere göre',
                              style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: weekQuestionsText(s, w)));
                            toast(context, 'Haftalık özet kopyalandı — listeye yaz ya da koçuna gönder');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Özeti kopyala'),
                        ),
                      ],
                    ),
                    if (w.bySubject.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('Bu hafta henüz soru girilmedi.', style: TextStyle(color: p.muted)),
                      )
                    else
                      for (final e in (w.bySubject.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Text(subjectName(s, e.key),
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                              ),
                              Expanded(
                                flex: 4,
                                child: Bar(value: w.total == 0 ? 0 : e.value / w.total, color: p.info),
                              ),
                              SizedBox(
                                width: 48,
                                child: Text('${e.value}',
                                    textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                        ),
                    if (w.correct + w.wrong > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Doğru ${w.correct} • Yanlış ${w.wrong} • isabet %${(100 * w.correct / (w.correct + w.wrong)).round()}',
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
              ),
              SectionTitle(
                'Ödevler',
                trailing: TextButton.icon(
                  onPressed: () => openHomeworkEditor(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Ödev ekle'),
                ),
              ),
              if (pending.isEmpty)
                Panel(
                  child: EmptyState(
                    icon: Icons.assignment_turned_in_rounded,
                    title: 'Bekleyen ödev yok',
                    message: coach.isEmpty
                        ? 'Koçun ödev verince buraya ekle; ÇAKIR teslim gününe kadar her güne pay edip akışına koyar.'
                        : 'Koçluk görüşmesi ${trWeekdays[coach.first.weekday - 1]} ${fmtHm(coach.first.start)}. '
                            'Verilen ödevleri buraya ekle; teslim gününe kadar her güne pay edilip akışına girer.',
                  ),
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [for (final h in pending) _HomeworkRow(h: h, t0: t0)]),
                ),
              if (done.isNotEmpty) ...[
                const SectionTitle('Biten ödevler'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [for (final h in done) _HomeworkRow(h: h, t0: t0)]),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'Haftalık soru sayacına; ajandada bitirdiğin görevlerde girdiğin sorular, ödevler ve buradan '
                'eklediğin sorular birlikte sayılır. Hafta pazartesi başlar.',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Haftalık soru hedefi kartı (Bugün ve Dershane ekranlarında).
class WeekQuestionsCard extends StatelessWidget {
  const WeekQuestionsCard({super.key, required this.week, this.expanded = false});
  final WeekQuestions week;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final w = week;
    final done = w.total >= w.target;
    final behind = !done && w.behind(t0);
    final c = done ? p.success : (behind ? p.danger : p.info);
    final todayIdx = w.indexOf(t0);
    final maxDay = w.perDay.fold<int>(1, (a, b) => b > a ? b : a);

    return Panel(
      onTap: expanded ? null : () => openDershaneScreen(context),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Haftalık soru', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: fmtInt(w.total), style: TextStyle(color: c)),
                        TextSpan(text: ' / ${fmtInt(w.target)}', style: TextStyle(color: p.muted, fontSize: 16)),
                      ]),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 24),
                    ),
                  ],
                ),
              ),
              if (expanded)
                IconButton(
                  tooltip: 'Hedefi değiştir',
                  onPressed: () => _editTarget(context, s),
                  icon: Icon(Icons.flag_rounded, color: p.muted),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: () => showLogQuestionsSheet(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Soru'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Bar(value: w.ratio, color: c, height: 8),
          const SizedBox(height: 8),
          Text(
            done
                ? 'Hedef tamam 🎉 Fazlası tekrar ve deneme analizine gitsin.'
                : 'Kalan ${fmtInt(w.remaining)} soru • ${w.daysLeft(t0)} günde, günde ~${w.perDayNeeded(t0)}'
                    '${behind ? ' • geridesin, bugün biraz fazla çöz' : ''}',
            style: TextStyle(color: behind ? p.danger : p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          if (expanded) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 74,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(w.perDay[i] == 0 ? '' : '${w.perDay[i]}',
                              style: TextStyle(fontSize: 10.5, color: p.muted, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Container(
                            height: 4 + 36 * w.perDay[i] / maxDay,
                            decoration: BoxDecoration(
                              color: i == todayIdx ? p.accent : (i < todayIdx ? c.withValues(alpha: 0.7) : p.border),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(w.dayShort(i),
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: i == todayIdx ? FontWeight.w800 : FontWeight.w600,
                                  color: i == todayIdx ? p.text : p.muted)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _editTarget(BuildContext context, AppState s) async {
    var v = s.settings.weeklyQuestions;
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: const Text('Haftalık soru hedefi'),
          content: Stepper2(label: 'Soru', value: v, step: 25, min: 50, max: 3000, onChanged: (x) => set(() => v = x)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                s.updateSettings((x) => x.weeklyQuestions = v);
                Navigator.pop(c);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeworkRow extends StatelessWidget {
  const _HomeworkRow({required this.h, required this.t0});
  final Homework h;
  final DateTime t0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final left = daysBetween(t0, dayOf(h.due));
    final late = !h.done && left < 0;
    final c = late ? p.danger : (left <= 1 ? p.accent : p.info);
    final sub = h.subjectId == null ? null : subjectName(s, h.subjectId);
    return InkWell(
      onTap: () => openHomeworkEditor(context, existing: h),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
        child: Row(
          children: [
            Checkbox(
              value: h.done,
              onChanged: (v) {
                if (v == true) {
                  showCompleteHomework(context, h);
                } else {
                  h.done = false;
                  s.saveHomework(h);
                }
              },
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    h.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      decoration: h.done ? TextDecoration.lineThrough : null,
                      color: h.done ? p.muted : p.text,
                    ),
                  ),
                  Text(
                    [?sub, if (h.questions > 0) '${h.questions} soru', '~${fmtMinutes(h.minutes)}'].join(' • '),
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (!h.done)
              Tag(
                late ? '${-left} gün geçti' : (left == 0 ? 'bugün' : (left == 1 ? 'yarın' : '$left gün')),
                color: c,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showCompleteHomework(BuildContext context, Homework h) async {
  final s = AppScope.read(context);
  var q = h.questions, c = 0, w = 0;
  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        scrollable: true,
        title: Text(h.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Kaç soru çözdün? Haftalık sayaca eklenecek.', style: TextStyle(fontSize: 13.5)),
            const SizedBox(height: 12),
            Stepper2(label: 'Soru', value: q, step: 5, onChanged: (x) => set(() => q = x)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Stepper2(label: 'D', value: c, onChanged: (x) => set(() => c = x))),
                const SizedBox(width: 8),
                Expanded(child: Stepper2(label: 'Y', value: w, onChanged: (x) => set(() => w = x))),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              s.completeHomework(h, questions: q, correct: c, wrong: w);
              Navigator.pop(ctx);
              toast(context, q > 0 ? 'Ödev bitti • $q soru eklendi' : 'Ödev bitti');
            },
            child: const Text('Bitirdim'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Soru ekle
// ---------------------------------------------------------------------------

Future<void> showLogQuestionsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _LogQuestionsSheet(),
    );

class _LogQuestionsSheet extends StatefulWidget {
  const _LogQuestionsSheet();

  @override
  State<_LogQuestionsSheet> createState() => _LogQuestionsSheetState();
}

class _LogQuestionsSheetState extends State<_LogQuestionsSheet> {
  String? subject;
  int q = 20, c = 0, w = 0, dayBack = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final subs = _subjects(s);
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Soru ekle', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: subject,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Ders'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Karışık / deneme')),
              for (final sub in subs) DropdownMenuItem(value: sub.id, child: Text(sub.fullName)),
            ],
            onChanged: (v) => setState(() => subject = v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final n in [10, 20, 30, 40, 60])
                ActionChip(label: Text('$n'), onPressed: () => setState(() => q = n)),
            ],
          ),
          const SizedBox(height: 10),
          Stepper2(label: 'Soru', value: q, step: 5, min: 1, onChanged: (x) => setState(() => q = x)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Stepper2(label: 'Doğru', value: c, onChanged: (x) => setState(() => c = x))),
              const SizedBox(width: 8),
              Expanded(child: Stepper2(label: 'Yanlış', value: w, onChanged: (x) => setState(() => w = x))),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Bugün')),
                ButtonSegment(value: 1, label: Text('Dün')),
              ],
              selected: {dayBack},
              onSelectionChanged: (v) => setState(() => dayBack = v.first),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final now = DateTime.now();
                s.logQuestions(
                  subjectId: subject,
                  questions: q,
                  correct: c,
                  wrong: w,
                  date: dayBack == 0 ? now : DateTime(now.year, now.month, now.day - 1, 20),
                );
                Navigator.pop(context);
                toast(context, '$q soru eklendi');
              },
              child: const Text('Ekle'),
            ),
          ),
        ],
      )),
    );
  }
}

// ---------------------------------------------------------------------------
// Ödev düzenleyici
// ---------------------------------------------------------------------------

Future<void> openHomeworkEditor(BuildContext context, {Homework? existing}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HomeworkEditor(existing: existing),
    );

class _HomeworkEditor extends StatefulWidget {
  const _HomeworkEditor({this.existing});
  final Homework? existing;

  @override
  State<_HomeworkEditor> createState() => _HomeworkEditorState();
}

class _HomeworkEditorState extends State<_HomeworkEditor> {
  late final title = TextEditingController(text: widget.existing?.title ?? '');
  late final note = TextEditingController(text: widget.existing?.note ?? '');
  late String? subject = widget.existing?.subjectId;
  late int q = widget.existing?.questions ?? 40;
  late DateTime due = widget.existing?.due ?? _nextCoachDay();

  DateTime _nextCoachDay() {
    final s = AppScope.read(context);
    final coach = [for (final b in s.routine) if (b.kind == BlockKind.coach) b.weekday];
    final t0 = today();
    if (coach.isEmpty) return addDays(t0, 7);
    for (var i = 1; i <= 7; i++) {
      final d = addDays(t0, i);
      if (coach.contains(d.weekday)) return d;
    }
    return addDays(t0, 7);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = Palette.of(context);
    final subs = _subjects(s);
    final ex = widget.existing;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ex == null ? 'Ödev ekle' : 'Ödevi düzenle', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: title,
              autofocus: ex == null,
              decoration: const InputDecoration(labelText: 'Ödev', hintText: 'ör. Limit fasikülü 1-3. test'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: subject,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ders'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Karışık')),
                for (final sub in subs) DropdownMenuItem(value: sub.id, child: Text(sub.fullName)),
              ],
              onChanged: (v) => setState(() => subject = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Stepper2(label: 'Soru', value: q, step: 10, onChanged: (x) => setState(() => q = x))),
                const SizedBox(width: 10),
                Expanded(
                  child: Panel(
                    radius: 14,
                    color: p.cardHi,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: due,
                        firstDate: addDays(today(), -30),
                        lastDate: addDays(today(), 120),
                      );
                      if (d != null) setState(() => due = d);
                    },
                    child: Row(
                      children: [
                        Icon(Icons.event_rounded, size: 18, color: p.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('Teslim ${fmtDateShort(due)}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tahmini ${fmtMinutes(Homework(id: '', title: '', due: due, questions: q).minutes)} • teslim gününe kadar her güne eşit pay edilir.',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)')),
            const SizedBox(height: 16),
            Row(
              children: [
                if (ex != null)
                  TextButton.icon(
                    onPressed: () {
                      s.removeHomework(ex.id);
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                    label: Text('Sil', style: TextStyle(color: p.danger)),
                  ),
                if (s.settings.hasPlotter)
                  TextButton.icon(
                    onPressed: () => showPlotterSheet(context, name: title.text.trim().isEmpty ? 'Ödev' : title.text.trim(), text: note.text),
                    icon: const Icon(Icons.draw_rounded, size: 18),
                    label: const Text('Plotter'),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: title.text.trim().isEmpty
                      ? null
                      : () {
                          s.saveHomework(Homework(
                            id: ex?.id ?? newId(),
                            title: title.text.trim(),
                            due: dayOf(due),
                            subjectId: subject,
                            questions: q,
                            done: ex?.done ?? false,
                            note: note.text.trim(),
                          ));
                          Navigator.pop(context);
                        },
                  child: const Text('Kaydet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
