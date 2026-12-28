import 'package:cakir/models.dart';
import 'package:cakir/screens/log_edit.dart';
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;

Future<void> _open(WidgetTester tester, dynamic s, StudyLog log) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: AppScope(
      state: s,
      child: Builder(
        builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => showLogEditSheet(c, log), child: const Text('aç')))),
      ),
    ),
  ));
  await tester.tap(find.text('aç'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('dünkü kayda sonradan konu ve soru girilir; saati değişmez, dünde kalır', (tester) async {
    final s = makeTestState();
    final y = addDays(today(), -1);
    final topic = s.curriculum.topicById['ayt-fiz-11-newton-hareket-yasalari']!;
    final log = StudyLog(id: 'a', date: DateTime(y.year, y.month, y.day, 22, 0), subjectId: 'ayt-fiz', minutes: 210);
    s.addLog(log);
    await _open(tester, s, log);

    // Konu seç
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String?>, 'Konu'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(topic.name).last);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Soru'), '40');
    await tester.enterText(find.widgetWithText(TextField, 'Doğru'), '30');
    await tester.enterText(find.widgetWithText(TextField, 'Yanlış'), '6');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final l = s.logsOn(y).single;
    expect(l.questions, 40);
    expect(l.correct, 30);
    expect(l.wrong, 6);
    expect(l.minutes, 210);
    expect(l.topicId, topic.id);
    expect(l.date, DateTime(y.year, y.month, y.day, 22, 0));
    expect(s.logs.any((x) => x.id == 'a'), isFalse); // eski kimlik silindi (eşitlemede geri gelmez)
    expect(s.deleted.containsKey('a'), isTrue);
    expect(s.statsOf(topic.id).questions, 40);
  });

  testWidgets('süre uzatılıp gece yarısını geçince günlere bölünür', (tester) async {
    final s = makeTestState();
    final d2 = addDays(today(), -2), d1 = addDays(today(), -1);
    // 21:00–22:00 (60 dk), süre 200 dk yapılır → 21:00–00:20
    final log = StudyLog(id: 'b', date: DateTime(d2.year, d2.month, d2.day, 22, 0), subjectId: 'ayt-fiz', minutes: 60, questions: 25, correct: 20, wrong: 3);
    s.addLog(log);
    await _open(tester, s, log);

    await tester.enterText(find.widgetWithText(TextField, 'Süre (dk)'), '200');
    await tester.pump();
    expect(find.textContaining('Gece yarısını geçiyor'), findsOneWidget);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final a = s.logsOn(d2).single, b = s.logsOn(d1).single;
    expect(a.minutes, 180);
    expect(a.questions, 25);
    expect(b.minutes, 20);
    expect(b.questions, 0);
    expect(b.date, DateTime(d1.year, d1.month, d1.day, 0, 20));
  });

  testWidgets('birlikte kaydedilmiş bölümün süresi değişince diğer bölüm yerinde kalır', (tester) async {
    final s = makeTestState();
    final d = addDays(today(), -1);
    final t = DateTime(d.year, d.month, d.day, 20, 0);
    final first = StudyLog(id: 'c1', date: t, subjectId: 'tyt-tur', minutes: 30);
    final last = StudyLog(id: 'c2', date: t.add(const Duration(milliseconds: 1)), subjectId: 'tyt-tur', minutes: 60);
    s.addLog(first);
    s.addLog(last);
    String hm((DateTime, DateTime) x) => '${fmtHm(x.$1.hour * 60 + x.$1.minute)}–${fmtHm(x.$2.hour * 60 + x.$2.minute)}';
    // Ekranda: c1 18:30–19:00, c2 19:00–20:00
    expect(hm(logSpan(s, first)), '18:30–19:00');
    await _open(tester, s, last);
    await tester.enterText(find.widgetWithText(TextField, 'Süre (dk)'), '45');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final logs = s.logsOn(d)..sort((a, b) => a.date.compareTo(b.date));
    expect([for (final l in logs) l.minutes], [30, 45]);
    expect(hm(logSpan(s, logs[0])), '18:30–19:00');
    expect(hm(logSpan(s, logs[1])), '19:00–19:45');
  });

  testWidgets('kayıt silinebilir', (tester) async {
    final s = makeTestState();
    final y = addDays(today(), -1);
    final log = StudyLog(id: 'x', date: DateTime(y.year, y.month, y.day, 15, 0), subjectId: 'tyt-mat', minutes: 40);
    s.addLog(log);
    await _open(tester, s, log);
    await tester.tap(find.text('Sil').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sil'));
    await tester.pumpAndSettle();
    expect(s.logs, isEmpty);
  });
  testWidgets('gizli dersteki ve bilinmeyen konudaki kayıt açılır; konu kimliği korunur', (tester) async {
    final s = makeTestState();
    final y = addDays(today(), -1);
    // SAY alanında AYT Tarih görünmez; konu kimliği müfredatta yok.
    final log = StudyLog(id: 'h', date: DateTime(y.year, y.month, y.day, 18, 0), subjectId: 'ayt-tar', topicId: 'eski-konu', minutes: 30);
    s.addLog(log);
    await _open(tester, s, log);
    expect(tester.takeException(), isNull);
    expect(find.text('Kaydı düzenle'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Soru'), '12');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    final l = s.logsOn(y).single;
    expect(l.questions, 12);
    expect(l.subjectId, 'ayt-tar');
    expect(l.topicId, 'eski-konu');
  });
}
