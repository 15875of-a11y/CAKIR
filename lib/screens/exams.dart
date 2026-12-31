import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'report_actions.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/line_chart.dart';
import 'exam_analysis_screen.dart';
import 'exam_files.dart';
import 'roadmap_screen.dart';
import 'rank_sim_screen.dart';
import 'topic_stats.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  /// 0 özet, 1 konular, 2 denemeler.
  static int view = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final showAyt = s.settings.field != 'DİL';
    // Son açık sekme; yoksa en son girilen denemenin türü (AYT girdiysen AYT açılır).
    var kind = s.examTab;
    if (kind.isEmpty) {
      DateTime at(MockExam m) => m.addedAt ?? m.date;
      final last = s.mockExams.isEmpty ? null : (s.mockExams.toList()..sort((a, b) => at(a).compareTo(at(b)))).last;
      kind = last?.kind ?? 'TYT';
    }
    if (!showAyt) kind = 'TYT';
    final list = s.examsOf(kind);
    final sections = sectionsFor(kind, s.settings.field);
    final maxNet = sections.fold<int>(0, (a, x) => a + x.count).toDouble();
    final color = kind == 'TYT' ? p.info : const Color(0xFFA78BFA);

    final nets = [for (final m in list) m.net];
    final avg = nets.isEmpty ? 0.0 : nets.reduce((a, b) => a + b) / nets.length;
    final best = nets.isEmpty ? 0.0 : nets.reduce((a, b) => a > b ? a : b);
    final last5 = list.length > 5 ? list.sublist(list.length - 5) : list;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addMenu(context, kind),
        icon: const Icon(Icons.add_rounded),
        label: Text('$kind denemesi'),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
              children: [
                Text('Denemeler', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 2),
                Text('Net = Doğru − Yanlış ÷ 4', style: TextStyle(color: p.muted, fontSize: 13)),
                const SizedBox(height: 16),
                if (showAyt)
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'TYT', label: Text('TYT')),
                        ButtonSegment(value: 'AYT', label: Text('AYT')),
                      ],
                      selected: {kind},
                      onSelectionChanged: (v) => setState(() => s.examTab = v.first),
                    ),
                  ),
                if (list.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Özet')),
                        ButtonSegment(value: 1, label: Text('Eksikler')),
                        ButtonSegment(value: 2, label: Text('Liste')),
                      ],
                      selected: {view},
                      onSelectionChanged: (v) => setState(() => view = v.first),
                    ),
                  ),
                ],
                if (list.isEmpty || view == 0) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Son net',
                          value: list.isEmpty ? '—' : fmtNet(list.last.net),
                          icon: Icons.flag_rounded,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Ortalama',
                          value: list.isEmpty ? '—' : fmtNet(avg),
                          icon: Icons.functions_rounded,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'En iyi',
                          value: list.isEmpty ? '—' : fmtNet(best),
                          icon: Icons.emoji_events_rounded,
                          color: p.success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Net gelişimi', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            const Spacer(),
                            Text(
                              '${list.length} deneme',
                              style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (list.isEmpty)
                          SizedBox(
                            height: 120,
                            child: Center(
                              child: Text(
                                'İlk denemeni ekleyince grafik burada çıkacak',
                                style: TextStyle(color: p.faint),
                              ),
                            ),
                          )
                        else
                          NetLineChart(
                            values: nets,
                            labels: [for (final m in list) fmtDateShort(m.date)],
                            color: color,
                            maxY: maxNet,
                          ),
                      ],
                    ),
                  ),
                  if (s.mockExams.isNotEmpty) ...[const SizedBox(height: 12), const RoadmapCard(), const SizedBox(height: 12), const RankSimCard()],
                  if (list.isNotEmpty) ...[
                    SectionTitle(
                      'Son deneme',
                      trailing: TextButton(
                        onPressed: () => openExamAnalysis(context, list.last.id),
                        child: const Text('Analizi aç'),
                      ),
                    ),
                    ExamWarningsPanel(exam: list.last, limit: 5),
                  ],
                  const SizedBox(height: 12),
                  const ReportButtons(),
                ],
                if (list.isNotEmpty && view == 1) ...[
                  const SizedBox(height: 4),
                  const GapMapCard(),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => openTopicStats(context),
                    icon: const Icon(Icons.bar_chart_rounded, size: 18),
                    label: const Text('Konu konu soru, doğru, yanlış'),
                  ),
                  const SectionTitle('Ders ortalamaları (son 5)'),
                  Panel(
                    child: Column(
                      children: [
                        for (final sec in sections)
                          _SectionAvgRow(
                            section: sec,
                            avg: _avg(last5, sec.key),
                            count: _avgCount(last5, sec),
                            color: color,
                          ),
                      ],
                    ),
                  ),
                ],
                if (list.isNotEmpty && view == 2) ...[
                  SectionTitle(
                    'Tüm denemeler',
                    trailing: TextButton.icon(
                      onPressed: () => showExamHistory(context),
                      icon: const Icon(Icons.history_rounded, size: 18),
                      label: const Text('Tarihçe'),
                    ),
                  ),
                  for (final m in list.reversed) _ExamCard(exam: m, color: color),
                ],
                if (list.isEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(
                    child: EmptyState(
                      icon: Icons.insights_rounded,
                      title: 'Henüz deneme yok',
                      message:
                          'Çözdüğün denemenin her dersi için doğru ve yanlış sayılarını gir; '
                          'ÇAKIR netini hesaplasın ve gelişimini çizsin.',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _avgCount(List<MockExam> list, ExamSection sec) {
    final xs = [
      for (final m in list)
        if (m.scores[sec.key] != null) m.countOf(sec),
    ];
    if (xs.isEmpty) return sec.count;
    return (xs.reduce((a, b) => a + b) / xs.length).round();
  }

  double? _avg(List<MockExam> list, String key) {
    final xs = [
      for (final m in list)
        if (m.scores[key] != null) m.scores[key]!.net,
    ];
    if (xs.isEmpty) return null;
    return xs.reduce((a, b) => a + b) / xs.length;
  }
}

class _SectionAvgRow extends StatelessWidget {
  const _SectionAvgRow({required this.section, required this.avg, required this.count, required this.color});
  final ExamSection section;
  final double? avg;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final v = avg == null ? 0.0 : (avg! / count).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 124,
            child: Text(
              section.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Bar(value: v, color: color, height: 7),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 64,
            child: Text(
              avg == null ? '—' : '${fmtNet(avg!)}/$count',
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: avg == null ? p.faint : p.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.exam, required this.color});
  final MockExam exam;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final sections = sectionsFor(exam.kind, s.settings.field);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => openExamAnalysis(context, exam.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exam.name.isEmpty ? '${exam.kind} Denemesi' : exam.name,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      Text(
                        [
                          fmtDate(exam.date),
                          if (exam.addedAt != null) 'girildi ${fmtStamp(exam.addedAt!)}',
                        ].join(' • '),
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      fmtNet(exam.net),
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 24, color: color, letterSpacing: -0.5),
                    ),
                    Text(
                      'net',
                      style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                ExamMenuButton(
                  exam: exam,
                  onEdit: () => openExamEditor(context, kind: exam.kind, existing: exam),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final sec in sections)
                  if (exam.scores[sec.key] != null)
                    Tag('${sec.name.split(' ').first} ${fmtNet(exam.scores[sec.key]!.net)}'),
                if (exam.missed.isNotEmpty)
                  Tag('${exam.missed.length} eksik konu', color: p.danger, icon: Icons.flag_rounded),
                if (exam.fileKey != null || exam.pdfUrl.isNotEmpty) Tag('PDF', icon: Icons.picture_as_pdf_rounded),
                if (exam.videoUrl.isNotEmpty) Tag('Video çözüm', icon: Icons.play_circle_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Deneme ekle / düzenle
// ---------------------------------------------------------------------------

void openExamEditor(BuildContext context, {required String kind, MockExam? existing}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ExamEditor(kind: kind, existing: existing),
    ),
  );
}

class ExamEditor extends StatefulWidget {
  const ExamEditor({super.key, required this.kind, this.existing});
  final String kind;
  final MockExam? existing;

  @override
  State<ExamEditor> createState() => _ExamEditorState();
}

class _ExamEditorState extends State<ExamEditor> {
  late String kind = widget.kind;
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late DateTime date = widget.existing?.date ?? DateTime.now();
  final Map<String, (int, int)> scores = {};
  final Map<String, int> totals = {};
  final Map<String, int> missed = {};

  @override
  void initState() {
    super.initState();
    widget.existing?.scores.forEach((k, v) {
      scores[k] = (v.correct, v.wrong);
      if (v.total != null) totals[k] = v.total!;
    });
    missed.addAll(widget.existing?.missed ?? const {});
  }

  int _count(ExamSection sec) => totals[sec.key] ?? sec.count;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final sections = sectionsFor(kind, s.settings.field);
    var total = 0.0, c = 0, w = 0, qCount = 0;
    for (final sec in sections) {
      final v = scores[sec.key] ?? (0, 0);
      total += v.$1 - v.$2 / 4;
      c += v.$1;
      w += v.$2;
      qCount += _count(sec);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '$kind denemesi ekle' : 'Denemeyi düzenle'),
        actions: [
          if (widget.existing != null)
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              tooltip: 'Sil',
              onPressed: () => confirmDeleteExam(context, widget.existing!, pop: true),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
            children: [
              if (s.settings.field != 'DİL') ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'TYT', label: Text('TYT denemesi')),
                    ButtonSegment(value: 'AYT', label: Text('AYT denemesi')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (v) => setState(() {
                    kind = v.first;
                    final keys = {for (final x in sectionsFor(kind, s.settings.field)) x.key};
                    scores.removeWhere((k, _) => !keys.contains(k));
                    totals.removeWhere((k, _) => !keys.contains(k));
                  }),
                ),
                const SizedBox(height: 12),
              ],
              Panel(
                gradient: LinearGradient(
                  colors: [p.accent.withValues(alpha: 0.18), p.card],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Toplam net',
                            style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            fmtNet(total),
                            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'D $c',
                          style: TextStyle(color: p.success, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Y $w',
                          style: TextStyle(color: p.danger, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'B ${qCount - c - w}',
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '$qCount soru',
                          style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Deneme adı',
                  hintText: 'ör. 345 TYT-3, Özdebir Türkiye Geneli',
                ),
              ),
              const SizedBox(height: 10),
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                radius: 14,
                color: p.cardHi,
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2024),
                    lastDate: DateTime(2032),
                  );
                  if (d != null) setState(() => date = d);
                },
                child: Row(
                  children: [
                    Icon(Icons.event_rounded, color: p.muted, size: 20),
                    const SizedBox(width: 10),
                    Text(fmtDate(date), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Text(
                      'Değiştir',
                      style: TextStyle(color: p.accent, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Dersler'),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  'Soru sayısı denemeden denemeye değişebilir; "soru" kutusundan düzelt. '
                  'Her dersin altından yanlış ya da boş yaptığın konuları işaretle; analiz buna göre çıkar.',
                  style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.45),
                ),
              ),
              for (final sec in sections)
                _SectionInput(
                  kind: kind,
                  section: sec,
                  count: _count(sec),
                  value: scores[sec.key] ?? (0, 0),
                  missed: missed,
                  onChanged: (v) => setState(() => scores[sec.key] = v),
                  onCount: (n) => setState(() {
                    if (n == sec.count) {
                      totals.remove(sec.key);
                    } else {
                      totals[sec.key] = n;
                    }
                    final v = scores[sec.key] ?? (0, 0);
                    final cc = v.$1.clamp(0, n);
                    scores[sec.key] = (cc, v.$2.clamp(0, n - cc));
                  }),
                  onMissed: (id, n) => setState(() {
                    if (n <= 0) {
                      missed.remove(id);
                    } else {
                      missed[id] = n;
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: FilledButton(
            onPressed: () {
              final exam = MockExam(
                id: widget.existing?.id ?? newId(),
                date: date,
                kind: kind,
                name: name.text.trim(),
                scores: {
                  for (final sec in sections)
                    if (scores[sec.key] != null)
                      sec.key: Score(scores[sec.key]!.$1, scores[sec.key]!.$2, totals[sec.key]),
                },
                missed: Map.of(missed),
              );
              s.saveMockExam(exam);
              HapticFeedback.mediumImpact();
              final nav = Navigator.of(context);
              nav.pop();
              if (widget.existing == null) openExamAnalysis(nav.context, exam.id);
            },
            child: const Text('Kaydet ve analiz et'),
          ),
        ),
      ),
    );
  }
}

class _SectionInput extends StatefulWidget {
  const _SectionInput({
    required this.kind,
    required this.section,
    required this.count,
    required this.value,
    required this.missed,
    required this.onChanged,
    required this.onCount,
    required this.onMissed,
  });

  final String kind;
  final ExamSection section;
  final int count;
  final (int, int) value;
  final Map<String, int> missed;
  final ValueChanged<(int, int)> onChanged;
  final ValueChanged<int> onCount;
  final void Function(String topicId, int n) onMissed;

  @override
  State<_SectionInput> createState() => _SectionInputState();
}

class _SectionInputState extends State<_SectionInput> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final sec = widget.section;
    final (c, w) = widget.value;
    final n = widget.count;
    final blank = n - c - w;
    final net = c - w / 4;
    final subjects = [
      for (final id in sectionSubjects[widget.kind]?[sec.key] ?? const <String>[])
        if (s.curriculum.subjectById[id] != null) s.curriculum.subjectById[id]!,
    ];
    final topicIds = {
      for (final sub in subjects)
        for (final t in sub.topics) t.id,
    };
    final marked = widget.missed.entries.where((e) => topicIds.contains(e.key)).fold(0, (a, e) => a + e.value);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(sec.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${fmtNet(net)} net',
                    style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _MiniCounter(
                  value: n,
                  min: 1,
                  max: 200,
                  suffix: 'soru',
                  highlight: n != sec.count,
                  onChanged: widget.onCount,
                ),
                const SizedBox(width: 10),
                Text(
                  'boş $blank',
                  style: TextStyle(color: p.faint, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                if (n != sec.count) ...[
                  const Spacer(),
                  Text('standart ${sec.count}', style: TextStyle(color: p.faint, fontSize: 11.5)),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _NumBox(
                    label: 'Doğru',
                    color: p.success,
                    value: c,
                    max: n - w,
                    onChanged: (v) => widget.onChanged((v, w)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _NumBox(
                    label: 'Yanlış',
                    color: p.danger,
                    value: w,
                    max: n - c,
                    onChanged: (v) => widget.onChanged((c, v)),
                  ),
                ),
              ],
            ),
            if (subjects.isNotEmpty) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                onPressed: () => setState(() => open = !open),
                icon: Icon(open ? Icons.expand_less_rounded : Icons.checklist_rounded, size: 19),
                label: Text(
                  marked == 0
                      ? 'Yanlış / boş konuları işaretle'
                      : '$marked soru işaretlendi${blank + w > 0 ? ' (yanlış+boş ${blank + w})' : ''}',
                ),
              ),
              if (open)
                for (final sub in subjects)
                  _TopicPicker(
                    subject: sub,
                    multi: subjects.length > 1,
                    missed: widget.missed,
                    onMissed: widget.onMissed,
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bir dersin konularını ünite ünite, işaretlenebilir liste olarak gösterir.
class _TopicPicker extends StatelessWidget {
  const _TopicPicker({required this.subject, required this.multi, required this.missed, required this.onMissed});
  final Subject subject;
  final bool multi;
  final Map<String, int> missed;
  final void Function(String topicId, int n) onMissed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (multi)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 0, 2),
            child: Text(
              subject.name,
              style: TextStyle(color: subject.color, fontWeight: FontWeight.w800),
            ),
          ),
        for (final u in subject.units) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 0, 4),
            child: Text(
              '${u.gradeLabel} • ${u.name}'.toUpperCase(),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.faint),
            ),
          ),
          for (final t in u.topics)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.selectionClick();
                onMissed(t.id, (missed[t.id] ?? 0) > 0 ? 0 : 1);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      (missed[t.id] ?? 0) > 0 ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      color: (missed[t.id] ?? 0) > 0 ? p.danger : p.faint,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: (missed[t.id] ?? 0) > 0 ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if ((missed[t.id] ?? 0) > 0)
                      _MiniCounter(
                        value: missed[t.id]!,
                        min: 0,
                        max: 40,
                        suffix: 'soru',
                        onChanged: (v) => onMissed(t.id, v),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _MiniCounter extends StatelessWidget {
  const _MiniCounter({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.suffix = '',
    this.highlight = false,
  });

  final int value;
  final int min;
  final int max;
  final String suffix;
  final bool highlight;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget btn(IconData i, int v) => InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: v < min || v > max ? null : () => onChanged(v),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(i, size: 16, color: p.muted),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: highlight ? p.accent.withValues(alpha: 0.12) : p.cardHi,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: highlight ? p.accent.withValues(alpha: 0.4) : p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, value - 1),
          Text(
            '$value $suffix',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: highlight ? p.accent : p.text),
          ),
          btn(Icons.add_rounded, value + 1),
        ],
      ),
    );
  }
}

