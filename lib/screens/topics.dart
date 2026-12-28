import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/topic_video.dart';
import '../widgets/level.dart';
import 'coach.dart';
import 'outlook.dart' show TopicOutlookCard, topicAccTag, SubjectBudgetCard;
import 'level_scan.dart';
import 'log_edit.dart' show showLogEditSheet, editLaterAction;
import 'topic_quiz.dart';

class TopicsScreen extends StatefulWidget {
  const TopicsScreen({super.key});

  @override
  State<TopicsScreen> createState() => _TopicsScreenState();
}

class _TopicsScreenState extends State<TopicsScreen> {
  String examId = 'tyt';
  String query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final exams = [
      for (final e in s.curriculum.exams)
        if (!(s.settings.field == 'DİL' && e.id == 'ayt')) e,
    ];
    final exam = exams.firstWhere((e) => e.id == examId, orElse: () => exams.first);
    final subjects = s.visibleSubjects(exam);
    final pr = s.examProgress(exam);

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Konular', style: Theme.of(context).textTheme.headlineMedium),
                      const SizedBox(height: 2),
                      Text(s.curriculum.title, style: TextStyle(color: p.muted, fontSize: 13)),
                      const SizedBox(height: 16),
                      if (exams.length > 1)
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: [
                              for (final e in exams)
                                ButtonSegment(
                                  value: e.id,
                                  label: Text(e.stage.isEmpty ? e.name : '${e.name} · ${e.stage}'),
                                ),
                            ],
                            selected: {exam.id},
                            onSelectionChanged: (v) => setState(() => examId = v.first),
                          ),
                        ),
                      const SizedBox(height: 14),
                      TextField(
                        onChanged: (v) => setState(() => query = v),
                        decoration: InputDecoration(
                          hintText: 'Konu veya kazanım ara (ör. köklü, 10.3.2)',
                          prefixIcon: Icon(Icons.search_rounded, color: p.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (query.trim().isNotEmpty)
                _SearchResults(query: query, exam: exam)
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                  sliver: SliverToBoxAdapter(
                    child: Panel(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          ProgressRing(
                            value: pr.mastery,
                            size: 58,
                            stroke: 6,
                            color: masteryColor(pr.mastery),
                            child: Text(
                              '%${(pr.mastery * 100).round()}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${exam.name} hakimiyetin',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${pr.done} konu bitti • ${pr.measured}/${pr.total} konu ölçüldü',
                                  style: TextStyle(color: p.muted, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () => openLevelScan(context, examId: exam.id),
                            child: const Text('Seviyemi ölç'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 360,
                      mainAxisExtent: 116,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: subjects.length,
                    itemBuilder: (context, i) => _SubjectCard(subject: subjects[i]),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.subject});
  final Subject subject;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final pr = s.subjectProgress(subject);
    final v = pr.mastery;
    final grades = {for (final u in subject.units) u.grade}.where((g) => g > 0).toList()..sort();
    return Panel(
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: subject.id))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SubjectBadge(label: subject.short, color: subject.color, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subject.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
                    ),
                    Text(
                      grades.isEmpty
                          ? '${subject.units.length} tema'
                          : '${grades.join('-')}. sınıf • ${subject.units.length} tema',
                      style: TextStyle(color: p.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.faint),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: Bar(value: v, color: subject.color),
              ),
              const SizedBox(width: 12),
              Text(
                '%${(v * 100).round()}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: p.text),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query, required this.exam});
  final String query;
  final ExamType exam;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final q = fold(query.trim());
    final hits = <Topic>[
      for (final e in s.curriculum.exams)
        for (final sub in s.visibleSubjects(e))
          for (final t in sub.topics)
            if (fold(t.name).contains(q) || t.code.startsWith(query.trim()) || fold(t.unit.name).contains(q)) t,
    ];
    if (hits.isEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Sonuç yok',
          message: 'Farklı bir kelime ya da kazanım kodu dene.',
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      sliver: SliverList.builder(
        itemCount: hits.length,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: EdgeInsets.zero,
            radius: 16,
            child: TopicRow(topic: hits[i], showSubject: true),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ders ayrıntısı
// ---------------------------------------------------------------------------

class SubjectScreen extends StatefulWidget {
  const SubjectScreen({super.key, required this.subjectId});
  final String subjectId;

  @override
  State<SubjectScreen> createState() => _SubjectScreenState();
}

class _SubjectScreenState extends State<SubjectScreen> {
  int? grade; // null = tümü
  int filter = 0; // 0 tümü, 1 kalan, 2 biten

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subject = s.curriculum.subjectById[widget.subjectId];
    if (subject == null) return const Scaffold();
    final pr = s.subjectProgress(subject);
    final v = pr.mastery;
    final grades = {for (final u in subject.units) u.grade}.toList()..sort();

    var solved = 0, mins = 0;
    for (final t in subject.topics) {
      final st = s.statsOf(t.id);
      solved += st.questions;
      mins += st.minutes;
    }

    bool keep(Topic t) {
      final st = s.statusOf(t.id);
      if (filter == 1 && st == TopicStatus.done) return false;
      if (filter == 2 && st != TopicStatus.done) return false;
      return true;
    }

    final units = [
      for (final u in subject.units)
        if (grade == null || u.grade == grade)
          if (u.topics.any(keep)) u,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(subject.fullName),
        actions: [
          TextButton.icon(
            onPressed: () => openLevelScan(context, subjectId: subject.id),
            icon: const Icon(Icons.speed_rounded, size: 18),
            label: const Text('Seviyemi ölç'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              Panel(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [subject.color.withValues(alpha: 0.22), p.card],
                ),
                child: Row(
                  children: [
                    ProgressRing(
                      value: v,
                      size: 72,
                      stroke: 7,
                      color: subject.color,
                      child: Text(
                        '%${(v * 100).round()}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '%${(v * 100).round()} hakimiyet',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                          ),
                          Text(
                            '${pr.done}/${pr.total} bitti • ${pr.measured} konu ölçüldü',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${fmtInt(solved)} soru • ${fmtMinutes(mins)} çalışma',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Varsayılan hedef: ${subject.minutes} dk • ${subject.questions} soru / konu',
                            style: TextStyle(color: p.faint, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SubjectBudgetCard(subject: subject),
              const SizedBox(height: 12),
              TopicOutlookCard.group(topics: subject.topics.toList(), title: '${subject.fullName.toUpperCase()} • TÜM DERS'),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Tümü'),
                      selected: grade == null,
                      onSelected: (_) => setState(() => grade = null),
                    ),
                    for (final g in grades) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(g == 0 ? 'Genel' : '$g. sınıf'),
                        selected: grade == g,
                        onSelected: (_) => setState(() => grade = g),
                      ),
                    ],
                    const SizedBox(width: 16),
                    FilterChip(
                      label: const Text('Kalanlar'),
                      selected: filter == 1,
                      onSelected: (on) => setState(() => filter = on ? 1 : 0),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Bitenler'),
                      selected: filter == 2,
                      onSelected: (on) => setState(() => filter = on ? 2 : 0),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (units.isEmpty)
                const EmptyState(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'Burada konu yok',
                  message: 'Filtreyi değiştirerek diğer konuları görebilirsin.',
                ),
              for (final u in units) _UnitCard(unit: u, keep: keep),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.unit, required this.keep});
  final Unit unit;
  final bool Function(Topic) keep;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final done = unit.topics.where((t) => s.statusOf(t.id) == TopicStatus.done).length;
    final color = unit.subject.color;
    final topics = unit.topics.where(keep).toList();
    final kz = unit.outcomeCount;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            shape: const RoundedRectangleBorder(),
            collapsedShape: const RoundedRectangleBorder(),
            tilePadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
            childrenPadding: const EdgeInsets.only(bottom: 6),
            iconColor: p.muted,
            collapsedIconColor: p.muted,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tag(unit.grade == 0 ? 'Genel' : '${unit.grade}. Sınıf', color: color),
                    Tag(unit.grade == 0 ? 'Ek' : 'Tema ${unit.no}'),
                    if (unit.hours != null)
                      Text('${unit.hours} ders saati', style: TextStyle(color: p.faint, fontSize: 11.5)),
                    if (unit.topics.length > 1)
                      ActionChip(
                        avatar: Icon(Icons.insights_rounded, size: 16, color: p.accent),
                        label: const Text('Bitirirsen?'),
                        visualDensity: VisualDensity.compact,
                        labelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.accent),
                        onPressed: () => showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => AppScope(
                            state: AppScope.read(context),
                            child: SafeArea(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                child: TopicOutlookCard.group(topics: unit.topics.toList(), title: unit.name.toUpperCase()),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(unit.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                  '$done/${unit.topics.length} konu bitti${kz > 0 ? ' • $kz kazanım' : ''}',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Bar(value: unit.topics.isEmpty ? 0 : done / unit.topics.length, color: color, height: 4),
              ],
            ),
            children: [
              if (unit.outcomes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 12, 4),
                  child: KazanimList(title: 'Temanın genel kazanımları', items: unit.outcomes, color: color),
                ),
              for (final t in topics) TopicRow(topic: t),
            ],
          ),
        ),
      ),
    );
  }
}

/// Açılıp kapanan kazanım (öğrenme çıktısı) listesi.
class KazanimList extends StatefulWidget {
  const KazanimList({super.key, required this.items, required this.color, this.title, this.initiallyOpen = false});
  final List<Kazanim> items;
  final Color color;
  final String? title;
  final bool initiallyOpen;

  @override
  State<KazanimList> createState() => _KazanimListState();
}

class _KazanimListState extends State<KazanimList> {
  late bool open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => open = !open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Icons.chevron_right_rounded, size: 18, color: widget.color),
                ),
                Flexible(
                  child: Text(
                    widget.title ?? '${widget.items.length} kazanım',
                    style: TextStyle(color: widget.color, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ),
                if (widget.title != null) ...[
                  const SizedBox(width: 6),
                  Text('${widget.items.length}', style: TextStyle(color: p.faint, fontSize: 12)),
                ],
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final k in widget.items)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 4, left: 4),
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: widget.color.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: widget.color, width: 3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              k.code,
                              style: TextStyle(color: widget.color, fontWeight: FontWeight.w800, fontSize: 11),
                            ),
                            const SizedBox(height: 2),
                            Text(k.text, style: TextStyle(color: p.text, fontSize: 13, height: 1.3)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Tek bir konu satırı: kod, ad, hedef, işaret kutusu; altında açılır kazanımlar.
class TopicRow extends StatelessWidget {
  const TopicRow({super.key, required this.topic, this.showSubject = false});
  final Topic topic;
  final bool showSubject;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final st = s.statusOf(topic.id);
    final stats = s.statsOf(topic.id);
    final tq = s.targetQuestions(topic);
    final done = st == TopicStatus.done;
    final color = topic.subject.color;
    final mastery = s.masteryOf(topic);
    final lv = s.progress[topic.id]?.level;

    return InkWell(
      onTap: () => showTopicSheet(context, topic),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 54,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  topic.code,
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: done ? p.faint : color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showSubject)
                    Text(
                      topic.subject.fullName,
                      style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  Text(
                    topic.name,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: done ? p.muted : p.text),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (mastery > 0 || s.isMeasured(topic.id)) ...[
                        Tag(
                          lv != null ? '${levelShort[lv]} %${(mastery * 100).round()}' : '%${(mastery * 100).round()}',
                          color: masteryColor(mastery),
                        ),
                        const SizedBox(width: 6),
                        if (s.examHit(topic.id).penalty >= 0.01 && s.baseMasteryOf(topic) > 0) ...[
                          Tag('deneme −%${((s.baseMasteryOf(topic) - mastery) * 100).round()}', color: p.danger),
                          const SizedBox(width: 6),
                        ],
                      ] else if (st == TopicStatus.studying) ...[
                        Tag('Çalışılıyor', color: p.info),
                        const SizedBox(width: 6),
                      ],
                      if (topicAccTag(context, topic.id) case final tag?) ...[tag, const SizedBox(width: 6)],
                      Flexible(
                        child: Text(
                          '${stats.questions}/$tq soru • ${s.targetMinutes(topic)} dk',
                          style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                s.toggleDone(topic.id);
              },
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: done
                    ? Icon(Icons.check_circle_rounded, key: const ValueKey(1), color: p.success, size: 28)
                    : Icon(Icons.radio_button_unchecked_rounded, key: const ValueKey(0), color: p.faint, size: 28),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Konu ayrıntı sayfası (alt sayfa)
// ---------------------------------------------------------------------------

Future<void> showTopicSheet(BuildContext context, Topic topic) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _TopicSheet(topic: topic),
);

class _TopicSheet extends StatefulWidget {
  const _TopicSheet({required this.topic});
  final Topic topic;

  @override
  State<_TopicSheet> createState() => _TopicSheetState();
}

class _TopicSheetState extends State<_TopicSheet> {
  late final TextEditingController note;
  late final AppState _state;
  int addQ = 0, addC = 0, addW = 0, addM = 0;

  @override
  void initState() {
    super.initState();
    _state = AppScope.read(context);
    note = TextEditingController(text: _state.progressOf(widget.topic.id).note);
  }

  @override
  void dispose() {
    final s = _state;
    if (s.progressOf(widget.topic.id).note != note.text) s.setNote(widget.topic.id, note.text);
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t = widget.topic;
    final pr = s.progressOf(t.id);
    final stats = s.statsOf(t.id);
    final tq = s.targetQuestions(t);
    final tm = s.targetMinutes(t);
    final acc = stats.correct + stats.wrong == 0 ? null : stats.correct / (stats.correct + stats.wrong);
    final topicLogs = s.logs.where((l) => l.topicId == t.id).toList().reversed.take(6).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Row(
            children: [
              Tag(t.code, color: t.subject.color, filled: false),
              const SizedBox(width: 6),
              Tag(t.subject.fullName),
              const SizedBox(width: 6),
              Flexible(child: Tag(t.unit.gradeLabel)),
            ],
          ),
          const SizedBox(height: 10),
          Text(t.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(t.unit.name, style: TextStyle(color: p.muted)),
          const SizedBox(height: 14),
          KnowPanel(topic: t),
          const SizedBox(height: 10),
          TopicVideoRow(topic: t),
          const SizedBox(height: 10),
          TopicOutlookCard(topic: t),
          _KazanimStats(topic: t),
          const SizedBox(height: 16),
          SegmentedButton<TopicStatus>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TopicStatus.none, label: Text('Başlamadım')),
              ButtonSegment(value: TopicStatus.studying, label: Text('Çalışıyorum')),
              ButtonSegment(value: TopicStatus.done, label: Text('Bitti')),
            ],
            selected: {pr.status},
            onSelectionChanged: (v) {
              HapticFeedback.selectionClick();
              s.setStatus(t.id, v.first);
            },
          ),
          if (pr.status == TopicStatus.done && pr.nextReview != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.replay_rounded, size: 16, color: p.success),
                const SizedBox(width: 6),
                Text(
                  'Sıradaki tekrar: ${relativeDay(pr.nextReview!)} (${pr.reviewStage + 1}/${reviewIntervals.length})',
                  style: TextStyle(color: p.success, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              avatar: Icon(Icons.school_rounded, size: 18, color: s.isSchoolTopic(t.id) ? p.accentInk : p.muted),
              label: const Text('Okulda bu konudayız'),
              selected: s.isSchoolTopic(t.id),
              showCheckmark: false,
              selectedColor: p.accent,
              labelStyle: TextStyle(fontWeight: FontWeight.w700, color: s.isSchoolTopic(t.id) ? p.accentInk : p.text),
              onSelected: (v) {
                HapticFeedback.selectionClick();
                s.setSchoolTopic(t.subject.id, v ? t.id : null);
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: 'Çözülen',
                  value: '${stats.questions}/$tq',
                  progress: stats.questions / (tq == 0 ? 1 : tq),
                  color: t.subject.color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'Süre',
                  value: '${stats.minutes}/$tm dk',
                  progress: stats.minutes / (tm == 0 ? 1 : tm),
                  color: p.info,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'Başarı',
                  value: acc == null ? '—' : '%${(acc * 100).round()}',
                  progress: acc ?? 0,
                  color: p.success,
                ),
              ),
            ],
          ),
          _GuideBlock(topic: t),
          SectionTitle(
            'Kontrol listesi',
            padding: const EdgeInsets.fromLTRB(0, 22, 0, 8),
            trailing: Text(
              '${s.checklistProgress(t.id).done}/${s.checklistProgress(t.id).total}',
              style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
          _Checklist(topic: t),
          const SectionTitle('Kaynak basamağı', padding: EdgeInsets.fromLTRB(0, 22, 0, 10)),
          StageIndicator(state: s, topic: t),
          const SectionTitle('Hedef', padding: EdgeInsets.fromLTRB(0, 22, 0, 10)),
          Row(
            children: [
              Expanded(
                child: Stepper2(
                  label: 'Dakika',
                  value: tm,
                  step: 5,
                  onChanged: (v) => s.setTargets(t.id, minutes: v, questions: pr.targetQuestions),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Stepper2(
                  label: 'Soru',
                  value: tq,
                  step: 5,
                  onChanged: (v) => s.setTargets(t.id, minutes: pr.targetMinutes, questions: v),
                ),
              ),
            ],
          ),
          const SectionTitle('Çalışma ekle', padding: EdgeInsets.fromLTRB(0, 22, 0, 10)),
          Row(
            children: [
              Expanded(
                child: Stepper2(label: 'Soru', value: addQ, step: 5, onChanged: (v) => setState(() => addQ = v)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Stepper2(label: 'Dakika', value: addM, step: 5, onChanged: (v) => setState(() => addM = v)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Stepper2(
                  label: 'Doğru',
                  value: addC,
                  color: p.success,
                  max: addQ - addW,
                  onChanged: (v) => setState(() => addC = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Stepper2(
                  label: 'Yanlış',
                  value: addW,
                  color: p.danger,
                  max: addQ - addC,
                  onChanged: (v) => setState(() => addW = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: addQ == 0 && addM == 0
                ? null
                : () {
                    final log = StudyLog(
                      id: newId(),
                      date: DateTime.now(),
                      topicId: t.id,
                      subjectId: t.subject.id,
                      minutes: addM,
                      questions: addQ,
                      correct: addC,
                      wrong: addW,
                    );
                    s.addLog(log);
                    if (s.statusOf(t.id) == TopicStatus.none) s.setStatus(t.id, TopicStatus.studying);
                    setState(() => addQ = addC = addW = addM = 0);
                    toast(context, 'Kaydedildi', action: 'Düzenle', onAction: editLaterAction(context, [log]));
                  },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Kaydı ekle'),
          ),
          if (topicLogs.isNotEmpty) ...[
            const SectionTitle('Son kayıtlar', padding: EdgeInsets.fromLTRB(0, 22, 0, 8)),
            for (final l in topicLogs)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history_rounded, color: p.faint, size: 20),
                title: Text(
                  '${l.questions} soru • ${l.minutes} dk',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${fmtDateShort(l.date)} • D ${l.correct} / Y ${l.wrong}',
                  style: TextStyle(color: p.muted),
                ),
                onTap: () => showLogEditSheet(context, l),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Düzenle (saat, konu, soru)',
                    icon: Icon(Icons.edit_rounded, size: 18, color: p.accent),
                    onPressed: () => showLogEditSheet(context, l),
                  ),
                  IconButton(
                    tooltip: 'Kaydı sil',
                    icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
                    onPressed: () => s.removeLog(l.id),
                  ),
                ]),
              ),
          ],
          const SectionTitle('Notlar', padding: EdgeInsets.fromLTRB(0, 22, 0, 10)),
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(hintText: 'Kaynak, sayfa aralığı, zorlandığın noktalar…'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Konu rehberi ve kontrol listesi
// ---------------------------------------------------------------------------

class _GuideBlock extends StatelessWidget {
  const _GuideBlock({required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = s.guideOf(topic.id);
    if (g == null) return const SizedBox.shrink();
    final school = s.isSchoolTopic(topic.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Konu rehberi', padding: EdgeInsets.fromLTRB(0, 22, 0, 10)),
        if (g.summary.isNotEmpty)
          Panel(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_rounded, color: p.accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(g.summary, style: const TextStyle(height: 1.45, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        _GuideSection(
          title: 'Ders öncesi bilmen gerekenler',
          icon: Icons.foundation_rounded,
          color: p.info,
          items: g.prereqs,
          expanded: school,
        ),
        _GuideSection(
          title: 'Hoca anlatırken dikkat et',
          icon: Icons.hearing_rounded,
          color: p.success,
          items: g.listen,
          expanded: school,
        ),
        _GuideSection(
          title: 'Hocaya sorabileceğin sorular',
          icon: Icons.record_voice_over_rounded,
          color: p.accent,
          items: g.ask,
          expanded: school,
          footer:
              'Ders sonunda ya da teneffüste sor. Konuya önceden çalıştığını gösterir, '
              'cevabını da notlarına ekle.',
        ),
        _GuideSection(
          title: 'Sık yapılan hatalar',
          icon: Icons.warning_amber_rounded,
          color: p.danger,
          items: g.pitfalls,
        ),
      ],
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
    this.expanded = false,
    this.footer,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> items;
  final bool expanded;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: expanded,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          leading: Icon(icon, color: color, size: 20),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          trailing: Text(
            '${items.length}',
            style: TextStyle(color: p.muted, fontWeight: FontWeight.w800),
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final it in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Icon(Icons.circle, size: 6, color: color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(it, style: const TextStyle(height: 1.45, fontSize: 13.5))),
                  ],
                ),
              ),
            if (footer != null) Text(footer!, style: TextStyle(color: p.faint, fontSize: 12, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

class _Checklist extends StatelessWidget {
  const _Checklist({required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final items = s.checklistOf(topic.id);
    final pr = s.progressOf(topic.id);
    final tested = pr.qz.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
            child: Text(
              'Sen işaretlemiyorsun: maddeyi test et, doğru yaptıkça kendiliğinden işaretlenir.',
              style: TextStyle(color: p.muted, fontSize: 12, height: 1.3),
            ),
          ),
          for (var i = 0; i < items.length; i++)
            InkWell(
              onTap: () => openTopicQuiz(context, topic, only: i),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                child: Row(
                  children: [
                    ItemMark(score: pr.qz[i], manual: !tested && pr.checks.contains(i)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(items[i], style: const TextStyle(fontSize: 13.5, height: 1.35)),
                          Text(
                            pr.qz[i] == null
                                ? (!tested && pr.checks.contains(i) ? 'Kendin işaretlemiştin • testle doğrula' : 'Ölçülmedi')
                                : '%${(pr.qz[i]! * 100).round()} ${pr.qz[i]! >= 0.75 ? '• yapabiliyorsun' : '• oturmadı'}',
                            style: TextStyle(color: p.faint, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Text('Test et', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    Icon(Icons.chevron_right_rounded, color: p.faint, size: 18),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.progress, required this.color});
  final String label;
  final String value;
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.cardHi,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          const SizedBox(height: 8),
          Bar(value: progress, color: color, height: 4),
        ],
      ),
    );
  }
}


/// Kazanım (öğrenme çıktısı) bazında kronometre kayıtları: soru, doğruluk, süre.
class _KazanimStats extends StatelessWidget {
  const _KazanimStats({required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final st = s.kazanimStats(topic.id);
    final names = {for (final k in [...topic.outcomes, ...topic.unit.outcomes]) k.code: k.text};
    if (st.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Kazanım bazında', style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          for (final e in st.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${e.key} ${names[e.key] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    [
                      if (e.value.questions > 0) '${e.value.questions} soru',
                      if (e.value.correct + e.value.wrong > 0) '%${(e.value.correct * 100 / (e.value.correct + e.value.wrong)).round()} başarı',
                      if (e.value.minutes > 0) fmtMinutes(e.value.minutes),
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
