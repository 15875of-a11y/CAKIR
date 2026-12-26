import 'dart:convert';

import 'package:cakir/models.dart';
import 'package:cakir/quiz.dart';
import 'package:cakir/sync_merge.dart';
import 'package:cakir/util.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  test('Gemini soruları ayrıştırılır, bozuklar atlanır', () {
    const t = '''```json
{"sorular": [
  {"m": 1, "zorluk": "orta", "soru": "2x + 3 = 11 ise x kaçtır?", "siklar": ["A) 2", "B) 3", "C) 4", "D) 5", "E) 6"], "cevap": "C", "aciklama": "2x = 8, x = 4."},
  {"m": 2, "soru": "Şıksız soru", "siklar": [], "cevap": "A"},
  {"m": 9, "soru": "Madde dışı", "siklar": ["1","2","3","4","5"], "cevap": "b",},
  {"m": 2, "soru": "Cevapsız", "siklar": ["1","2","3","4","5"], "cevap": "Z"}
]}
```''';
    final qs = parseQuiz(t, 3);
    expect(qs.length, 2);
    expect(qs[0].options, ['2', '3', '4', '5', '6']);
    expect(qs[0].answer, 2);
    expect(qs[0].item, 0);
    expect(qs[1].item, 0); // geçersiz madde numarası → ilk madde
    expect(qs[1].answer, 1);
    expect(parseQuiz('alakasız metin', 3), isEmpty);
  });

  test('istem konu, maddeler ve biçim içerir', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final p = quizPrompt(t, ['Birinci beceri', 'İkinci beceri']);
    expect(p, contains(t.name));
    expect(p, contains('2. İkinci beceri'));
    expect(p, contains('"sorular"'));
    expect(quizPrompt(t, ['a', 'b'], only: 1), contains('Yalnızca 2. madde'));
  });

  test('test sonucu maddeleri işaretler, yüzdeyi ve seviyeyi ayarlar; kendi işaretin sayılmaz', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final n = s.checklistOf(t.id).length;
    expect(n, greaterThanOrEqualTo(5));
    expect(s.checklistOf(t.id).first, isNot(contains('izledim')));
    // Eskiden: elle işaretlenen maddeler
    s.toggleCheck(t.id, 0);
    s.toggleCheck(t.id, 1);
    s.setLevel(t.id, 4); // kendi verdiğin "Zor" seviyesi
    expect(s.masteryOf(t), 1);

    final qs = [
      for (var i = 0; i < n; i++) ...[
        QuizQuestion(item: i, text: 'S$i a', options: const ['1', '2', '3', '4', '5'], answer: 0),
        QuizQuestion(item: i, text: 'S$i b', options: const ['1', '2', '3', '4', '5'], answer: 1),
      ],
    ];
    // 0–2. maddeler 2/2, 3. madde 1/2, kalanlar yanlış ya da "bilmiyorum"
    final answers = <int, int?>{};
    for (var i = 0; i < n; i++) {
      answers[2 * i] = i <= 3 ? 0 : 4;
      answers[2 * i + 1] = i <= 2 ? 1 : (i == n - 1 ? null : 4);
    }
    final r = quizResult(qs, answers);
    expect(r[3], (correct: 1, asked: 2));
    s.recordQuiz(t, r, minutes: 14);

    final p = s.progressOf(t.id);
    expect(p.checks, {0, 1, 2}); // yalnızca yapabildiklerin
    expect(p.qz[3], 0.5);
    // yüzde: madde ortalaması (3 + 0.5) / n → %85'i + çözülen soruların küçük katkısı
    final m = s.masteryOf(t);
    expect(m, closeTo(3.5 / n * 0.85 + s.practiceScoreOf(t) * 0.15, 1e-9));
    expect(m, lessThan(0.75)); // kendi verdiğin "Zor" (4) artık geçerli değil
    expect(p.level, levelFromMastery(m));
    expect(s.statsOf(t.id).questions, 2 * n); // çözdüğün sorular kayda geçer
    expect(s.statsOf(t.id).correct, 7);

    // Zayıf maddeyi tekrar test et: 3. madde 4/4 → puan yükselir, işaretlenir
    s.recordQuiz(t, {3: (correct: 4, asked: 4)}, minutes: 5);
    expect(p.qz[3], closeTo(0.825, 1e-9));
    expect(p.checks, {0, 1, 2, 3});
    expect(s.masteryOf(t), greaterThan(m));

    // Kayıt/yükleme
    final back = TopicProgress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.qz[3], closeTo(0.825, 1e-3));
    expect(back.qzAt, isNotNull);
  });

  test('madde puanı: yeni sonuç ağır basar', () {
    expect(blendItemScore(null, 1, 2), 0.5);
    expect(blendItemScore(1.0, 0, 2), closeTo(0.35, 1e-9));
    expect(itemMastered(0.75), isTrue);
    expect(levelFromMastery(0.9), 4);
    expect(levelFromMastery(0.1), 0);
  });

  test('biriktirdiklerimi sıfırla: eski görevler ve deneme eksikleri gider, yaptıkların ve gelecek kalır', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final t0 = today();
    PlanTask task(String id, DateTime d, String title, {bool done = false}) =>
        PlanTask(id: id, date: d, kind: TaskKind.study, title: title, minutes: 30, done: done, auto: false);
    s.tasks.addAll([
      task('old', addDays(t0, -3), 'Eski görev'),
      task('olddone', addDays(t0, -3), 'Yapılmış', done: true),
      task('gap', addDays(t0, 2), 'Deneme eksiği: ${t.name}'),
      task('fut', addDays(t0, 2), 'Normal gelecek görev'),
      task('today', t0, 'Bugün'),
    ]);
    s.setStatus(t.id, TopicStatus.done);
    s.progressOf(t.id).nextReview = addDays(t0, -2);
    final pv = s.backlogResetPreview();
    expect(pv, (missed: 1, gaps: 1, reviews: 1));
    final r = s.resetBacklog();
    expect(r, pv);
    expect(s.tasks.map((x) => x.id).toSet(), {'olddone', 'fut', 'today'});
    expect(s.missedCount, 0);
    expect(s.progressOf(t.id).nextReview, addDays(t0, 1));
    expect(s.dueReviews(t0), isEmpty);
  });

  test('cihazlar arası: en son çözülen test geçerli, eski işaretler geri gelmez', () {
    Map<String, dynamic> b(String at, Map<String, dynamic> pr) => {'savedAt': at, 'progress': {'t': pr}};
    final ipad = b('2026-12-26T10:00:00', {'s': 1, 'ck': [0, 1, 2], 'qz': {'0': 1.0, '1': 1.0, '2': 0.8}, 'qa': '2026-12-25T10:00:00'});
    final phone = b('2026-12-26T09:00:00', {'s': 1, 'ck': [0], 'qz': {'0': 1.0, '1': 0.2, '2': 0.3}, 'qa': '2026-12-26T08:00:00'});
    final m = mergeBackups(ipad, phone)['progress']['t'] as Map;
    expect(m['ck'], [0]);
    expect((m['qz'] as Map)['1'], 0.2);
  });
}
