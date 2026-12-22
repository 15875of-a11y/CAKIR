import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../fx/files.dart';
import '../models.dart';
import '../report_pdf.dart';
import '../widgets/common.dart';

ReportFonts? _fonts;

Future<ReportFonts> _loadFonts() async => _fonts ??= ReportFonts(
      await rootBundle.load('assets/fonts/Jakarta-400.ttf'),
      await rootBundle.load('assets/fonts/Jakarta-700.ttf'),
      await rootBundle.load('assets/fonts/Jakarta-800.ttf'),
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
    final ok = await fileDownload(bytes, reportFileName(exam));
    if (context.mounted && !ok) toast(context, 'PDF kaydedilemedi. Tarayıcıda indirmeye izin ver ve tekrar dene.');
  } catch (e) {
    if (context.mounted) toast(context, 'PDF hazırlanamadı: $e');
  }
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
