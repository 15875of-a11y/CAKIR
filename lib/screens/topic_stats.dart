import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'today_log.dart';

/// Bir konunun toplamı: çalışma kayıtları + denemelerde kaçan sorular.
class TopicTotals {
  TopicTotals(this.topic);
  final Topic topic;
  int questions = 0, correct = 0, wrong = 0, minutes = 0;

  /// Denemelerde bu konudan kaçan (yanlış + boş) soru ve kaç denemede kaçtığı.
  int examMissed = 0, examCount = 0;

  int get blank => (questions - correct - wrong).clamp(0, questions);
  double? get rate => correct + wrong == 0 ? null : correct / (correct + wrong);
}

List<TopicTotals> topicTotals(AppState s) {
  final by = <String, TopicTotals>{};
  TopicTotals? of(String? id) {
    final t = id == null ? null : s.curriculum.topicById[id];
    return t == null ? null : by.putIfAbsent(id!, () => TopicTotals(t));
  }

  for (final l in s.logs) {
    final x = of(l.topicId);
    if (x == null) continue;
    x
      ..questions += l.questions
      ..correct += l.correct
      ..wrong += l.wrong
      ..minutes += l.minutes;
  }
  for (final m in s.mockExams) {
    for (final e in m.missed.entries) {
      final x = of(e.key);
      if (x == null) continue;
      x
        ..examMissed += e.value
        ..examCount += 1;
    }
  }
  return by.values.where((x) => x.questions > 0 || x.examMissed > 0 || x.minutes > 0).toList();
}

void openTopicStats(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TopicStatsScreen()));
}

class TopicStatsScreen extends StatefulWidget {
  const TopicStatsScreen({super.key});

  @override
  State<TopicStatsScreen> createState() => _TopicStatsScreenState();
}

class _TopicStatsScreenState extends State<TopicStatsScreen> {
  String sort = 'soru';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final all = topicTotals(s);
    int key(TopicTotals x) => switch (sort) {
      'yanlis' => x.wrong * 1000 + x.examMissed,
      'deneme' => x.examMissed * 1000 + x.examCount,
      _ => x.questions * 1000 + x.minutes,
    };
    final groups = <Subject, List<TopicTotals>>{};
    for (final x in all) {
      if (sort == 'deneme' && x.examMissed == 0) continue;
      if (sort == 'yanlis' && x.wrong == 0 && x.examMissed == 0) continue;
      groups.putIfAbsent(x.topic.unit.subject, () => []).add(x);
    }
    for (final l in groups.values) {
      l.sort((a, b) => key(b).compareTo(key(a)));
    }
    final subjects = groups.keys.toList()
      ..sort((a, b) => groups[b]!.fold<int>(0, (s, x) => s + key(x)).compareTo(groups[a]!.fold<int>(0, (s, x) => s + key(x))));

    final q = s.logs.fold<int>(0, (a, l) => a + l.questions);
    final c = s.logs.fold<int>(0, (a, l) => a + l.correct);
    final w = s.logs.fold<int>(0, (a, l) => a + l.wrong);
    final eC = s.mockExams.fold<int>(0, (a, m) => a + m.correct);
    final eW = s.mockExams.fold<int>(0, (a, m) => a + m.wrong);
    final eMiss = s.mockExams.fold<int>(0, (a, m) => a + m.missed.values.fold<int>(0, (x, y) => x + y));