/// Klavye ile hızlı sayı girişi + −/+ düğmeleri.
class _NumBox extends StatefulWidget {
  const _NumBox({
    required this.label,
    required this.color,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_NumBox> createState() => _NumBoxState();
}

class _NumBoxState extends State<_NumBox> {
  late final ctrl = TextEditingController(text: widget.value == 0 ? '' : '${widget.value}');

  @override
  void didUpdateWidget(_NumBox old) {
    super.didUpdateWidget(old);
    final cur = int.tryParse(ctrl.text) ?? 0;
    if (cur != widget.value) ctrl.text = widget.value == 0 ? '' : '${widget.value}';
  }

  void _set(int v) {
    final x = v.clamp(0, widget.max < 0 ? 0 : widget.max);
    widget.onChanged(x);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.cardHi,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => _set(widget.value - 1),
            icon: Icon(Icons.remove_rounded, size: 18, color: p.muted),
          ),
          Expanded(
            child: TextField(
              controller: ctrl,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: widget.color),
              decoration: InputDecoration(
                hintText: widget.label,
                hintStyle: TextStyle(color: p.faint, fontSize: 13, fontWeight: FontWeight.w600),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (t) {
                final v = int.tryParse(t) ?? 0;
                final clamped = v.clamp(0, widget.max < 0 ? 0 : widget.max);
                if (clamped != v) {
                  ctrl.text = '$clamped';
                  ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
                }
                widget.onChanged(clamped);
              },
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => _set(widget.value + 1),
            icon: Icon(Icons.add_rounded, size: 18, color: p.muted),
          ),
        ],
      ),
    );
  }
}

void _addMenu(BuildContext context, String kind) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text('$kind denemesini elle gir'),
              subtitle: const Text('Doğru / yanlış, soru sayısı, eksik konular'),
              onTap: () {
                Navigator.pop(c);
                openExamEditor(context, kind: kind);
              },
            ),
            ListTile(
              leading: const Icon(Icons.content_paste_rounded),
              title: Text('$kind sonuç metnini yapıştır'),
              subtitle: const Text('PDF karnesinden hazırlanan metin'),
              onTap: () {
                Navigator.pop(c);
                showImportExamDialog(context, kind: kind);
              },
            ),
          ],
        )),
      ),
    ),
  );
}
