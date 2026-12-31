import 'package:cakir/main.dart' show HomeShell;
import 'package:cakir/screens/tablet_shell.dart' show PhoneRail, phoneLandscape;
import 'package:cakir/screens/stopwatch.dart' show showStopwatchSheet;
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

Future<void> _pumpShell(WidgetTester tester, Size size, {bool layout = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = makeTestState();
  fillDemo(s, today(), 30);
  s.deviceMode = 'phone';
  s.landscapeLayout = layout;
  await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: AppScope(state: s, child: const HomeShell())));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('yatay telefonda menü solda, alt menü yok; her sekme taşmadan açılır', (tester) async {
    await _pumpShell(tester, const Size(844, 390));
    expect(find.byType(PhoneRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
    for (final label in ['Konular', 'Ajanda', 'Deneme', 'Spor', 'Koç', 'Bugün']) {
      await tester.tap(find.descendant(of: find.byType(PhoneRail), matching: find.text(label)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: label);
    }
    await _unmount(tester);
  });

  testWidgets('dikey telefonda alt menü aynen kalır', (tester) async {
    await _pumpShell(tester, const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(PhoneRail), findsNothing);
    await _unmount(tester);
  });

  testWidgets('ayar kapalıysa yan çevrilince de alt menü kalır', (tester) async {
    await _pumpShell(tester, const Size(844, 390), layout: false);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(PhoneRail), findsNothing);
    await _unmount(tester);
  });

  testWidgets('dönünce sekme ve açık sayfa korunur', (tester) async {
    await _pumpShell(tester, const Size(390, 844));
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Ajanda')));
    await tester.pump(const Duration(milliseconds: 400));
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhoneRail), findsOneWidget);
    expect(find.text('Ajanda'), findsWidgets);
    final rail = tester.widget<PhoneRail>(find.byType(PhoneRail));
    expect(rail.index, 2);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('yatayda kronometre penceresi iki sütun, taşma yok', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = makeTestState();
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: AppScope(
        state: s,
        child: Builder(builder: (c) {
          expect(phoneLandscape(c, s), isTrue);
          return Scaffold(body: Center(child: TextButton(onPressed: () => showStopwatchSheet(c), child: const Text('aç'))));
        }),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Kronometre'), findsOneWidget);
    s.swToggle();
    await tester.pump(const Duration(seconds: 2));
    s.swLap();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Bitir ve kaydet'), findsOneWidget);
    // Bitir düğmesi ekranın içinde (kesilmiyor).
    final r = tester.getRect(find.byTooltip('Bitir ve kaydet'));
    expect(r.bottom, lessThanOrEqualTo(390));
    expect(tester.takeException(), isNull);
    s.swReset();
    await _unmount(tester);
  });
}
