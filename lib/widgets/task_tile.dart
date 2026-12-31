import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../screens/session_screen.dart';
import '../theme.dart';
import '../util.dart';
import 'common.dart';

({String label, IconData icon, Color Function(Palette) color}) kindInfo(TaskKind k) =>
    switch (k) {
      TaskKind.study => (label: 'Konu', icon: Icons.menu_book_rounded, color: (p) => p.info),
      TaskKind.review => (label: 'Tekrar', icon: Icons.replay_rounded, color: (p) => p.success),
      TaskKind.mixed => (label: 'Karma', icon: Icons.shuffle_rounded, color: (p) => const Color(0xFFA78BFA)),
      TaskKind.exam => (label: 'Deneme', icon: Icons.timer_rounded, color: (p) => p.accent),
      TaskKind.custom => (label: 'Görev', icon: Icons.task_alt_rounded, color: (p) => p.muted),
    };

class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.showDate = false});
  final PlanTask task;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final info = kindInfo(task.kind);
    final subject = task.subjectId == null ? null : s.curriculum.subjectById[task.subjectId];
    final accent = subject?.color ?? info.color(p);
    final done = task.done;
    final logged = done ? (minutes: 0, questions: 0) : s.taskLogged(task);
    final spentMin = task.spentSec ~/ 60 + logged.minutes;
    final solvedQ = task.solved + logged.questions;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey(task.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 22),
          decoration: BoxDecoration(
            color: p.danger.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.delete_outline_rounded, color: p.danger),
        ),
        onDismissed: (_) {
          s.removeTask(task.id);
          toast(context, 'Görev silindi');
        },
        child: Panel(
          padding: EdgeInsets.zero,
          radius: 20,
          onTap: () => showTaskSheet(context, task),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 4,
                  margin: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: done ? p.border : accent,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Tag(info.label, color: info.color(p), icon: info.icon),
                            if (subject != null) ...[
                              const SizedBox(width: 6),
                              Tag('${subject.exam.name} ${subject.short}', color: accent),
                            ],
                            if (showDate) ...[
                              const SizedBox(width: 6),
                              Tag(relativeDay(task.date)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          task.title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: done ? p.muted : p.text,
                            decoration: done ? TextDecoration.lineThrough : null,
                            decorationColor: p.muted,
                          ),
                        ),
                        if (task.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            task.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: p.muted),
                          ),
                        ],
                        if (task.minutes > 0 || task.questions > 0 || !done) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (task.minutes > 0) ...[
                                Icon(Icons.schedule_rounded, size: 14, color: p.faint),
                                const SizedBox(width: 4),
                                Text(
                                    spentMin > 0
                                        ? '${fmtMinutes(spentMin)} / ~${fmtMinutes(task.minutes)}'
                                        : '~${fmtMinutes(task.minutes)}',
                                    style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
                                const SizedBox(width: 14),
                              ],
                              if (task.questions > 0) ...[
                                Icon(Icons.edit_note_rounded, size: 16, color: p.faint),
                                const SizedBox(width: 4),
                                Text(solvedQ > 0 ? '$solvedQ/${task.questions} soru' : '${task.questions} soru',
                                    style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
                              ],
                              const Spacer(),
                              if (!done)
                                InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => openSession(context, task),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    child: Tag(
                                      task.running ? 'Sürüyor' : (task.spentSec > 0 ? 'Devam et' : 'Nasıl? Başla'),
                                      color: accent,
                                      icon: task.running ? Icons.timer_rounded : Icons.play_arrow_rounded,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _CheckButton(
                  done: done,
                  color: accent,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    if (done) {
                      s.uncompleteTask(task);
                    } else {
                      showCompleteSheet(context, task);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckButton extends StatelessWidget {
  const _CheckButton({required this.done, required this.color, required this.onTap});
  final bool done;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.horizontal(right: Radius.circular(20)),
      child: SizedBox(
        width: 58,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: done ? p.success : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: done ? p.success : p.faint, width: 2),
            ),
            child: done ? Icon(Icons.check_rounded, size: 18, color: p.bg) : null,
          ),
        ),
      ),
    );
  }
}

/// Görev tamamlanınca: süre, soru, doğru/yanlış ve "konu bitti mi?" sorulur.
Future<void> showCompleteSheet(BuildContext context, PlanTask task) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => AppScope(
      state: AppScope.read(context),
      child: _CompleteSheet(task: task),
    ),
  );
}

class _CompleteSheet extends StatefulWidget {
  const _CompleteSheet({required this.task});
  final PlanTask task;

  @override
  State<_CompleteSheet> createState() => _CompleteSheetState();
}

class _CompleteSheetState extends State<_CompleteSheet> {
  late int minutes = widget.task.spentSec >= 60 ? (widget.task.spentSec / 60).round() : widget.task.minutes;
  late int questions = widget.task.solved > 0 ? widget.task.solved : widget.task.questions;
  int correct = 0;
  int wrong = 0;
  bool topicDone = false;

