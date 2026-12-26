import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../screens/topic_quiz.dart';
import '../theme.dart';
import 'common.dart';

/// Seviye rengi: kırmızı → turuncu → sarı → açık yeşil → yeşil.
Color levelColor(int level) => const [
  Color(0xFFF87171),
  Color(0xFFFB923C),
  Color(0xFFFACC15),
  Color(0xFFA3E635),
  Color(0xFF34D399),
][level.clamp(0, 4)];

/// Hakimiyet (0–1) rengi.
Color masteryColor(double m) => levelColor((m * 4).round());

/// 0–4 seviye seçici. Seçiliye tekrar dokununca temizlenir.
class LevelPicker extends StatelessWidget {
  const LevelPicker({super.key, required this.topic, this.compact = false});
  final Topic topic;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final lv = s.progress[topic.id]?.level;
    return Row(
      children: [
        for (var i = 0; i <= 4; i++) ...[
          if (i > 0) SizedBox(width: compact ? 4 : 6),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticFeedback.selectionClick();
                s.setLevel(topic.id, lv == i ? null : i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.symmetric(vertical: compact ? 7 : 10),
                decoration: BoxDecoration(
                  color: lv == i ? levelColor(i) : levelColor(i).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: lv == i ? levelColor(i) : p.border),
                ),
                child: Column(
                  children: [
                    Text(
                      '$i',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 13 : 16,
                        color: lv == i ? const Color(0xFF111111) : levelColor(i),
                      ),
                    ),
                    if (!compact)
                      Text(
                        levelShort[i],
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: lv == i ? const Color(0xFF111111) : p.muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Ne kadar biliyorum?" paneli: seviye, 10 soruluk mini test, kazanım işaretleri.
class KnowPanel extends StatefulWidget {
  const KnowPanel({super.key, required this.topic});
  final Topic topic;

  @override
  State<KnowPanel> createState() => _KnowPanelState();
}

class _KnowPanelState extends State<KnowPanel> {
  int correct = 7;
  bool testOpen = false;
  bool kzOpen = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t = widget.topic;
    final pr = s.progress[t.id];
    final m = s.masteryOf(t);
    final kz = pr?.kz ?? const <String, int>{};
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Ne kadar biliyorum?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              Text(
                '%${(m * 100).round()}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: masteryColor(m)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            quizSummary(s, t).isNotEmpty
                ? 'Seviyen: ${levelNames[pr!.level ?? 0]} • ${quizSummary(s, t)}'
                : pr?.level != null
                    ? 'Seviyen: ${levelNames[pr!.level!]} (kendin seçtin). Testle ölçünce yüzden çözdüklerine göre ayarlanır.'
                    : 'İşaretlemen gerekmiyor: testi çöz, yapabildiklerine göre yüzden ve seviyen kendiliğinden ayarlansın.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
          ),
          if (s.examHit(t.id).penalty >= 0.01 && s.baseMasteryOf(t) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Denemelerde ${s.examHit(t.id).missed} soru kaçtı${s.examHit(t.id).exams > 1 ? ' (${s.examHit(t.id).exams} denemede)' : ''}: '
                'yüzden %${((s.baseMasteryOf(t) - m) * 100).round()} düştü (%${(s.baseMasteryOf(t) * 100).round()} → %${(m * 100).round()}). '
                'Bu konuya soru ve süre girdikçe ya da seviyeni yeniden ölçünce geri gelir.',
                style: TextStyle(color: p.danger, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.35),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: t.subject.color, foregroundColor: Colors.white, minimumSize: const Size(0, 46)),
            onPressed: () => openTopicQuiz(context, t),
            icon: const Icon(Icons.quiz_rounded),
            label: Text(pr != null && pr.qz.isNotEmpty ? 'Yeni sorularla tekrar ölç' : 'Soru çözerek ölç (${s.checklistOf(t.id).length} madde)'),
          ),
          const SizedBox(height: 10),
          LevelPicker(topic: t),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => setState(() => testOpen = !testOpen),
                  icon: const Icon(Icons.quiz_rounded, size: 18),
                  label: const Text('Kitaptan 10 soru'),
                ),
              ),
              if (t.outcomes.isNotEmpty)
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => setState(() => kzOpen = !kzOpen),
                    icon: const Icon(Icons.checklist_rounded, size: 18),
                    label: Text('Kazanımlar ${kz.length}/${t.outcomes.length}'),
                  ),
                ),
            ],
          ),
          if (testOpen) ...[
            Text(
              'Kendi kitabından bu konudan 10 orta seviye soru çöz (süre tut, ~15 dk). Kaç doğru?',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Stepper2(
                    label: 'Doğru',
                    value: correct,
                    max: 10,
                    color: levelColor(levelFromTest(correct)),
                    onChanged: (v) => setState(() => correct = v),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    final lv = levelFromTest(correct);
                    s.setLevel(t.id, lv);
                    s.addLog(
                      StudyLog(
                        id: '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}t',
                        date: DateTime.now(),
                        topicId: t.id,
                        subjectId: t.subject.id,
                        questions: 10,
                        correct: correct,
                        wrong: 10 - correct,
                        minutes: 15,
                      ),
                    );
                    setState(() => testOpen = false);
                    toast(
                      context,
                      lv >= 3
                          ? 'Seviye ${levelShort[lv]} • bu konuyu baştan çalışma, tekrara koy'
                          : 'Seviye ${levelShort[lv]} • bu konuya emek lazım',
                    );
                  },
                  child: const Text('Kaydet'),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (kzOpen)
            for (final k in t.outcomes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: p.cardHi,
                    borderRadius: BorderRadius.circular(12),
                    border: Border(left: BorderSide(color: t.subject.color, width: 3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        k.code,
                        style: TextStyle(color: t.subject.color, fontWeight: FontWeight.w800, fontSize: 11),
                      ),
                      Text(k.text, style: const TextStyle(fontSize: 13, height: 1.3)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final (v, label) in const [
                            (0, 'Bilmiyorum'),
                            (1, 'Emin değilim'),
                            (2, 'Biliyorum'),
                          ]) ...[
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(9),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  s.setKazanim(t.id, k.code, kz[k.code] == v ? null : v);
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: kz[k.code] == v ? levelColor(v * 2) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: kz[k.code] == v ? levelColor(v * 2) : p.border),
                                  ),
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: kz[k.code] == v ? const Color(0xFF111111) : p.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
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
