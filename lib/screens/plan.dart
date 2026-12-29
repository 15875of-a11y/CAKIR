import 'day_journal.dart' show DayJournal, StudyTable, showJournalCalendar;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'week_screen.dart';
import '../week.dart' show weekStartOn;
import '../widgets/task_tile.dart';
import 'day_hours.dart';

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  DateTime selected = today();
  late DateTime weekStart = _startOf(today());

  /// Ajanda haftası hafta başı ayarından başlar (varsayılan cumartesi).
  DateTime _startOf(DateTime d) => weekStartOn(AppScope.read(context).settings.planDay, d);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (weekStart.weekday != s.settings.planDay) weekStart = _startOf(weekStart);
    final p = Palette.of(context);
    final dayTasks = s.tasksOn(selected);
    final total = dayTasks.fold<int>(0, (a, t) => a + t.minutes);
    final done = dayTasks.where((t) => t.done).length;
    final self = s.selfPlan;
    final h = s.hourTargets;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => self ? showPickSheet(context, day: selected) : showAddTaskSheet(context, selected),
        tooltip: self ? 'Çalışma ekle' : 'Görev ekle',
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Ajanda', style: Theme.of(context).textTheme.headlineMedium)),
                    if (self)
                      TextButton.icon(
                        onPressed: () => showHourTargetsSheet(context),
                        icon: const Icon(Icons.timer_outlined, size: 18),
                        label: Text('Günde ${fmtMinutes(h.target)}'),
                      )
                    else
                      TextButton.icon(
                        onPressed: () => _regenerate(context),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('Planı yenile'),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  self
                      ? 'Hangi gün ne çalışacağına sen karar ver: güne dokun, söyle ya da ekle. '
                            'Yapılmayan birikmez; istersen başka güne taşırsın.'
                      : 'Karma plan: her gün farklı dersler, sıralı konular, araya karma çalışmalar ve tekrarlar.',
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
                ),
                const SizedBox(height: 14),
                const WeekCard(),
                const SizedBox(height: 16),
                _WeekStrip(
                  weekStart: weekStart,
                  selected: selected,
                  onSelect: (d) => setState(() => selected = d),
                  onShift: (n) => setState(() {
                    weekStart = addDays(weekStart, 7 * n);
                    selected = addDays(selected, 7 * n);
                  }),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        relativeDay(selected) == fmtDayLong(selected)
                            ? fmtDayLong(selected)
                            : '${relativeDay(selected)} • ${fmtDayLong(selected)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                    if (dayTasks.isNotEmpty && !self)
                      Text('$done/${dayTasks.length} • ${fmtMinutes(total)}',
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    TextButton.icon(
                      onPressed: () async {
                        final d = await showJournalCalendar(context, selected);
                        if (d != null) {
                          setState(() {
                            selected = d;
                            weekStart = _startOf(d);
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month_rounded, size: 18),
                      label: const Text('Takvim'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Geçmiş ve bugün: o gün ne çalıştın, ne yazdın, nasıl hissettin.
                if (!selected.isAfter(today())) ...[
                  DayJournal(key: ValueKey('j$selected'), day: selected),
                  const SizedBox(height: 14),
                  StudyTable(day: selected),
                  const SizedBox(height: 14),
                ],
                if (self) ...[
                  if (!selected.isBefore(today())) DayHoursCard(key: ValueKey(selected), day: selected),
                  if (dayTasks.isNotEmpty) ...[
                    const SectionTitle('Görevler'),
                    for (final t in dayTasks) TaskTile(task: t),
                  ],
                ] else if (dayTasks.isNotEmpty) ...[
                  _LoadBar(minutes: total, budget: s.settings.dailyMinutes),
                  const SizedBox(height: 14),
                  for (final t in dayTasks) TaskTile(task: t),
                ] else
                  Panel(
                    child: EmptyState(
                      icon: Icons.event_available_rounded,
                      title: 'Bu gün boş',
                      message: 'Planı yenileyerek otomatik görev al ya da + ile kendi görevini ekle '
                          '(ör. "Limit kitabı s. 40-52").',
                      action: OutlinedButton.icon(
                        onPressed: () => showAddTaskSheet(context, selected),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Görev ekle'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _regenerate(BuildContext context) async {
    final s = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Planı yenile'),
        content: Text(
          'Bugünden itibaren ${s.settings.planDays} günlük otomatik plan yeniden oluşturulacak. '
          'Tamamladığın ve kendi eklediğin görevler korunur.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yenile')),
        ],
      ),
    );
    if (ok == true) {
      final n = s.generatePlan();
      if (context.mounted) toast(context, '$n görev planlandı');
      setState(() {
        selected = today();
        weekStart = _startOf(today());
      });
    }
  }
}

class _LoadBar extends StatelessWidget {
  const _LoadBar({required this.minutes, required this.budget});
  final int minutes;
  final int budget;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final over = minutes > budget + 30;
    return Row(
      children: [
        Expanded(child: Bar(value: budget == 0 ? 0 : minutes / budget, color: over ? p.danger : p.accent, height: 5)),
        const SizedBox(width: 10),
        Text(
          over ? 'Yoğun gün' : 'Günlük hedef ${fmtMinutes(budget)}',
          style: TextStyle(color: over ? p.danger : p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.weekStart,
    required this.selected,
    required this.onSelect,
    required this.onShift,
  });

  final DateTime weekStart;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onShift;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final end = addDays(weekStart, 6);
    final title = weekStart.month == end.month
        ? '${weekStart.day}–${end.day} ${trMonths[end.month - 1]}'
        : '${fmtDateShort(weekStart)} – ${fmtDateShort(end)}';

    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(onPressed: () => onShift(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Expanded(
                child: Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              ),
              IconButton(onPressed: () => onShift(1), icon: const Icon(Icons.chevron_right_rounded)),
            ],
          ),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(builder: (context) {
                    final d = addDays(weekStart, i);
                    final sel = sameDay(d, selected);
                    final isToday = sameDay(d, t0);
                    final ts = s.tasksOn(d);
                    final allDone = ts.isNotEmpty && ts.every((t) => t.done);
                    final hasExam = ts.any((t) => t.kind == TaskKind.exam);
                    final self = s.selfPlan;
                    final target = s.hourTargets.target;
                    final past = !d.isAfter(t0);
                    final st = self ? s.pickStats(d) : null;
                    final fill = st == null || target == 0
                        ? 0.0
                        : ((past ? st.studied : st.planned) / target).clamp(0.0, 1.0);
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelect(d);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: sel ? p.accent : (isToday ? p.accent.withValues(alpha: 0.10) : Colors.transparent),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Text(
                              trWeekdaysShort[d.weekday - 1],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: sel ? p.accentInk : p.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${d.day}',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: sel ? p.accentInk : p.text,
                              ),
                            ),
                            const SizedBox(height: 5),
                            if (self)
                              Container(
                                width: 22,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: sel ? p.accentInk.withValues(alpha: 0.25) : p.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: fill,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: sel
                                          ? p.accentInk
                                          : past
                                          ? (fill >= 1 ? p.success : p.accent)
                                          : p.accent.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              )
                            else
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: ts.isEmpty
                                    ? Colors.transparent
                                    : allDone
                                        ? (sel ? p.accentInk : p.success)
                                        : hasExam
                                            ? (sel ? p.accentInk : p.danger)
                                            : (sel ? p.accentInk.withValues(alpha: 0.6) : p.faint),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Görev ekleme
// ---------------------------------------------------------------------------

Future<void> showAddTaskSheet(BuildContext context, DateTime day) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddTaskSheet(day: day),
    );

class _AddTaskSheet extends StatefulWidget {
  const _AddTaskSheet({required this.day});
  final DateTime day;

  @override
  State<_AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<_AddTaskSheet> {
  final title = TextEditingController();
  final sub = TextEditingController();
  late DateTime day = widget.day;
  String? subjectId;
  Topic? topic;
  int minutes = 40;
  int questions = 30;
  TaskKind kind = TaskKind.custom;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subjects = [
      for (final e in s.curriculum.exams) ...s.visibleSubjects(e),
    ];
    final subject = subjectId == null ? null : s.curriculum.subjectById[subjectId];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Yeni görev', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('Kitap sayfaları, soru hedefi, video… ne istersen.', style: TextStyle(color: p.muted)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in [TaskKind.custom, TaskKind.study, TaskKind.mixed, TaskKind.review, TaskKind.exam])
                ChoiceChip(
                  avatar: Icon(kindInfo(k).icon, size: 16, color: kindInfo(k).color(p)),
                  label: Text(kindInfo(k).label),
                  selected: kind == k,
                  onSelected: (_) => setState(() => kind = k),
                ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            initialValue: subjectId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Ders (isteğe bağlı)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('—')),
              for (final sb in subjects) DropdownMenuItem(value: sb.id, child: Text(sb.fullName)),
            ],
            onChanged: (v) => setState(() {
              subjectId = v;
              topic = null;
            }),
          ),
          if (subject != null) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: topic?.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Konu (isteğe bağlı)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('—')),
                for (final t in subject.topics)
                  DropdownMenuItem(
                    value: t.id,
                    child: Text('${t.code}  ${t.name}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                topic = v == null ? null : s.curriculum.topicById[v];
                if (topic != null) {
                  if (title.text.isEmpty) title.text = topic!.name;
                  minutes = s.targetMinutes(topic!);
                  questions = s.targetQuestions(topic!);
                }
              }),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Başlık', hintText: 'ör. 345 Mat. Fasikül 3 s. 40-52'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: sub,
            decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Stepper2(label: 'Dakika', value: minutes, step: 5, onChanged: (v) => setState(() => minutes = v))),
              const SizedBox(width: 8),
              Expanded(child: Stepper2(label: 'Soru', value: questions, step: 5, onChanged: (v) => setState(() => questions = v))),
            ],
          ),
          const SizedBox(height: 10),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            radius: 14,
            color: p.cardHi,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: day,
                firstDate: DateTime(2024),
                lastDate: DateTime(2032),
              );
              if (d != null) setState(() => day = dayOf(d));
            },
            child: Row(
              children: [
                Icon(Icons.event_rounded, color: p.muted, size: 20),
                const SizedBox(width: 10),
                Text(fmtDayLong(day), style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('Değiştir', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              final name = title.text.trim().isEmpty
                  ? (topic?.name ?? subject?.fullName ?? 'Görev')
                  : title.text.trim();
              s.addTask(PlanTask(
                id: newId(),
                date: day,
                kind: kind,
                title: name,
                subtitle: sub.text.trim().isNotEmpty
                    ? sub.text.trim()
                    : (topic != null ? '${topic!.subject.fullName} • ${topic!.code}' : ''),
                subjectId: subjectId,
                topicIds: topic == null ? const [] : [topic!.id],
                minutes: minutes,
                questions: questions,
                auto: false,
              ));
              Navigator.pop(context);
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
  }
}