  @override
  void initState() {
    super.initState();
    // Konu ekranından bugün zaten girilen kayıtlar tekrar sayılmasın.
    final logged = AppScope.read(context).taskLogged(widget.task);
    if (logged.questions > 0 && widget.task.solved == 0) {
      questions = (questions - logged.questions).clamp(0, 9999);
    }
    if (logged.minutes > 0 && widget.task.spentSec < 60) {
      minutes = (minutes - logged.minutes).clamp(0, 9999);
    }
    correct = questions;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = widget.task;
    final isExam = t.kind == TaskKind.exam;
    final blank = (questions - correct - wrong).clamp(0, 9999);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tamamlandı 🎯', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(t.title, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 18),
            if (isExam)
              Text(
                'Deneme netlerini "Denemeler" sekmesinden ders ders girebilirsin.',
                style: TextStyle(color: p.muted),
              )
            else ...[
              Stepper2(
                label: t.spentSec >= 60 ? 'Süre (dk) • ölçülen' : 'Süre (dk)',
                value: minutes,
                step: 5,
                onChanged: (v) => setState(() => minutes = v),
              ),
              const SizedBox(height: 8),
              Stepper2(
                label: 'Çözülen soru',
                value: questions,
                step: 5,
                onChanged: (v) => setState(() {
                  questions = v;
                  if (correct + wrong > v) {
                    correct = (v - wrong).clamp(0, v);
                  }
                }),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Stepper2(
                      label: 'Doğru',
                      value: correct,
                      color: p.success,
                      max: questions - wrong,
                      onChanged: (v) => setState(() => correct = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stepper2(
                      label: 'Yanlış',
                      value: wrong,
                      color: p.danger,
                      max: questions - correct,
                      onChanged: (v) => setState(() => wrong = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('Boş: $blank', style: TextStyle(color: p.faint, fontSize: 12)),
              if (t.kind == TaskKind.study) ...[
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: topicDone,
                  onChanged: (v) => setState(() => topicDone = v),
                  title: const Text('Bu konuyu bitirdim', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Konu ağacında işaretlenir, tekrarları planlanır',
                      style: TextStyle(color: p.muted, fontSize: 12.5)),
                ),
              ],
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                AppScope.read(context).completeTask(
                  t,
                  minutes: isExam ? t.minutes : minutes,
                  questions: isExam ? 0 : questions,
                  correct: correct,
                  wrong: wrong,
                  markTopicDone: topicDone,
                );
                Navigator.pop(context);
              },
              child: const Text('Kaydet'),
            ),
          ],
        )),
      ),
    );
  }
}

/// Görev ayrıntısı / düzenleme.
Future<void> showTaskSheet(BuildContext context, PlanTask task) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => AppScope(
      state: AppScope.read(context),
      child: _TaskSheet(task: task, outer: context),
    ),
  );
}

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.task, required this.outer});
  final PlanTask task;
  final BuildContext outer;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final t = widget.task;
    final info = kindInfo(t.kind);
    final topics = [for (final id in t.topicIds) ?s.curriculum.topicById[id]];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [Tag(info.label, color: info.color(p), icon: info.icon)]),
            const SizedBox(height: 10),
            Text(t.title, style: Theme.of(context).textTheme.headlineSmall),
            if (t.subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(t.subtitle, style: TextStyle(color: p.muted)),
            ],
            const SizedBox(height: 6),
            Text(fmtDayLong(t.date), style: TextStyle(color: p.faint, fontSize: 12.5)),
            if (topics.isNotEmpty) ...[
              const SectionTitle('Konular', padding: EdgeInsets.fromLTRB(0, 18, 0, 8)),
              for (final topic in topics)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Tag(topic.code, color: topic.subject.color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(topic.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                    ],
                  ),
                ),
            ],
            if (!t.done) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  if (widget.outer.mounted) openSession(widget.outer, t);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Adım adım başla: nasıl çalışacağım?'),
              ),
            ],
            const SizedBox(height: 14),
            Stepper2(
              label: 'Hedef süre (dk)',
              value: t.minutes,
              step: 5,
              onChanged: (v) => setState(() {
                t.minutes = v;
                s.updateTask(t);
              }),
            ),
            const SizedBox(height: 8),
            Stepper2(
              label: 'Hedef soru',
              value: t.questions,
              step: 5,
              onChanged: (v) => setState(() {
                t.questions = v;
                s.updateTask(t);
              }),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: t.date,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2032),
                      );
                      if (d != null) {
                        t.date = dayOf(d);
                        s.updateTask(t);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                    icon: const Icon(Icons.event_repeat_rounded, size: 18),
                    label: const Text('Ertele'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                    onPressed: () {
                      s.removeTask(t.id);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Sil'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                if (t.done) {
                  s.uncompleteTask(t);
                } else if (widget.outer.mounted) {
                  showCompleteSheet(widget.outer, t);
                }
              },
              child: Text(t.done ? 'Tamamlanmadı olarak işaretle' : 'Tamamla'),
            ),
          ],
        )),
      ),
    );
  }
}
