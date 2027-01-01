import 'dart:convert';

import 'state.dart';
import 'util.dart';

/// Çalışma kayıtlarını Excel'in açtığı CSV'ye çevirir (noktalı virgül, UTF-8 BOM: Türkçe harfler bozulmaz).
String logsCsv(AppState s) {
  String cell(Object? v) {
    final t = '${v ?? ''}';
    return t.contains(';') || t.contains('"') || t.contains('\n') ? '"${t.replaceAll('"', '""')}"' : t;
  }

  String two(int v) => v.toString().padLeft(2, '0');
  String date(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
  String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
  final rows = <List<Object?>>[
    ['Tarih', 'Başlangıç', 'Bitiş', 'Süre (dk)', 'Sınav', 'Ders', 'Konu', 'Soru', 'Doğru', 'Yanlış', 'Boş', 'Kontrol edilen yanlış', 'Tür', 'Not'],
  ];
  final logs = [...s.logs]..sort((a, b) => a.date.compareTo(b.date));
  for (final l in logs) {
    final topic = s.curriculum.topicById[l.topicId];
    final sub = topic?.subject ?? s.curriculum.subjectById[l.subjectId];
    final start = l.date.subtract(Duration(minutes: l.minutes));
    final graded = l.correct + l.wrong > 0;
    rows.add([
      date(dayOf(start) == dayOf(l.date) ? l.date : start),
      hm(start),
      hm(l.date),
      l.minutes,
      sub?.exam.name ?? '',
      sub?.name ?? '',
      topic?.name ?? '',
      l.questions,
      graded ? l.correct : '',
      graded ? l.wrong : '',
      graded ? (l.questions - l.correct - l.wrong).clamp(0, 1 << 30) : '',
      s.reviews[l.id]?.done ?? '',
      l.kind,
      l.note,
    ]);
  }
  return '\uFEFF${rows.map((r) => r.map(cell).join(';')).join('\r\n')}\r\n';
}

String fileStamp([DateTime? d]) {
  final x = d ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${x.year}-${two(x.month)}-${two(x.day)}';
}

/// Yapıştırılan yedeğin özeti; ÇAKIR yedeği değilse null.
String? backupSummary(String text) {
  try {
    final j = jsonDecode(text.trim());
    if (j is! Map<String, dynamic> || j['app'] != 'cakir') return null;
    int n(String k) => j[k] is List ? (j[k] as List).length : 0;
    final at = DateTime.tryParse('${j['savedAt'] ?? ''}');
    return 'ÇAKIR yedeği: ${n('logs')} kayıt, ${n('exams')} deneme${at == null ? '' : ' • ${at.day}.${at.month}.${at.year}'}';
  } catch (_) {
    return null;
  }
}
