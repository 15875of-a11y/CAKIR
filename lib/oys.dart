import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'models.dart';
import 'school.dart';
import 'state.dart';
import 'util.dart';

/// e-Okul OYS "Öğrenci Raporu" (.xlsx) dosyasının ilk sayfasını hücre ızgarası olarak okur.
List<List<String>> readXlsxRows(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  String? text(String name) {
    final f = zip.findFile(name);
    return f == null ? null : utf8.decode(f.content as List<int>);
  }

  final shared = <String>[];
  final ss = text('xl/sharedStrings.xml');
  if (ss != null) {
    for (final si in XmlDocument.parse(ss).findAllElements('si')) {
      shared.add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }
  final sheetName = zip.files
      .map((f) => f.name)
      .where((n) => n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml'))
      .fold<String?>(null, (a, n) => a == null || n.compareTo(a) < 0 ? n : a);
  final sheet = sheetName == null ? null : text(sheetName);
  if (sheet == null) throw const FormatException('Excel dosyasında sayfa bulunamadı.');

  int col(String ref) {
    var n = 0;
    for (final c in ref.codeUnits) {
      if (c < 65 || c > 90) break;
      n = n * 26 + (c - 64);
    }
    return n - 1;
  }

  final rows = <List<String>>[];
  for (final r in XmlDocument.parse(sheet).findAllElements('row')) {
    final row = <String>[];
    for (final c in r.findElements('c')) {
      final i = col(c.getAttribute('r') ?? 'A');
      final t = c.getAttribute('t');
      String v;
      if (t == 's') {
        v = shared[int.tryParse(c.getElement('v')?.innerText ?? '') ?? 0];
      } else if (t == 'inlineStr') {
        v = c.findAllElements('t').map((e) => e.innerText).join();
      } else {
        v = c.getElement('v')?.innerText ?? '';
      }
      while (row.length < i) {
        row.add('');
      }
      if (row.length == i) {
        row.add(v.trim());
      } else {
        row[i] = v.trim();
      }
    }
    rows.add(row);
  }
  return rows;
}

/// OYS öğrenci raporunu okul sınavına çevirir: ders, dönem, kaçıncı yazılı, puan ve kazanım puanları.
SchoolExam parseOysReport(AppState s, Uint8List bytes, {String fileName = ''}) {
  final rows = readXlsxRows(bytes);
  String? after(String label) {
    for (final r in rows) {
      for (var i = 0; i < r.length - 1; i++) {
        if (fold(r[i]) == fold(label)) {
          for (var j = i + 1; j < r.length; j++) {
            if (r[j].isNotEmpty) return r[j];
          }
        }
      }
    }
    return null;
  }

  final title = rows.isEmpty || rows.first.isEmpty ? '' : rows.first.first;
  final course = after('Ders');
  if (course == null || !fold(title + (after('Sınav') ?? '')).contains('rapor') && after('Toplam Puan') == null) {
    throw const FormatException('Bu bir OYS öğrenci raporuna benzemiyor.');
  }
  final exam = fold('${after('Sınav') ?? ''} $title');
  final term = int.tryParse(RegExp(r'(\d)\.\s*donem').firstMatch(exam)?.group(1) ?? '') ?? currentTerm();
  final no = int.tryParse(RegExp(r'donem\s*(\d)\.').firstMatch(exam)?.group(1) ?? '') ?? 1;
  final total = double.tryParse((after('Toplam Puan') ?? '').replaceAll(',', '.'));

  // Soru bazlı tablo: "Soru No" başlığından "TOPLAM" satırına kadar; kazanım başına topla.
  final sums = <String, (double, double)>{};
  var inTable = false;
  for (final r in rows) {
    if (r.isEmpty) continue;
    final first = fold(r.first);
    if (first == 'soru no') {
      inTable = true;
      continue;
    }
    if (!inTable) continue;
    if (first == 'toplam') break;
    final cells = [for (final c in r) if (c.isNotEmpty) c];
    if (cells.length < 4) continue;
    final name = cells[1];
    final max = double.tryParse(cells[2].replaceAll(',', '.')) ?? 0;
    final got = double.tryParse(cells[3].replaceAll(',', '.')) ?? 0;
    final prev = sums[name] ?? (0.0, 0.0);
    sums[name] = (prev.$1 + max, prev.$2 + got);
  }
  final name = matchCourse(s, course);
  final outcomes = [
    for (final e in sums.entries) Outcome(e.key, e.value.$1, e.value.$2, matchOutcomeTopic(s, name, e.key)),
  ];

  // Dosya adındaki tarih (…_08122026.xlsx) raporun tarihidir; sınavdan sonra olur.
  final dm = RegExp(r'_(\d{2})(\d{2})(\d{4})').firstMatch(fileName);
  final date = dm == null
      ? DateTime.now()
      : DateTime(int.parse(dm.group(3)!), int.parse(dm.group(2)!), int.parse(dm.group(1)!));

  return SchoolExam(
    id: newId(),
    course: name,
    term: term,
    kind: 'Yazılı',
    no: no,
    date: date,
    score: total?.clamp(0, 100).toDouble(),
    outcomes: outcomes,
    topicIds: {for (final o in outcomes) ?o.topicId}.toList(),
    note: exam.contains('mazeret') ? 'Mazeret sınavı' : '',
  );
}
