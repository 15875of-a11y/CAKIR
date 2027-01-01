import 'dart:async';
import 'dart:typed_data';

import 'package:cakir/screens/lifetime_pdf_dialog.dart';
import 'package:cakir/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(WidgetTester t, LifetimePdfDialog d) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: Builder(builder: (c) => TextButton(onPressed: () => showDialog<void>(context: c, builder: (_) => d), child: const Text('aç'))),
      ),
    ));
    await t.tap(find.text('aç'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
  }

  const name = 'Bugüne kadarki analiz 01.01.2027.pdf';

  testWidgets('bilgisayarda: ilerleme görünür, biten dosya iner ve açılabilir', (t) async {
    final c = Completer<Uint8List>();
    late void Function(double) step;
    final gave = <String>[];
    await open(t, LifetimePdfDialog(
      name: name,
      touch: false,
      make: (onStep, onPages) {
        step = onStep;
        onPages(23);
        return c.future;
      },
      give: (b, n) async {
        gave.add('$n ${b.length}');
        return 'ok';
      },
    ));
    expect(find.text('Defterin hazırlanıyor'), findsOneWidget);
    step(.6);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Grafiklerin çiziliyor'), findsOneWidget);
    c.complete(Uint8List(5));
    await t.pumpAndSettle();
    expect(gave, ['$name 5']);
    expect(find.text('Defterin hazır'), findsOneWidget);
    expect(find.textContaining('23 sayfa'), findsOneWidget);
    expect(find.textContaining(name), findsOneWidget);
    expect(find.text('Aç'), findsOneWidget);
    await t.tap(find.text('Kapat'));
    await t.pumpAndSettle();
    expect(find.text('Defterin hazır'), findsNothing);
  });

  testWidgets('telefonda: paylaşım yeni dokunuş isterse Kaydet düğmesi kalır, sonra pencere kapanır', (t) async {
    var n = 0;
    await open(t, LifetimePdfDialog(
      name: name,
      touch: true,
      make: (_, _) async => Uint8List(3),
      give: (_, _) async => n++ == 0 ? 'tap' : 'ok',
    ));
    await t.pumpAndSettle();
    expect(find.text('Kaydet'), findsOneWidget);
    expect(find.textContaining('İndirilenler'), findsNothing);
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(n, 2);
    expect(find.text('Kaydet'), findsNothing);
    expect(find.text('Analiz defterin hazır.'), findsOneWidget);
  });

  testWidgets('hata olursa söylenir', (t) async {
    await open(t, LifetimePdfDialog(name: name, touch: false, make: (_, _) async => throw 'bozuk kayıt', give: (_, _) async => 'ok'));
    await t.pumpAndSettle();
    expect(find.text('Defter hazırlanamadı'), findsOneWidget);
    expect(find.textContaining('bozuk kayıt'), findsOneWidget);
  });
}
