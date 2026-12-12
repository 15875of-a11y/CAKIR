import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';

void openLevelScan(BuildContext context, {String examId = 'tyt', String? subjectId}) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => LevelScanScreen(examId: examId, subjectId: subjectId),
  ),
);

/// Seviye tespiti: her konuya hızlıca 0–4 ver. Nerede olduğunu gör, bildiğini baştan çalışma.
class LevelScanScreen extends StatefulWidget {
  const LevelScanScreen({super.key, required this.examId, this.subjectId});
  final String examId;
  final String? subjectId;

  @override
  State<LevelScanScreen> createState() => _LevelScanScreenState();
}

class _LevelScanScreenState extends State<LevelScanScreen> {
  late String examId = widget.subjectId?.split('-').first ?? widget.examId;
  late String? subjectId = widget.subjectId;
  bool onlyUnmeasured = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final exam = s.curriculum.exam(examId) ?? s.curriculum.exams.first;
    final subjects = s.visibleSubjects(exam);
    final subject = subjects.firstWhere((x) => x.id == subjectId, orElse: () => subjects.first);
    final pr = s.subjectProgress(subject);
    final ep = s.examProgress(exam);

    return Scaffold(
      appBar: AppBar(title: const Text('Seviyemi ölç')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              Panel(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Her konuya dürüstçe 0–4 ver. Emin değilsen konuya dokun, 10 soruluk testle ölç.',
                      style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i <= 4; i++)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(color: levelColor(i), shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 4),
                              Text('$i ${levelNames[i]}', style: TextStyle(fontSize: 12, color: p.muted)),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Bar(value: ep.total == 0 ? 0 : ep.measured / ep.total, color: p.accent),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${exam.name}: ${ep.measured}/${ep.total} ölçüldü',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (s.curriculum.exams.length > 1)
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final e in s.curriculum.exams)
                      if (!(s.settings.field == 'DİL' && e.id == 'ayt'))
                        ButtonSegment(value: e.id, label: Text(e.name)),
                  ],
                  selected: {exam.id},
                  onSelectionChanged: (v) => setState(() {
                    examId = v.first;
                    subjectId = null;
                  }),
                ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final sb in subjects)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${sb.name} ${(s.subjectProgress(sb).mastery * 100).round()}%'),
                          selected: sb.id == subject.id,
                          onSelected: (_) => setState(() => subjectId = sb.id),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${subject.fullName} • %${(pr.mastery * 100).round()} • ${pr.measured}/${pr.total} ölçüldü',
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
                  FilterChip(
                    label: const Text('Ölçülmeyenler'),
                    selected: onlyUnmeasured,
                    onSelected: (v) => setState(() => onlyUnmeasured = v),
                  ),
                ],
              ),
              for (final u in subject.units)
                if (u.topics.any((t) => !onlyUnmeasured || !s.isMeasured(t.id))) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                    child: Text(
                      '${u.gradeLabel} • ${u.name}',
                      style: TextStyle(color: subject.color, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                  for (final t in u.topics)
                    if (!onlyUnmeasured || !s.isMeasured(t.id))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Panel(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          radius: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    t.code,
                                    style: TextStyle(color: subject.color, fontWeight: FontWeight.w800, fontSize: 12),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      t.name,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                    ),
                                  ),
                                  if (s.statusOf(t.id) == TopicStatus.done)
                                    Icon(Icons.check_circle_rounded, size: 18, color: p.success),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LevelPicker(topic: t, compact: true),
                            ],
                          ),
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
