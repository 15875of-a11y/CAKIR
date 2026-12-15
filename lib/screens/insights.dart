import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'level_scan.dart';
import 'topics.dart' show showTopicSheet;

// ---------------------------------------------------------------------------
// Seviye haritası: her kare bir konu, renk = ne kadar bildiğin
// ---------------------------------------------------------------------------

class MasteryMap extends StatefulWidget {
  const MasteryMap({super.key});

  @override
  State<MasteryMap> createState() => _MasteryMapState();
}

class _MasteryMapState extends State<MasteryMap> {
  String examId = 'tyt';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final exams = [
      for (final e in s.curriculum.exams)
        if (!(s.settings.field == 'DİL' && e.id == 'ayt')) e,
    ];
    final exam = exams.firstWhere((e) => e.id == examId, orElse: () => exams.first);
    final ep = s.examProgress(exam);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Seviye haritan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              for (final e in exams)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(e.name),
                    selected: e.id == exam.id,
                    onSelected: (_) => setState(() => examId = e.id),
                  ),
                ),
            ],
          ),
          Text(
            'Her kare bir konu. Gri = ölçülmedi. Kareye dokun, konuyu aç.',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          for (final sub in s.visibleSubjects(exam)) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    sub.short,
                    style: TextStyle(color: sub.color, fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
                Expanded(
                  child: Wrap(
                    spacing: 3,
                    runSpacing: 3,
                    children: [
                      for (final t in sub.topics)
                        Tooltip(
                          message: t.name,
                          child: GestureDetector(
                            onTap: () => showTopicSheet(context, t),
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: s.isMeasured(t.id) || s.masteryOf(t) > 0
                                    ? masteryColor(s.masteryOf(t))
                                    : p.border,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 34,
                  child: Text(
                    '%${(s.subjectProgress(sub).mastery * 100).round()}',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 11.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '%${(ep.mastery * 100).round()} hakimiyet • ${ep.measured}/${ep.total} ölçüldü',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => openLevelScan(context, examId: exam.id),
                child: const Text('Ölçmeye devam'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Zayıf konular: düşük seviye ya da düşük başarı → tek dokunuşla plana ekle
// ---------------------------------------------------------------------------

class WeakTopic {
  WeakTopic(this.topic, this.mastery, this.reason);
  final Topic topic;
  final double mastery;
  final String reason;
}

List<WeakTopic> weakTopics(AppState s, {int limit = 6}) {
  final out = <WeakTopic>[];
  for (final e in s.curriculum.exams) {
    for (final sub in s.visibleSubjects(e)) {
      for (final t in sub.topics) {
        final st = s.statsOf(t.id);
        final answered = st.correct + st.wrong;
        final acc = answered >= 10 ? st.correct / answered : null;
        final m = s.masteryOf(t);
        final lv = s.progress[t.id]?.level;
        if (lv != null && lv <= 1) {
          out.add(WeakTopic(t, m, 'Seviyen: ${levelNames[lv]}'));
        } else if (acc != null && acc < .6) {
          out.add(WeakTopic(t, math.min(m, acc), 'Başarın %${(acc * 100).round()} ($answered soru)'));
        } else if (lv == 2) {
          out.add(WeakTopic(t, m, 'Temel seviye: orta sorulara geç'));
        }
      }
    }
  }
  out.sort((a, b) => a.mastery.compareTo(b.mastery));
  return out.take(limit).toList();
}

class WeakTopicsCard extends StatelessWidget {
  const WeakTopicsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final list = weakTopics(s);
    if (list.isEmpty) {
      return Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.speed_rounded, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Zayıf konularını bulmam için seviye ölç ya da soru çözüp doğru/yanlış gir.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    final t0 = today();
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('En zayıftan başlayarak. "+ Bugün" ile plana ekle.', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 6),
          for (final w in list)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showTopicSheet(context, w.topic),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 34,
                      decoration: BoxDecoration(color: masteryColor(w.mastery), borderRadius: BorderRadius.circular(4)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.topic.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          Text(
                            '${w.topic.subject.fullName} • ${w.reason}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    (s.tasksOn(t0).any((x) => x.topicIds.contains(w.topic.id)) ||
                            s.picksOn(t0).any((x) => x.topicId == w.topic.id))
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Icon(Icons.check_rounded, color: p.success, size: 20),
                          )
                        : TextButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              if (s.selfPlan) {
                                s.addPick(StudyPick(id: newId(), date: t0, subjectId: w.topic.subject.id, topicId: w.topic.id, minutes: 45));
                                toast(context, 'Bugüne 45 dk eklendi');
                                return;
                              }
                              s.addTask(
                                PlanTask(
                                  id: newId(),
                                  date: t0,
                                  kind: TaskKind.study,
                                  title: w.topic.name,
                                  subtitle: 'Zayıf konu: özet + 25 soru, yanlışları not al',
                                  subjectId: w.topic.subject.id,
                                  topicIds: [w.topic.id],
                                  minutes: 45,
                                  questions: 25,
                                  auto: false,
                                ),
                              );
                              toast(context, 'Bugünün planına eklendi');
                            },
                            child: const Text('+ Bugün'),
                          ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Son 7 gün: günlük soru çubukları, süre, başarı, geçen haftaya göre değişim
// ---------------------------------------------------------------------------

class WeekSummaryCard extends StatelessWidget {
  const WeekSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final from = addDays(t0, -6);
    final q = List<int>.filled(7, 0), m = List<int>.filled(7, 0);
    var c = 0, w = 0, prevQ = 0, prevM = 0;
    for (final l in s.logs) {
      final d = dayOf(l.date);
      final i = daysBetween(from, d);
      if (i >= 0 && i < 7) {
        q[i] += l.questions;
        m[i] += l.minutes;
        c += l.correct;
        w += l.wrong;
      } else if (i >= -7 && i < 0) {
        prevQ += l.questions;
        prevM += l.minutes;
      }
    }
    final tq = q.fold(0, (a, b) => a + b), tm = m.fold(0, (a, b) => a + b);
    final maxQ = math.max(1, q.reduce(math.max));
    final best = q.indexOf(q.reduce(math.max));
    final doneTopics = s.progress.values
        .where((x) => x.status == TopicStatus.done && x.doneAt != null && !dayOf(x.doneAt!).isBefore(from))
        .length;
    String delta(int now, int prev) {
      if (prev == 0) return now == 0 ? '' : ' • yeni';
      final d = ((now - prev) * 100 / prev).round();
      return d >= 0 ? ' • ↑%$d' : ' • ↓%${-d}';
    }

    const days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (q[i] > 0)
                            Text(
                              '${q[i]}',
                              style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700),
                            ),
                          const SizedBox(height: 2),
                          Container(
                            height: math.max(3, 62 * q[i] / maxQ).toDouble(),
                            decoration: BoxDecoration(
                              color: q[i] == 0 ? p.border : (i == 6 ? p.accent : p.accent.withValues(alpha: .55)),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            days[addDays(from, i).weekday - 1],
                            style: TextStyle(
                              fontSize: 10.5,
                              color: i == 6 ? p.text : p.faint,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text(
                '${fmtInt(tq)} soru${delta(tq, prevQ)}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Text(
                '${fmtMinutes(tm)}${delta(tm, prevM)}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              if (c + w > 0)
                Text(
                  'Başarı %${(c * 100 / (c + w)).round()}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              Text('$doneTopics konu bitti', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
          if (tq > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'En verimli gün: ${days[addDays(from, best).weekday - 1]} (${q[best]} soru)',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
