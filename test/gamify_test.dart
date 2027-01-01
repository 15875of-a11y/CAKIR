import 'package:cakir/export_csv.dart';
import 'package:cakir/gamify.dart';
import 'package:cakir/growth.dart';
import 'package:cakir/models.dart';
import 'package:cakir/quiz.dart';
import 'package:cakir/screens/growth_screen.dart';
import 'package:cakir/screens/topic_quiz.dart';
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:cakir/widgets/session_xp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

void main() {
  test('seviye eğrisi: eşikler artar, XP → seviye tutarlı', () {
    expect(xpForLevel(1), 0);
    expect(xpForLevel(2), 150);
    expect(xpForLevel(3), 150 + 195);
    for (final x in [0, 149, 150, 344, 345, 10000, 120000]) {
      final l = levelForXp(x);
      expect(xpForLevel(l) <= x && x < xpForLevel(l + 1), isTrue, reason: '$x');
    }
    expect(rankOf(1).name, 'Başlangıç');
    expect(rankOf(70).name, 'Efsane');
    expect(nextRank(70), isNull);
  });

  test('XP: dakika, oturum bonusu, soru; kayıt başına 4 saat tavanı', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final d = DateTime.now().subtract(const Duration(days: 3));
    final day = DateTime(d.year, d.month, d.day, 20);
    s.addLog(StudyLog(id: 'a', date: day, topicId: t.id, minutes: 60, questions: 30, correct: 20, wrong: 10));
    var g = buildGame(s);
    // 60 dk + 20 bonus + 30 soru + 20 doğru
    expect(g.xp, 60 + 20 + 30 + 20);
    expect(g.earned.containsKey('ilk-adim'), isTrue);
    // Unutulan kronometre: 10 saatlik tek kayıt en çok 240 dk sayılır.
    s.addLog(StudyLog(id: 'b', date: day.add(const Duration(hours: 1)), topicId: t.id, minutes: 600));
    g = buildGame(s);
    final day0 = g.days[dayOf(day)]!;
    expect(day0.minutes, 60 + 240);
    expect(g.bySource['Çalışma'], 300);
    // hedef: 240 dk hedef, ham süre 660 → hedef tamam
    expect(day0.goal, isTrue);
    expect(g.bySource['Günlük hedef'], 60);
  });

  test('rozetler: kazanma günü doğru, seri ve saat ilerlemesi', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final t0 = today();
    for (var i = 7; i >= 1; i--) {
      s.addLog(StudyLog(id: 'x$i', date: addDays(t0, -i).add(const Duration(hours: 18)), topicId: t.id, minutes: 100, questions: 20, correct: 15, wrong: 5));
    }
    final g = buildGame(s);
    expect(g.earned['seri-3'], addDays(t0, -5));
    expect(g.earned['seri-7'], addDays(t0, -1));
    expect(g.earned['saat-10'], addDays(t0, -2), reason: '6. günde 600 dk');
    expect(g.streak, 7);
    expect(g.bySource['Seri'], 100);
    expect(g.earned.containsKey('saat-50'), isFalse);
    expect((g.progress['saat-50']! - 700 / 60).abs() < 0.01, isTrue);
    expect(nextBadge(g), isNotNull);
  });

  test('yanlış kontrolü ve deneme XP verir', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    s.addLog(StudyLog(id: 'a', date: DateTime.now(), topicId: t.id, minutes: 10, questions: 10, correct: 5, wrong: 5));
    final before = buildGame(s).xp;
    s.setReview('a', WrongReview(done: 5));
    expect(buildGame(s).xp, before + 15);
    expect(buildGame(s).earned.containsKey('kontrol-1'), isTrue);
    s.saveMockExam(MockExam(id: 'm', date: DateTime.now(), kind: 'TYT', name: 'D1', scores: {'mat': const Score(20, 5)}));
    expect(buildGame(s).xp, before + 15 + 80);
  });

  test('CSV ve yedek özeti: Excel için noktalı virgül, BOM, tırnak kaçışı', () {
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    s.addLog(StudyLog(id: 'a', date: DateTime(2026, 12, 20, 18, 30), topicId: t.id, minutes: 45, questions: 20, correct: 12, wrong: 5, note: 'not; "tırnak"'));
    s.setReview('a', WrongReview(done: 4));
    final csv = logsCsv(s);
    expect(csv.startsWith('\uFEFFTarih;Başlangıç;Bitiş;Süre (dk)'), isTrue);
    final row = csv.split('\r\n')[1];
    expect(row, contains('2026-12-20;17:45;18:30;45;'));
    expect(row, contains(';20;12;5;3;4;'));
    expect(row, endsWith('"not; ""tırnak"""'));
    expect(backupSummary(s.exportBackup()), startsWith('ÇAKIR yedeği: 1 kayıt'));
    expect(backupSummary('merhaba'), isNull);
    expect(backupSummary('{"app":"baska"}'), isNull);
  });

  test('ayarlar: renk teması ve saat stili ayrı saklanır', () {
    final st = Settings(colorScheme: 5, clockStyle: 2);
    final back = Settings.fromJson(st.toJson());
    expect(back.colorScheme, 5);
    expect(back.clockStyle, 2);
  });

  test('oturum XP ve ısı haritası eşikleri', () {
    expect(sessionXp(0), 0);
    expect(sessionXp(24 * 60), 24);
    expect(sessionXp(25 * 60), 35);
    expect(sessionXp(50 * 60), 70);
    expect(sessionXp(90 * 60), 125);
    expect(sessionXp(600 * 60), 240 + 35);
    expect(heatLevel(0, 240), 0);
    expect(heatLevel(30, 240), 1);
    expect(heatLevel(100, 240), 2);
    expect(heatLevel(200, 240), 3);
    expect(heatLevel(240, 240), 4);
  });

  test('gelişim analizi: veri azsa uydurmaz, çoksa gözlem verir', () {
    final s = makeTestState();
    expect(analyzeGrowth(s).notEnough, isNotNull);
    fillDemo(s, today(), 40);
    final a = analyzeGrowth(s);
    expect(a.notEnough, isNull);
    expect(a.items, isNotEmpty);
    expect(a.last7.length, 7);
  });

  testWidgets('gelişim ekranı: her bölüm hatasız açılır (telefon)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = makeTestState();
    fillDemo(s, today(), 60);
    await tester.pumpWidget(AppScope(state: s, child: MaterialApp(theme: buildTheme(Brightness.dark), home: const GrowthScreen())));
    await tester.pumpAndSettle();
    for (final sec in growthSections) {
      await tester.tap(find.textContaining(sec).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: sec);
    }
    // Takvimde güne dokun: ayrıntı açılır.
    await tester.tap(find.textContaining('Takvim').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GestureDetector).at(20), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('konu testi: doğru kutlanır, yanlışta doğru şık gösterilir, sonuç kaydedilir', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = makeTestState();
    final t = s.curriculum.exams.first.subjects[1].topics.first;
    final qs = [
      QuizQuestion(item: 0, text: 'Soru bir', options: ['a1', 'b1', 'c1', 'd1', 'e1'], answer: 2, explain: 'Çünkü c.'),
      QuizQuestion(item: 0, text: 'Soru iki', options: ['a2', 'b2', 'c2', 'd2', 'e2'], answer: 0),
    ];
    await tester.pumpWidget(AppScope(state: s, child: MaterialApp(theme: buildTheme(Brightness.dark), home: TopicQuizScreen(topic: t, questions: qs))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('c1'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Doğru!'), findsOneWidget);
    expect(find.text('✓ Doğru'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sonraki soru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('d2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('doğru cevap A'), findsOneWidget);
    expect(find.text('Doğru!'), findsNothing);
    final before = s.logs.length;
    await tester.tap(find.text('Testi bitir'));
    await tester.pumpAndSettle();
    expect(s.logs.length, before + 1);
    expect(s.logs.last.correct, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('gelişim ekranı tablette de taşmaz', (tester) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = makeTestState();
    fillDemo(s, today(), 30);
    await tester.pumpWidget(AppScope(state: s, child: MaterialApp(theme: buildTheme(Brightness.light), home: const GrowthScreen())));
    await tester.pumpAndSettle();
    for (final sec in growthSections) {
      await tester.tap(find.textContaining(sec).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: sec);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
