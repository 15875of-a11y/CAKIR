import 'package:cakir/screens/lifetime_screen.dart';
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

Future<void> _walk(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = makeTestState();
  fillDemo(s, today(), 95);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: AppScope(state: s, child: const LifetimeScreen())));
  await tester.pumpAndSettle();
  expect(find.text('GENEL DEĞERLENDİRME'), findsOneWidget);
  await tester.scrollUntilVisible(find.text('PDF olarak kaydet'), 400, scrollable: find.byType(Scrollable).last);
  expect(find.text('PDF olarak kaydet'), findsOneWidget);
  expect(tester.takeException(), isNull);
  for (final name in lifetimeSections.skip(1)) {
    await tester.tap(find.widgetWithText(ChoiceChip, name));
    await tester.pumpAndSettle();
    // Tek bölüm: özet yazısı artık görünmez.
    expect(find.text('GENEL DEĞERLENDİRME'), findsNothing, reason: name);
    // Aşağı kaydır, taşma ya da hata olmasın.
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: name);
  }
  await tester.tap(find.widgetWithText(ChoiceChip, 'Dersler'));
  await tester.pumpAndSettle();
  expect(find.text('DERSLER'), findsOneWidget);
  await tester.tap(find.widgetWithText(ChoiceChip, 'Denemeler'));
  await tester.pumpAndSettle();
  expect(find.text('TYT DENEMELERİ (NET)'), findsOneWidget);
}

void main() {
  testWidgets('bugüne kadarki analiz ekranı: telefonda her bölüm tek tek açılır, taşma yok', (tester) async {
    await _walk(tester, const Size(390, 844));
  });

  testWidgets('bugüne kadarki analiz ekranı: tablette her bölüm tek tek açılır', (tester) async {
    await _walk(tester, const Size(1180, 820));
  });

  testWidgets('kayıt yokken boş durum görünür', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: AppScope(state: makeTestState(), child: const LifetimeScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Henüz kayıt yok'), findsOneWidget);
  });
}
