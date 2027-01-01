import 'dart:typed_data';

import 'package:cakir/fx/files_stub.dart' show pdfMarkHook;
import 'package:cakir/main.dart' show HomeShell;
import 'package:cakir/models.dart';
import 'package:cakir/screens/exam_files.dart';
import 'package:cakir/screens/lifetime_pdf_dialog.dart';
import 'package:cakir/screens/pdf_mark.dart';
import 'package:cakir/screens/tablet_shell.dart' show MotivationCard;
import 'package:cakir/state.dart';
import 'package:cakir/theme.dart';
import 'package:cakir/util.dart';
import 'package:cakir/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

void main() {
  final calls = <String>[];
  setUp(() {
    calls.clear();
    pdfMarkHook = ({bytes, name, key}) {
      calls.add('${bytes?.length} $name $key');
      return true;
    };
  });
  tearDown(() => pdfMarkHook = null);

  Future<void> show(WidgetTester t, Widget child, {AppState? state}) => t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppScope(state: state ?? makeTestState(), child: Scaffold(body: child)),
      ));

  testWidgets('Koç kartı bölümü açar; açılamazsa söyler', (t) async {
    await show(t, const SingleChildScrollView(child: PdfMarkCard()));
    await t.pumpAndSettle();
    await t.tap(find.text('PDF\'ini aç ve işaretle'));
    expect(calls, ['null null null']);
    pdfMarkHook = null;
    await t.tap(find.text('PDF\'ini aç ve işaretle'));
    await t.pump();
    expect(find.textContaining('internet sayfasında'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 4));
  });

  testWidgets('hazır analiz defteri doğrudan işaretlemeye gider', (t) async {
    await show(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => showDialog<void>(
            context: c,
            builder: (_) => LifetimePdfDialog(name: 'Bugüne kadarki analiz.pdf', touch: false, make: (_, _) async => Uint8List(7), give: (_, _) async => 'ok'),
          ),
          child: const Text('aç'),
        ),
      ),
    );
    await t.tap(find.text('aç'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    await t.tap(find.text('Vurgula, altını çiz'));
    await t.pumpAndSettle();
    expect(calls, ['7 Bugüne kadarki analiz.pdf null']);
    expect(find.text('Defterin hazır'), findsNothing);
  });

  testWidgets('telefonda defter kaydedilince alttaki "İşaretle" onu açar', (t) async {
    await show(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => showDialog<void>(
            context: c,
            builder: (_) => LifetimePdfDialog(name: 'Defter.pdf', touch: true, make: (_, _) async => Uint8List(9), give: (_, _) async => 'ok'),
          ),
          child: const Text('aç'),
        ),
      ),
    );
    await t.tap(find.text('aç'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    expect(find.text('Defterin hazır'), findsNothing);
    await t.tap(find.text('İşaretle'));
    await t.pump();
    expect(calls, ['9 Defter.pdf null']);
    await t.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('denemenin PDF\'i işaretlenir, fotoğrafı işaretlenmez', (t) async {
    final m = MockExam(id: 'e1', date: today(), kind: 'TYT', name: 'Deneme 4', scores: {})
      ..fileKey = 'exam-1'
      ..fileName = 'kitapcik.PDF';
    await show(t, Column(children: [ExamFilesPanel(exam: m), ExamMenuButton(exam: m, onEdit: () {})]));
    await t.tap(find.text('Vurgula, altını çiz'));
    expect(calls, ['null null exam-1']);
    await t.tap(find.byType(ExamMenuButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Kitapçığı işaretle'));
    await t.pumpAndSettle();
    expect(calls, hasLength(2));

    m.fileName = 'foto.jpg';
    await show(t, ExamFilesPanel(key: UniqueKey(), exam: m));
    expect(find.text('foto.jpg'), findsOneWidget);
    expect(find.text('Vurgula, altını çiz'), findsNothing);
  });

  // Dizüstü ekranlarında sol menü alta sığmıyordu: satırlar sıkışır, motivasyon ortaya geçer.
  for (final sz in const [Size(1280, 585), Size(1366, 650), Size(1440, 780), Size(1920, 950), Size(1180, 820), Size(1366, 1024), Size(1024, 768), Size(1024, 660)]) {
    testWidgets('yan menü ${sz.width.round()}×${sz.height.round()} ekrana sığar, PDF bölümü orada', (t) async {
      t.view.physicalSize = sz;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = makeTestState();
      fillDemo(s, today(), 30);
      s.deviceMode = 'tablet';
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: AppScope(state: s, child: const HomeShell())));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      final motiv = find.byType(MotivationCard);
      expect(motiv, findsOneWidget);
      expect(t.getRect(motiv).bottom, lessThanOrEqualTo(sz.height));
      final koc = find.text('Koç').first;
      expect(t.getRect(koc).bottom, lessThan(sz.height));
      final pdf = find.text(sz.width >= 1150 ? 'PDF işaretle' : 'PDF').first;
      await t.ensureVisible(pdf);
      await t.pump();
      await t.tap(pdf);
      expect(calls, ['null null null']);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