    return Scaffold(
      appBar: AppBar(title: const Text('Konu konu sorular')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'stats-mic',
        onPressed: () => showDictationSheet(context, done: true),
        icon: const Icon(Icons.mic_rounded),
        label: const Text('Sesle gir'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 110),
            children: [
              _ScoreCard(
                icon: Icons.edit_note_rounded,
                title: 'Kendi çözdüğün sorular',
                total: q,
                correct: c,
                wrong: w,
                empty: 'Henüz soru girmedin. Çözdükçe "Sesle anlat" ya da "Elle ekle" ile gir.',
              ),
              if (s.mockExams.isNotEmpty) ...[
                const SizedBox(height: 10),
                _ScoreCard(
                  icon: Icons.assignment_rounded,
                  title: '${s.mockExams.length} denemede cevapladıkların',
                  total: eC + eW,
                  correct: eC,
                  wrong: eW,
                  extra: eMiss > 0 ? 'Yanlış ve boş toplam $eMiss sorunun konusunu işaretledin; aşağıda "Denemede" sekmesinde.' : null,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showDictationSheet(context, done: true),
                      icon: const Icon(Icons.mic_rounded, size: 18),
                      label: const Text('Sesle anlat'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showFreeLogSheet(context, day: today()),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Elle ekle'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Örn: "Üçgenlerden 40 soru çözdüm, 31 doğru 9 yanlış. Paragraftan 30 soru, 26 doğru."',
                style: TextStyle(color: p.faint, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'soru', label: Text('Çözülen')),
                  ButtonSegment(value: 'yanlis', label: Text('Yanlış')),
                  ButtonSegment(value: 'deneme', label: Text('Denemede')),
                ],
                selected: {sort},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => sort = v.first),
              ),
              const SizedBox(height: 12),
              if (subjects.isEmpty)
                Panel(
                  child: EmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'Henüz veri yok',
                    message: 'Soru çözünce sesle anlat ya da elle gir; denemelerde eksik konuları işaretle. Hepsi burada toplanır.',
                  ),
                )
              else
                for (final sb in subjects) _SubjectBlock(subject: sb, rows: groups[sb]!),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectBlock extends StatelessWidget {
  const _SubjectBlock({required this.subject, required this.rows});
  final Subject subject;
  final List<TopicTotals> rows;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final q = rows.fold<int>(0, (a, x) => a + x.questions);
    final c = rows.fold<int>(0, (a, x) => a + x.correct);
    final w = rows.fold<int>(0, (a, x) => a + x.wrong);
    final miss = rows.fold<int>(0, (a, x) => a + x.examMissed);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(width: 4, height: 22, decoration: BoxDecoration(color: subject.color, borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 8),
                Expanded(child: Text(subject.fullName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                Text(
                  [
                    '$q soru',
                    if (c + w > 0) 'D $c / Y $w',
                    if (miss > 0) 'denemede $miss',
                  ].join(' • '),
                  style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final x in rows) _TopicRow(x: x),
          ],
        ),
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.x});
  final TopicTotals x;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = x.rate;
    final rc = r == null
        ? p.faint
        : r >= 0.75
        ? p.success
        : r >= 0.5
        ? const Color(0xFFF59E0B)
        : p.danger;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(x.topic.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
              if (r != null)
                Text('%${(r * 100).round()}', style: TextStyle(color: rc, fontWeight: FontWeight.w800, fontSize: 13.5)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              '${x.questions} soru',
              if (x.correct + x.wrong > 0) 'D ${x.correct} • Y ${x.wrong}${x.blank > 0 ? ' • B ${x.blank}' : ''}',
              if (x.minutes > 0) fmtMinutes(x.minutes),
            ].join('  ·  '),
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          if (x.examMissed > 0)
            Text(
              'Denemelerde ${x.examMissed} soru kaçtı (${x.examCount} deneme)',
              style: TextStyle(color: p.danger, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          if (r != null) ...[
            const SizedBox(height: 4),
            Bar(value: r, color: rc, height: 4),
          ],
        ],
      ),
    );
  }
}

/// Doğru/yanlışı tek bakışta anlatan kart.
class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.icon, required this.title, required this.total, required this.correct, required this.wrong, this.empty, this.extra});
  final IconData icon;
  final String title;
  final int total, correct, wrong;
  final String? empty, extra;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final answered = correct + wrong;
    final rate = answered == 0 ? 0.0 : correct / answered;
    final tone = rate >= 0.75 ? p.success : rate >= 0.5 ? const Color(0xFFF59E0B) : p.danger;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: p.accent, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          if (answered > 0) Text('%${(rate * 100).round()} doğru', style: TextStyle(color: tone, fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
        if (answered == 0 && empty != null) ...[
          const SizedBox(height: 8),
          Text(empty!, style: TextStyle(color: p.muted, fontSize: 13)),
        ] else ...[
          const SizedBox(height: 10),
          Text.rich(TextSpan(children: [
            TextSpan(text: '$total soru', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
            TextSpan(text: total == answered ? '' : '  ($answered cevaplı)', style: TextStyle(color: p.muted, fontSize: 13)),
          ])),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(children: [
                Expanded(flex: correct == 0 ? 0 : correct, child: Container(color: p.success)),
                Expanded(flex: wrong == 0 ? 0 : wrong, child: Container(color: p.danger)),
                if (answered == 0) Expanded(child: Container(color: p.border)),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: p.success, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('$correct doğru', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(width: 14),
            Container(width: 10, height: 10, decoration: BoxDecoration(color: p.danger, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('$wrong yanlış', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ]),
          if (answered > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Her 10 sorunun ${(rate * 10).round()} tanesini doğru yapıyorsun.',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
          ],
          if (extra != null) ...[
            const SizedBox(height: 4),
            Text(extra!, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          ],
        ],
      ]),
    );
  }
}
