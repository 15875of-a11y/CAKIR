import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../fx/files.dart';
import '../models.dart';
import '../report_pdf.dart';
import '../widgets/common.dart';
import 'lifetime_pdf_dialog.dart';
import 'pdf_mark.dart' show openPdfMark;

ReportFonts? _fonts;

Future<ReportFonts> _loadFonts() async => _fonts ??= ReportFonts(
      await rootBundle.load('assets/fonts/Jakarta-400.ttf'),
      await rootBundle.load('assets/fonts/Jakarta-700.ttf'),
      await rootBundle.load('assets/fonts/Jakarta-800.ttf'),
      hand: await rootBundle.load('assets/fonts/PatrickHand-400.ttf'),
      script: await rootBundle.load('assets/fonts/Caveat-700.ttf'),
    );

/// [exam] verilirse o denemenin analiz kâğıdı, yoksa bugüne kadarki tüm denemeler.
Future<void> shareExamReport(BuildContext context, {MockExam? exam}) async {
  final s = AppScope.read(context);
  if (exam == null && s.mockExams.isEmpty) {
    toast(context, 'Önce bir deneme ekle; kâğıt denemelerinden hazırlanır.');
    return;
  }
  toast(context, exam == null ? 'Bugüne kadarki analiz kâğıdın hazırlanıyor…' : 'Analiz kâğıdı hazırlanıyor…');
  try {
    final f = await _loadFonts();
    final bytes = exam == null ? await allExamsReportPdf(s, f) : await examReportPdf(s, exam, f);
    final name = reportFileName(exam);
    final ok = await fileDownload(bytes, name);
    if (!context.mounted) return;
    toast(
      context,
      ok ? 'Analiz kâğıdı hazır.' : 'PDF kaydedilemedi. Tarayıcıda indirmeye izin ver ve tekrar dene.',
      action: ok ? 'Vurgula, altını çiz' : null,
      onAction: () => openPdfMark(context, bytes: bytes, name: name),
    );
  } catch (e) {
    if (context.mounted) toast(context, 'PDF hazırlanamadı: $e');
  }
}

/// Bugüne kadarki analiz: tüm çalışma kayıtlarının PDF'i ("Bugüne kadarki analiz 29.12.2026.pdf").
Future<void> shareLifetimeReport(BuildContext context) async {
  final s = AppScope.read(context);
  if (s.logs.isEmpty) {
    toast(context, 'Önce çalışma kaydı gir; analiz kayıtlarından hazırlanır.');
    return;
  }
  final now = DateTime.now();
  await showDialog<void>(
    context: context,
    builder: (_) => LifetimePdfDialog(
      name: lifetimeFileName(now: now),
      make: (onStep, onPages) async => lifetimeReportPdf(s, await _loadFonts(), now: now, onStep: onStep, onPages: onPages),
    ),
  );
}

/// "Analiz kâğıdı (PDF)" ve "Bugüne kadar" düğmeleri.
class ReportButtons extends StatelessWidget {
  const ReportButtons({super.key, this.exam});
  final MockExam? exam;

  @override
  Widget build(BuildContext context) {
    final e = exam;
    if (e == null) {
      return FilledButton.tonalIcon(
        onPressed: () => shareExamReport(context),
        icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
        label: const Text('Bugüne kadar: analiz kâğıdı (PDF)'),
      );
    }
    return Row(children: [
      Expanded(
        child: FilledButton.tonalIcon(
          onPressed: () => shareExamReport(context, exam: e),
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: const Text('Analiz kâğıdı'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => shareExamReport(context),
          icon: const Icon(Icons.history_rounded, size: 18),
          label: const Text('Bugüne kadar'),
        ),
      ),
    ]);
  }
}
