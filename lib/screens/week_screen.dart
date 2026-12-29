import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../roadmap.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart';
import '../widgets/common.dart';
import 'topics.dart' show showTopicSheet;

const _days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _daysLong = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

Future<void> openWeek(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen()));

Future<void> openWeekPlanner(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekPlannerScreen()));

String weekRange(WeekPlan w) => '${fmtDateShort(w.start)} – ${fmtDateShort(addDays(w.end, -1))}';

String _reviewLine(AppState s, WeekPlan w) {
  final x = s.weekSummary(w);
  return '%${(x.value * 100).round()} • ${x.done}/${x.total} hedef • ${fmtMinutes(x.minutes)} çalıştın • '
      '${x.hourDays} gün saat hedefini tuttun';
}

/// Bugün / Ajanda / yan panel: haftanın tek kartı.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = s.thisWeek;
    if (w == null) {
      final last = s.lastWeek;
      return Panel(
        onTap: () => openWeekPlanner(context),
        borderColor: p.accent.withValues(alpha: 0.6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(Icons.edit_calendar_rounded, color: p.accent),
              const SizedBox(width: 8),
              const Expanded(child: Text('Bu haftayı planla', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ]),
            const SizedBox(height: 6),
            Text(
              s.isPlanDay
                  ? 'Bugün planlama günün. 5 dakikada haftanı kur: okul konuları, eksikler, paragraf, deneme. '
                      'Her gün ne yapacağına sen karar verirsin; ÇAKIR sadece takip eder.'
                  : 'Planlama günün ${_daysLong[s.settings.planDay - 1]}. Bu hafta için henüz plan yok, şimdi kurabilirsin.',
              style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
            ),
            if (last != null) ...[
              const SizedBox(height: 8),
              Text('Geçen hafta: ${_reviewLine(s, last)}', style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      );
    }
    final x = s.weekSummary(w);
    final todayIdx = daysBetween(w.start, today());
    final habits = [for (final g in w.goals) if (g.kind == WeekKind.paragraph || g.kind == WeekKind.tytMath) g];
    return Panel(
      onTap: () => openWeek(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.view_week_rounded, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Bu hafta • ${weekRange(w)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            ),
            Text('${x.done}/${x.total}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800)),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ]),
          const SizedBox(height: 10),
          Bar(value: x.value, color: x.value >= 1 ? p.success : p.accent, height: 8),
          const SizedBox(height: 8),
          for (final g in habits)
            if (s.goalStatus(w, g).days case final days?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Icon(
                    days[todayIdx] == true ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: days[todayIdx] == true ? p.success : p.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text('Bugün: ${g.title}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                ]),
              ),
          if (habits.isEmpty)
            Text('Hedeflerine dokun, ne kadar ilerlediğini gör.', style: TextStyle(color: p.muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// Haftanın hedefleri ve ilerlemesi.
class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = s.thisWeek;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bu hafta'),
        actions: [
          TextButton.icon(
            onPressed: () => openWeekPlanner(context),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: Text(w == null ? 'Planla' : 'Düzenle'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: w == null
              ? Padding(padding: const EdgeInsets.all(18), child: const WeekCard())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
                  children: [
                    _WeekHead(w: w),
                    for (final (kinds, title) in [
                      ({WeekKind.paragraph, WeekKind.tytMath}, 'Her gün'),
                      ({WeekKind.topic}, 'Konular'),
                      ({WeekKind.exam}, 'Deneme'),
                      ({WeekKind.custom}, 'Diğer'),
                    ])
                      if (w.goals.any((g) => kinds.contains(g.kind))) ...[
                        SectionTitle(title),
                        Panel(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                          child: Column(children: [
                            for (final g in w.goals)
                              if (kinds.contains(g.kind)) _GoalRow(w: w, g: g),
                          ]),
                        ),
                      ],
                    if (w.note.isNotEmpty) ...[
                      const SectionTitle('Notun'),
                      Panel(child: Text(w.note, style: const TextStyle(fontSize: 14, height: 1.4))),
                    ],
                    if (s.lastWeek case final last?) ...[
                      const SectionTitle('Geçen hafta'),
                      Text(_reviewLine(s, last), style: TextStyle(color: p.muted, fontSize: 13, height: 1.4)),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _WeekHead extends StatelessWidget {
  const _WeekHead({required this.w});
  final WeekPlan w;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final x = s.weekSummary(w);
    final left = daysBetween(today(), w.end);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(weekRange(w), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('%${(x.value * 100).round()}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: x.value >= 1 ? p.success : p.accent)),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text('${x.done} / ${x.total} hedef tamam • $left gün kaldı', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Bar(value: x.value, color: x.value >= 1 ? p.success : p.accent, height: 8),
        const SizedBox(height: 10),
        Text(
          'Bu hafta ${fmtMinutes(x.minutes)} çalıştın • günlük hedef ${fmtMinutes(w.dailyMinutes)} • '
          '${x.hourDays} gün tuttu',
          style: TextStyle(color: p.muted, fontSize: 12.5),
        ),
      ]),
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.w, required this.g});
  final WeekPlan w;
  final WeekGoal g;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final st = s.goalStatus(w, g);
    final topic = g.topicId == null ? null : s.curriculum.topicById[g.topicId];
    return InkWell(
      onTap: () {
        if (topic != null) {
          showTopicSheet(context, topic);
        } else if (g.kind == WeekKind.custom) {
          g.done = !g.done;
          s.notifyChanged();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(st.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: st.done ? p.success : p.muted, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 3),
            child: Text(st.label, style: TextStyle(color: p.muted, fontSize: 12)),
          ),
          if (st.days != null)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: 6),
              child: Row(children: [
                for (var i = 0; i < 7; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Column(children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: st.days![i] == true ? p.success : Colors.transparent,
                          border: Border.all(color: st.days![i] == true ? p.success : p.border),
                        ),
                        child: st.days![i] == true ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
                      ),
                      const SizedBox(height: 2),
                      Text(_days[addDays(w.start, i).weekday - 1], style: TextStyle(fontSize: 10, color: p.muted)),
                    ]),
                  ),
              ]),
            )
          else if (g.kind == WeekKind.topic)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: 6),
              child: Bar(value: st.value, color: st.done ? p.success : p.accent),
            ),
        ]),
      ),
    );
  }
}

/// Planlama: haftanın hedeflerini sen seçersin.
class WeekPlannerScreen extends StatefulWidget {
  const WeekPlannerScreen({super.key});

  @override
  State<WeekPlannerScreen> createState() => _WeekPlannerScreenState();
}

class _WeekPlannerScreenState extends State<WeekPlannerScreen> {
  late AppState s;
  late int planDay, minutes;
  final school = <String>{};
  final gaps = <String>{};
  bool paragraph = true, tytMath = true, tytExam = true, aytExam = false;
  final customs = <String>[];
  final customCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  List<RoadStep> suggestions = const [];

  @override
  void initState() {
    super.initState();
    s = AppScope.read(context);
    planDay = s.settings.planDay;
    minutes = s.settings.dailyMinutes;
    suggestions = (roadmap(s)?.steps ?? const <RoadStep>[]).take(6).toList();
    final cur = s.thisWeek;
    final last = s.lastWeek;
    if (cur != null) {
      minutes = cur.dailyMinutes;
      noteCtrl.text = cur.note;
      paragraph = cur.goals.any((g) => g.kind == WeekKind.paragraph);
      tytMath = cur.goals.any((g) => g.kind == WeekKind.tytMath);
      tytExam = cur.goals.any((g) => g.kind == WeekKind.exam && g.examKind == 'TYT');
      aytExam = cur.goals.any((g) => g.kind == WeekKind.exam && g.examKind == 'AYT');
      final sug = {for (final x in suggestions) x.gap.topic.id};
      for (final g in cur.goals.where((g) => g.kind == WeekKind.topic)) {
        (sug.contains(g.topicId) ? gaps : school).add(g.topicId!);
      }
      customs.addAll([for (final g in cur.goals.where((g) => g.kind == WeekKind.custom)) g.title]);
    } else {
      gaps.addAll([for (final x in suggestions.take(2)) x.gap.topic.id]);
      // Geçen haftadan bitmeyen konular bu haftaya geçer.
      if (last != null) {
        for (final g in last.goals.where((g) => g.kind == WeekKind.topic)) {
          if (!s.goalStatus(last, g).done) school.add(g.topicId!);
        }
      }
    }
  }

  @override
  void dispose() {
    customCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  void _save() {
    // Hafta başı değiştiyse eski planlar ve çizelgeler yeni haftalara taşınır (bu haftanın planı kaybolmaz).
    s.setWeekStartDay(planDay);
    final start = planWeekStart(s, today());
    final goals = <WeekGoal>[
      if (paragraph) WeekGoal(id: newId(), kind: WeekKind.paragraph, title: 'Paragraf: günde 20 soru', target: 20),
      if (tytMath) WeekGoal(id: newId(), kind: WeekKind.tytMath, title: 'TYT Matematik / Geometri: günde 1 saat', target: 60),
      for (final id in {...school, ...gaps})
        if (s.curriculum.topicById[id] case final t?)
          WeekGoal(id: newId(), kind: WeekKind.topic, title: '${t.name} (${t.subject.id.startsWith('tyt') ? 'TYT' : 'AYT'} ${t.subject.name})', topicId: id, target: 40),
      if (tytExam) WeekGoal(id: newId(), kind: WeekKind.exam, title: 'TYT denemesi + analizi', examKind: 'TYT'),
      if (aytExam) WeekGoal(id: newId(), kind: WeekKind.exam, title: 'AYT denemesi + analizi', examKind: 'AYT'),
      for (final c in customs) WeekGoal(id: newId(), kind: WeekKind.custom, title: c),
    ];
    final old = s.thisWeek;
    if (old != null) {
      for (final g in goals.where((g) => g.kind == WeekKind.custom)) {
        g.done = old.goals.any((o) => o.kind == WeekKind.custom && o.title == g.title && o.done);
      }
    }
    s.saveWeek(WeekPlan(start: start, dailyMinutes: minutes, goals: goals, note: noteCtrl.text.trim(), from: old?.from ?? today()));
    Navigator.pop(context);
    toast(context, 'Haftan hazır: ${goals.length} hedef. Her gün ne yapacağına sen karar ver.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final last = s.lastWeek;
    Widget label(String t, [String? hint]) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            if (hint != null) Text(hint, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Haftanı planla')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: const Text('Haftayı başlat')),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
            children: [
              if (last != null)
                Panel(
                  padding: const EdgeInsets.all(14),
                  child: Text('Geçen hafta (${weekRange(last)}): ${_reviewLine(s, last)}',
                      style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600)),
                ),
              label('Hafta başlangıcı (planlama günün)',
                  'Hafta bu gün başlar: haftalık soru sayacı, dershane çizelgesi, hedefler ve ajanda haftası bu günden sayılır. '
                  'Dershane ödevleri cumartesiden dönüyorsa Cumartesi. Her hafta bu gün 5 dakika ayırıp haftayı kurarsın.'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var d = 1; d <= 7; d++)
                  ChoiceChip(label: Text(_days[d - 1]), selected: planDay == d, onSelected: (_) => setState(() => planDay = d)),
              ]),
              label('Günde kaç saat?', 'Yavaş yavaş artır. Az ama her gün, çok ama bazen\'den iyidir.'),
              Row(children: [
                Expanded(
                  child: Slider(
                    value: minutes.clamp(60, 480).toDouble(),
                    min: 60,
                    max: 480,
                    divisions: 14,
                    label: fmtMinutes(minutes),
                    onChanged: (v) => setState(() => minutes = v.round()),
                  ),
                ),
                SizedBox(width: 64, child: Text(fmtMinutes(minutes), style: const TextStyle(fontWeight: FontWeight.w800))),
              ]),
              label('Okulda bu hafta işlenen 11. sınıf konuları',
                  'En önemlisi bu: 11\'leri sıcağı sıcağına götür, 12\'ye bırakma. Her biri için 40 soru hedefi.'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final id in school)
                  if (s.curriculum.topicById[id] case final t?)
                    InputChip(label: Text(t.name), onDeleted: () => setState(() => school.remove(id))),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Konu ekle'),
                  onPressed: () async {
                    final picked = await _pickSchoolTopics(context, s, school);
                    if (picked != null) setState(() => school..clear()..addAll(picked));
                  },
                ),
              ]),
              if (suggestions.isNotEmpty) ...[
                label('Denemelerden eksikler', 'Yol haritasına göre en çok sıra kazandıranlar. Bu hafta 1–2 tane yeter.'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final x in suggestions)
                    FilterChip(
                      label: Text('${x.gap.topic.name} · ${x.gap.count}'),
                      selected: gaps.contains(x.gap.topic.id),
                      onSelected: (v) => setState(() => v ? gaps.add(x.gap.topic.id) : gaps.remove(x.gap.topic.id)),
                    ),
                ]),
              ],
              label('Her gün'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: paragraph,
                onChanged: (v) => setState(() => paragraph = v),
                title: const Text('Paragraf: günde 20 soru'),
                subtitle: const Text('Paragraf pratikle gider; ara verince net düşer.'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: tytMath,
                onChanged: (v) => setState(() => tytMath = v),
                title: const Text('TYT Matematik / Geometri: günde 1 saat'),
                subtitle: const Text('Birini seç, baştan sırayla götür; ikisine aynı anda başlama.'),
              ),
              label('Deneme'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: tytExam,
                onChanged: (v) => setState(() => tytExam = v),
                title: const Text('TYT denemesi + analizi'),
                subtitle: const Text('En az 2 haftada bir; 70–80 neti görünce her hafta.'),
              ),
              if (s.settings.field != 'DİL')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: aytExam,
                  onChanged: (v) => setState(() => aytExam = v),
                  title: const Text('AYT denemesi + analizi'),
                ),
              label('Başka hedef', 'Ör. "Kimya ders kitabından bu haftanın konusunu oku", "okul ödevi".'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in customs) InputChip(label: Text(c), onDeleted: () => setState(() => customs.remove(c))),
              ]),
              TextField(
                controller: customCtrl,
                decoration: InputDecoration(
                  hintText: 'Hedef yaz, + ile ekle',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () {
                      final t = customCtrl.text.trim();
                      if (t.isEmpty) return;
                      setState(() => customs.add(t));
                      customCtrl.clear();
                    },
                  ),
                ),
              ),
              label('Bu haftaya not'),
              TextField(controller: noteCtrl, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'Ör. Perşembe okul sınavı var.')),
            ],
          ),
        ),
      ),
    );
  }
}

