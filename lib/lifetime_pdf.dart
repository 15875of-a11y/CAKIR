// "Bugüne kadarki analiz" PDF'i: bütün çalışma kayıtlarından hazırlanan defter.
// Hesaplar lifetime.dart ve pdf/facts.dart'ta, cümleler pdf/story.dart'ta, sayfalar pdf/sections_*.dart'ta.
import 'dart:typed_data';

import 'pdf/book.dart';
import 'pdf/cover.dart';
import 'pdf/facts.dart';
import 'pdf/kit.dart';
import 'pdf/sections_a.dart';
import 'pdf/sections_b.dart';
import 'pdf/story.dart';
import 'report_pdf.dart' show ReportFonts;
import 'state.dart';

/// Dosya adı: "Bugüne kadarki analiz 29.12.2026.pdf".
String lifetimeFileName({DateTime? now}) {
  final d = now ?? DateTime.now();
  return 'Bugüne kadarki analiz ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}.pdf';
}

/// Defteri hazırlar. [onStep] 0–1 arası ilerlemeyi, [onPages] sayfa sayısını bildirir.
Future<Uint8List> lifetimeReportPdf(AppState s, ReportFonts f, {DateTime? now, void Function(double done)? onStep, void Function(int pages)? onPages}) async {
  final when = now ?? DateTime.now();
  final k = Kit(body: f.hand ?? f.body, script: f.script ?? f.title, hand: f.hand != null && f.script != null);
  final date = '${when.day.toString().padLeft(2, '0')}.${when.month.toString().padLeft(2, '0')}.${when.year}';
  final b = Book(
    k,
    title: 'Bugüne kadarki analiz',
    date: date,
    subject: 'YKS çalışma kayıtlarının özeti, yorumları ve 7 günlük taslak',
    keywords: 'YKS, TYT, AYT, çalışma analizi',
  );
  final facts = Facts(s, when);
  if (facts.r.isEmpty) {
    b.secs.add(secEmpty(Ctx(k, facts, Story(facts), b)));
    return b.save(onStep: onStep, onPages: onPages);
  }
  final x = Ctx(k, facts, Story(facts), b);
  final builders = <Sec? Function(Ctx, String)>[
    secGlance, secTime, secQuestions, secSubjects, secTopics, secMistakes, secExams, secGoal, secPlan, secGrowth, secAppendix,
  ];
  final secs = <Sec>[];
  for (final make in builders) {
    final sec = make(x, '${secs.length + 1}');
    if (sec != null) secs.add(sec);
  }
  b.secs
    ..add(secMap(x, secs))
    ..addAll(secs);
  b.cover = (p) => drawCover(p, facts, x.st.rangeText);
  return b.save(onStep: onStep, onPages: onPages);
}
