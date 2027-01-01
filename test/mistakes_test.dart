import 'dart:convert';

import 'package:cakir/mistakes.dart';
import 'package:cakir/models.dart';
import 'package:cakir/screens/mistakes_screen.dart';
import 'package:cakir/state.dart';
import 'package:cakir/sync_merge.dart';
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

void main() {
  test('yanlış kontrolü: yanlış + boş sayılır, D/Y girilmemiş ayrı, deneme de gelir', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final now = DateTime.now();
    s.addLog(StudyLog(id: 'a', date: now, topicId: t.id, minutes: 40, questions: 30, correct: 20, wrong: 6));
    s.addLog(StudyLog(id: 'b', date: now, topicId: t.id, minutes: 30, questions: 15));
    s.addLog(StudyLog(id: 'c', date: now, topicId: t.id, minutes: 30, questions: 10, correct: 10));
    s.saveMockExam(MockExam(id: 'x', date: now, kind: 'TYT', name: 'Deneme 1', scores: {'mat': Score(25, 5)}));
    final r = buildMistakes(s);
    final a = r.items.firstWhere((x) => x.id == 'a');
    expect(a.wrong, 6);
    expect(a.blank, 4);
    expect(a.todo, 10);
    expect(r.items.any((x) => x.id == 'c'), isFalse, reason: 'yanlışı olmayan kayıt listelenmez');
    expect(r.ungraded.map((l) => l.id), ['b']);
    final x = r.items.firstWhere((x) => x.id == 'x');
    expect(x.isExam, isTrue);
    expect(x.wrong, 5);
    expect(x.blank, 10);
    expect(r.todo, 10 + 15);
    expect(r.left, 25);

    s.setReview('a', WrongReview(done: 7, why: {'islem': 3, 'bilgi': 2}, note: 'işaret hatası'));
    final r2 = buildMistakes(s);
    expect(r2.done, 7);
    expect(r2.left, 18);
    expect(r2.reasons['islem'], 3);
    expect(r2.topReason, 'islem');
    expect(r2.pending.length, 2);
    s.setReview('a', WrongReview(done: 99));
    expect(buildMistakes(s).items.firstWhere((x) => x.id == 'a').complete, isTrue, reason: 'kontrol sayısı yanlış + boşla sınırlı');
  });

  test('yanlış kontrolü yedekte kalır, kayıt düzenlenince yeni kayda geçer, silinince yazılmaz', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final now = DateTime.now();
    s.addLog(StudyLog(id: 'a', date: now, topicId: t.id, minutes: 40, questions: 30, correct: 20, wrong: 10));
    s.setReview('a', WrongReview(done: 4, why: {'dikkat': 2}, note: 'not'));
    final back = AppState()..curriculum = s.curriculum;
    back.importBackup(jsonEncode(s.backupJson()));
    expect(back.reviews['a']!.done, 4);
    expect(back.reviews['a']!.why['dikkat'], 2);
    expect(back.reviews['a']!.note, 'not');

    // Düzenleme: eski kimlik gider, kontrol yanlışı en çok olan yeni parçaya geçer.
    s.replaceLogs(['a'], [
      StudyLog(id: 'a1', date: now, topicId: t.id, minutes: 20, questions: 10, correct: 9, wrong: 1),
      StudyLog(id: 'a2', date: now, topicId: t.id, minutes: 20, questions: 20, correct: 11, wrong: 9),
    ]);
    expect(s.reviews.containsKey('a'), isFalse);
    expect(s.reviews['a2']!.done, 4);
    expect(s.reviews['a2']!.note, 'not');

    s.removeLog('a2');
    expect((s.backupJson()['rv'] as Map? ?? const {}).containsKey('a2'), isFalse);
  });

  test('iki cihaz: kontrol kayıt kimliğine göre birleşir, en son değişen kalır, silinenin düşer', () {
    final now = DateTime.now();
    final t1 = now.subtract(const Duration(hours: 2)).toIso8601String();
    final t2 = now.subtract(const Duration(hours: 1)).toIso8601String();
    final a = <String, dynamic>{
      'logs': <dynamic>[],
      'rv': {
        'k1': {'n': 3, 'at': t2},
        'k2': {'n': 1, 'at': t1},
        'k3': {'n': 2, 'at': t1},
      },
    };
    final b = <String, dynamic>{
      'logs': <dynamic>[],
      'rv': {
        'k1': {'n': 1, 'at': t1},
        'k2': {'n': 5, 'at': t2},
      },
      'del': {'k3': t2},
    };
    for (final m in [mergeBackups(a, b), mergeBackups(b, a)]) {
      final rv = m['rv'] as Map;
      expect((rv['k1'] as Map)['n'], 3);
      expect((rv['k2'] as Map)['n'], 5);
      expect(rv.containsKey('k3'), isFalse);
    }
  });

  testWidgets('yanlış kontrolü ekranı: bölümler açılır, hepsini kontrol et kaydedilir', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = makeTestState();
    fillDemo(s, today(), 20);
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    s.addLog(StudyLog(id: 'zz', date: DateTime.now(), topicId: t.id, minutes: 40, questions: 30, correct: 20, wrong: 6));
    await tester.pumpWidget(AppScope(
      state: s,
      child: MaterialApp(theme: buildTheme(Brightness.dark), home: const MistakesScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Yanlış kontrolü'), findsOneWidget);
    for (final sec in mistakeSections.skip(1)) {
      await tester.tap(find.textContaining(sec).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: sec);
    }
    await tester.tap(find.textContaining('Bekleyen').first);
    await tester.pumpAndSettle();
    final before = buildMistakes(s).left;
    await tester.tap(find.byType(MistakeRow).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hepsini kontrol ettim'));
    await tester.pump();
    await tester.ensureVisible(find.text('Kaydet'));
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(buildMistakes(s).left, lessThan(before));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