/// 11. sınıf konularından seçim (AYT dersleri).
Future<Set<String>?> _pickSchoolTopics(BuildContext context, AppState s, Set<String> initial) {
  final ayt = s.curriculum.exams.where((e) => e.id == 'ayt').firstOrNull;
  if (ayt == null) return Future.value(null);
  final subjects = [
    for (final sb in s.visibleSubjects(ayt))
      if (sb.topics.any((t) => t.id.contains('-11-'))) sb,
  ];
  final chosen = {...initial};
  var subject = subjects.isEmpty ? null : subjects.first;
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final p = Palette.of(c);
        final topics = [for (final t in subject?.topics ?? const <Topic>[]) if (t.id.contains('-11-')) t];
        return SizedBox(
          height: MediaQuery.of(c).size.height * 0.8,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 8, 4),
              child: Row(children: [
                const Expanded(child: Text('11. sınıf konuları', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                FilledButton(onPressed: () => Navigator.pop(c, chosen), child: Text('Tamam (${chosen.length})')),
              ]),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  for (final sb in subjects)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(label: Text(sb.name), selected: sb == subject, onSelected: (_) => set(() => subject = sb)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(children: [
                for (final t in topics)
                  CheckboxListTile(
                    value: chosen.contains(t.id),
                    onChanged: (v) => set(() => v == true ? chosen.add(t.id) : chosen.remove(t.id)),
                    title: Text(t.name, style: const TextStyle(fontSize: 14)),
                    subtitle: s.statusOf(t.id) == TopicStatus.done ? Text('Bitti', style: TextStyle(color: p.success, fontSize: 12)) : null,
                  ),
              ]),
            ),
          ]),
        );
      },
    ),
  );
}
