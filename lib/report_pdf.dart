// Deneme analiz kâğıdı (PDF): her deneme için ayrı, bir de "bugüne kadar" birleşik rapor.
// Uygulamadaki verilerden (net, alt testler, eksik konular, çalışma kayıtları) üretilir.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exam_analysis.dart';
import 'goal.dart';
import 'models.dart';
import 'roadmap.dart';
import 'screens/topic_stats.dart' show topicTotals;
import 'state.dart';
import 'util.dart';

class ReportFonts {
  ReportFonts(ByteData regular, ByteData bold, ByteData heavy) : regular = pw.Font.ttf(regular), bold = pw.Font.ttf(bold), heavy = pw.Font.ttf(heavy);
  final pw.Font regular, bold, heavy;
}

// Renkler
const _navy = PdfColor.fromInt(0xFF1D2A4F);
const _gold = PdfColor.fromInt(0xFFF5B731);
const _green = PdfColor.fromInt(0xFF23A061);
const _red = PdfColor.fromInt(0xFFE5484D);
const _amber = PdfColor.fromInt(0xFFF5B731);
const _orange = PdfColor.fromInt(0xFFF0803C);
const _blue = PdfColor.fromInt(0xFF4466E0);
const _purple = PdfColor.fromInt(0xFF8B5CF6);
const _grey = PdfColor.fromInt(0xFF7B8197);
const _track = PdfColor.fromInt(0xFFE4E8F1);
const _paleBlue = PdfColor.fromInt(0xFFF2F5FB);
const _paleGreen = PdfColor.fromInt(0xFFE8F6EE);
const _paleRed = PdfColor.fromInt(0xFFFDECEC);
const _paleAmber = PdfColor.fromInt(0xFFFFF7E6);
const _palePurple = PdfColor.fromInt(0xFFF3F0FB);
const _ink = PdfColor.fromInt(0xFF1D2A4F);

/// PDF yazı tipinde olmayan emojileri ve özel işaretleri ayıklar.
String _clean(String s) => s.replaceAll(RegExp(r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true), '').trim();

String _subjectLabel(Subject sb) => '${sb.id.startsWith('tyt') ? 'TYT' : 'AYT'} ${sb.name}';

String _examTitle(MockExam m) => m.name.isEmpty ? '${m.kind} Denemesi' : m.name;

int _totalOf(MockExam m) {
  var t = 0;
  for (final e in m.scores.entries) {
    final sec = _sectionByKey(m.kind, e.key);
    t += e.value.totalOr(sec?.count ?? (e.value.correct + e.value.wrong));
  }
  return t;
}

ExamSection? _sectionByKey(String kind, String key) {
  for (final x in kind == 'TYT' ? tytSections : aytSections) {
    if (x.key == key) return x;
  }
  return null;
}

String _pct(double r) => '%${(r * 100).round()}';

// ---------------------------------------------------------------------------
// Ortak parçalar
// ---------------------------------------------------------------------------

class _Kit {
  _Kit(this.f, this.title, this.subtitle, this.right, this.now);
  final ReportFonts f;
  final String title, subtitle, right;
  final DateTime now;

  pw.TextStyle t(double size, {pw.Font? font, PdfColor color = _ink, double? height}) =>
      pw.TextStyle(font: font ?? f.regular, fontSize: size, color: color, lineSpacing: height ?? 1.5);
  pw.TextStyle b(double size, {PdfColor color = _ink}) => t(size, font: f.bold, color: color);

  pw.PageTheme theme() => pw.PageTheme(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(34, 26, 34, 26),
    theme: pw.ThemeData.withFont(base: f.regular, bold: f.bold),
  );

  pw.Widget header(pw.Context c) => pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 14),
    decoration: const pw.BoxDecoration(
      color: _navy,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
      boxShadow: [pw.BoxShadow(color: _gold, offset: PdfPoint(0, -3))],
    ),
    padding: const pw.EdgeInsets.fromLTRB(18, 12, 18, 12),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          'ÇAKIR',
          style: t(c.pageNumber == 1 ? 30 : 20, font: f.heavy, color: PdfColors.white),
        ),
        pw.SizedBox(width: 12),
        pw.Text(subtitle, style: b(c.pageNumber == 1 ? 10.5 : 9.5, color: const PdfColor.fromInt(0xFFC4CEF0))),
        pw.Spacer(),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(title, style: b(12, color: PdfColors.white)),
            pw.Text(right, style: t(8.5, color: const PdfColor.fromInt(0xFFC4CEF0))),
          ],
        ),
      ],
    ),
  );

  pw.Widget footer(pw.Context c) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 8),
    child: pw.Row(
      children: [
        pw.Text('ÇAKIR  ·  ${fmtDate(now)} tarihinde uygulamadaki verilerden hazırlandı', style: t(7.5, color: _grey)),
        pw.Spacer(),
        pw.Text('Sayfa ${c.pageNumber} / ${c.pagesCount}', style: t(7.5, color: _grey)),
      ],
    ),
  );

  pw.Widget h(String text, {String? trailing}) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 7),
    child: pw.Row(
      children: [
        pw.Text(text, style: b(12.5)),
        pw.Spacer(),
        if (trailing != null) pw.Text(trailing, style: t(8.5, color: _grey)),
      ],
    ),
  );

  pw.Widget band(String text, String trailing) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 8, bottom: 4),
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
    child: pw.Row(
      children: [
        pw.Text(text, style: b(10, color: PdfColors.white)),
        pw.Spacer(),
        pw.Text(trailing, style: b(9.5, color: _gold)),
      ],
    ),
  );

  /// Doğru/yanlış/boş ya da tek renkli yatay çubuk.
  pw.Widget bar(List<(num, PdfColor)> parts, {double height = 7, double? width}) {
    final total = parts.fold<num>(0, (a, p) => a + math.max(0, p.$1));
    final kids = <pw.Widget>[];
    if (total <= 0) {
      kids.add(pw.Expanded(child: pw.Container(color: _track)));
    } else {
      for (final p in parts) {
        final fl = (math.max(0, p.$1) * 1000 / total).round();
        if (fl <= 0) continue;
        kids.add(
          pw.Expanded(
            flex: fl,
            child: pw.Container(color: p.$2),
          ),
        );
      }
    }
    return pw.ClipRRect(
      horizontalRadius: height / 2,
      verticalRadius: height / 2,
      child: pw.SizedBox(
        height: height,
        width: width,
        child: pw.Row(children: kids),
      ),
    );
  }

  /// [ratio] kadar dolu çubuk.
  pw.Widget fill(double ratio, PdfColor color, {double height = 7}) {
    final r = ratio.clamp(0.0, 1.0);
    return bar([(r, color), (1 - r, _track)], height: height);
  }

  pw.Widget chip(String text, PdfColor color) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
    decoration: pw.BoxDecoration(color: color, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(9))),
    child: pw.Text(text, style: b(6.8, color: PdfColors.white)),
  );

  pw.Widget dot(PdfColor c, String big, String small) => pw.Row(
    children: [
      pw.Container(
        width: 9,
        height: 9,
        decoration: pw.BoxDecoration(color: c, shape: pw.BoxShape.circle),
      ),
      pw.SizedBox(width: 4),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(big, style: b(11)),
          pw.Text(small, style: t(7, color: _grey)),
        ],
      ),
    ],
  );

  pw.Widget donut(int c, int w, int bl, String center, String sub) => pw.SizedBox(
    width: 118,
    height: 118,
    child: pw.Stack(
      alignment: pw.Alignment.center,
      children: [
        pw.Chart(
          grid: pw.PieGrid(),
          datasets: [
            if (c > 0) pw.PieDataSet(value: c, color: _green, innerRadius: 30, legendPosition: pw.PieLegendPosition.none),
            if (w > 0) pw.PieDataSet(value: w, color: _red, innerRadius: 30, legendPosition: pw.PieLegendPosition.none),
            if (bl > 0) pw.PieDataSet(value: bl, color: _amber, innerRadius: 30, legendPosition: pw.PieLegendPosition.none),
          ],
        ),
        pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text(center, style: b(15)),
            pw.Text(sub, style: t(7, color: _grey)),
          ],
        ),
      ],
    ),
  );

  pw.Widget legend(PdfColor c, String name, String sub) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 7),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: 10,
          height: 10,
          margin: const pw.EdgeInsets.only(top: 2),
          decoration: pw.BoxDecoration(color: c, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2))),
        ),
        pw.SizedBox(width: 6),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(name, style: b(9.5)),
            pw.Text(sub, style: t(7.5, color: _grey)),
          ],
        ),
      ],
    ),
  );

  pw.Widget card(pw.Widget child, {PdfColor color = _paleBlue, pw.EdgeInsets? padding}) => pw.Container(
    padding: padding ?? const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(color: color, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10))),
    child: child,
  );

  pw.Widget bullet(String text, {PdfColor color = _blue}) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: 4,
          height: 4,
          margin: const pw.EdgeInsets.only(top: 4.5, right: 7),
          decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
        ),
        pw.Expanded(child: pw.Text(text, style: t(8.8, height: 1.4))),
      ],
    ),
  );

  pw.Widget warning(ExamWarning w) {
    final (c, bg, tag) = switch (w.level) {
      WarnLevel.harsh => (_red, _paleRed, 'SERT UYARI'),
      WarnLevel.warn => (_orange, _paleAmber, 'DİKKAT'),
      WarnLevel.good => (_green, _paleGreen, 'TOPARLADIN'),
    };
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 5),
      padding: const pw.EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border(left: pw.BorderSide(color: c, width: 3)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 78,
            child: pw.Align(alignment: pw.Alignment.topLeft, child: chip(tag, c)),
          ),
          pw.Expanded(
            child: pw.Text(_clean(w.text), style: t(8.6, height: 1.4, font: w.level == WarnLevel.harsh ? f.bold : f.regular)),
          ),
        ],
      ),
    );
  }

  /// Tablo hücresi.
  pw.Widget cell(String text, {pw.TextStyle? style, pw.Alignment align = pw.Alignment.centerLeft}) => pw.Container(
    alignment: align,
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    child: pw.Text(text, style: style ?? t(8.8)),
  );
}

/// Başlık sayfa sonunda tek kalmasın: ilk iki parçayı birlikte tutar.
List<pw.Widget> _keep(List<pw.Widget> ws) => ws.length < 2
    ? ws
    : [
        // Bölünmez: ikisi birlikte sonraki sayfaya geçer.
        pw.Inseparable(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [ws[0], ws[1]]),
        ),
        ...ws.skip(2),
      ];

/// Konu konu tek tek "dikkat" satırlarını tek kartta toplar; sert uyarılar tek tek kalır.
List<pw.Widget> _warnings(_Kit k, AppState s, MockExam m, List<ExamWarning> ws) {
  final harsh = [
    for (final w in ws)
      if (w.level == WarnLevel.harsh) w,
  ];
  final warn = [
    for (final w in ws)
      if (w.level == WarnLevel.warn) w,
  ];
  final good = [
    for (final w in ws)
      if (w.level == WarnLevel.good) w,
  ];
  final out = [for (final w in harsh) k.warning(w)];
  final topicWarn = [
    for (final w in warn)
      if (w.topicId != null) w,
  ];
  if (topicWarn.length > 3) {
    for (final w in warn) {
      if (w.topicId == null) out.add(k.warning(w));
    }
    final names = [for (final w in topicWarn) '${s.curriculum.topicById[w.topicId]?.name ?? ''} (${m.missed[w.topicId] ?? 1})'];
    out.add(
      k.warning(
        ExamWarning(
          WarnLevel.warn,
          '${topicWarn.length} konu bu denemede kaçtı ve hâlâ tamamlanmadı: ${names.join(', ')}. '
          'Bu hafta kapatmazsan bir sonraki denemede yine gider.',
        ),
      ),
    );
  } else {
    out.addAll([for (final w in warn) k.warning(w)]);
  }
  out.addAll([for (final w in good.take(6)) k.warning(w)]);
  return out;
}

pw.Widget _statusChip(_Kit k, AppState s, Topic t) => switch (s.statusOf(t.id)) {
  TopicStatus.done => k.chip('BİTMİŞ AMA KAÇTI', _orange),
  TopicStatus.studying => k.chip('ÇALIŞILIYOR', _blue),
  TopicStatus.none => k.chip('BAŞLANMAMIŞ', _red),
};

/// Deneme bölümleri ve D/Y/B tablosu.
pw.Widget _sectionTable(_Kit k, List<SectionResult> secs) {
  final c = secs.fold(0, (a, x) => a + x.correct), w = secs.fold(0, (a, x) => a + x.wrong), b = secs.fold(0, (a, x) => a + x.blank);
  final total = secs.fold(0, (a, x) => a + x.total);
  final net = secs.fold(0.0, (a, x) => a + x.net);
  pw.Widget head(String s, [pw.Alignment al = pw.Alignment.centerLeft]) => k.cell(
    s,
    style: k.b(8.5, color: PdfColors.white),
    align: al,
  );
  return pw.Table(
    columnWidths: const {
      0: pw.FlexColumnWidth(3),
      1: pw.FlexColumnWidth(1),
      2: pw.FlexColumnWidth(1),
      3: pw.FlexColumnWidth(1),
      4: pw.FlexColumnWidth(1),
      5: pw.FlexColumnWidth(1.2),
      6: pw.FlexColumnWidth(3),
    },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
        children: [head('Ders'), head('Soru'), head('Doğru'), head('Yanlış'), head('Boş'), head('Net'), head('Net oranı')],
      ),
      for (var i = 0; i < secs.length; i++)
        pw.TableRow(
          decoration: pw.BoxDecoration(color: i.isEven ? _paleBlue : PdfColors.white),
          verticalAlignment: pw.TableCellVerticalAlignment.middle,
          children: [
            k.cell(secs[i].section.name, style: k.b(9)),
            k.cell('${secs[i].total}'),
            k.cell('${secs[i].correct}', style: k.b(9, color: _green)),
            k.cell('${secs[i].wrong}', style: k.b(9, color: _red)),
            k.cell('${secs[i].blank}', style: k.b(9, color: const PdfColor.fromInt(0xFFC98A00))),
            k.cell(fmtNet(secs[i].net), style: k.b(9.5, color: secs[i].net < 0 ? _red : _ink)),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5),
              child: pw.Row(
                children: [
                  pw.Expanded(child: k.fill(secs[i].ratio, _ratioColor(secs[i].ratio))),
                  pw.SizedBox(width: 5),
                  pw.SizedBox(
                    width: 26,
                    child: pw.Text(_pct(math.max(0, secs[i].ratio)), style: k.t(7.5, color: _grey)),
                  ),
                ],
              ),
            ),
          ],
        ),
      pw.TableRow(
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _navy, width: 1)),
        ),
        children: [
          k.cell('TOPLAM', style: k.b(9)),
          k.cell('$total', style: k.b(9)),
          k.cell('$c', style: k.b(9, color: _green)),
          k.cell('$w', style: k.b(9, color: _red)),
          k.cell('$b', style: k.b(9, color: const PdfColor.fromInt(0xFFC98A00))),
          k.cell(fmtNet(net), style: k.b(10.5)),
          k.cell(total == 0 ? '' : 'başarı ${_pct(math.max(0, net / total))}', style: k.t(8, color: _grey)),
        ],
      ),
    ],
  );
}

PdfColor _ratioColor(double r) => r >= 0.5
    ? _green
    : r >= 0.3
    ? _orange
    : _red;

pw.Widget _subTests(_Kit k, MockExam m) {
  final groups = <(String, List<String>)>[];
  for (final e in (sectionSubjects[m.kind] ?? const <String, List<String>>{}).entries) {
    final ids = [
      for (final id in e.value)
        if (m.sub[id] != null) id,
    ];
    if (ids.isEmpty) continue;
    groups.add((_sectionByKey(m.kind, e.key)?.name ?? e.key, ids));
  }
  if (groups.isEmpty) return pw.SizedBox();
  pw.Widget box((String, List<String>) g, PdfColor bg) => k.card(
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('${g.$1.toUpperCase()} ALT TESTLERİ', style: k.b(9)),
        pw.SizedBox(height: 6),
        for (final id in g.$2)
          () {
            final sc = m.sub[id]!;
            final tot = sc.total ?? (sc.correct + sc.wrong);
            final bl = math.max(0, tot - sc.correct - sc.wrong);
            final name = sectionSubjectName(id);
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 74,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(name, style: k.b(8.8)),
                        pw.Text('${sc.correct}D · ${sc.wrong}Y · ${bl}B', style: k.t(6.8, color: _grey)),
                      ],
                    ),
                  ),
                  pw.Expanded(child: k.bar([(sc.correct, _green), (sc.wrong, _red), (bl, _amber)])),
                  pw.SizedBox(
                    width: 38,
                    child: pw.Text(
                      fmtNet(sc.net),
                      textAlign: pw.TextAlign.right,
                      style: k.b(9.5, color: sc.net < 0 ? _red : _ink),
                    ),
                  ),
                ],
              ),
            );
          }(),
      ],
    ),
    color: bg,
  );
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          if (i > 0) pw.SizedBox(width: 10),
          pw.Expanded(child: box(groups[i], i.isEven ? _paleBlue : _palePurple)),
        ],
      ],
    ),
  );
}

/// TYT alt test adları.
String sectionSubjectName(String id) =>
    const {
      'tyt-tar': 'Tarih',
      'tyt-cog': 'Coğrafya',
      'tyt-fel': 'Felsefe',
      'tyt-din': 'Din Kültürü',
      'tyt-fiz': 'Fizik',
      'tyt-kim': 'Kimya',
      'tyt-biy': 'Biyoloji',
    }[id] ??
    id;

/// Eksik konular, derse göre gruplu.
List<pw.Widget> _topicBlocks(_Kit k, AppState s, Map<String, int> missed, {Map<String, int>? examCounts}) {
  final bySubject = <Subject, List<MapEntry<Topic, int>>>{};
  for (final e in missed.entries) {
    final t = s.curriculum.topicById[e.key];
    if (t == null) continue;
    bySubject.putIfAbsent(t.subject, () => []).add(MapEntry(t, e.value));
  }
  final subjects = bySubject.keys.toList()
    ..sort((a, b) => bySubject[b]!.fold(0, (x, e) => x + e.value).compareTo(bySubject[a]!.fold(0, (x, e) => x + e.value)));
  final maxCount = missed.values.fold(1, math.max);
  final out = <pw.Widget>[];
  for (final sb in subjects) {
    final list = bySubject[sb]!..sort((a, b) => b.value.compareTo(a.value));
    final sum = list.fold(0, (x, e) => x + e.value);
    final block = <pw.Widget>[k.band(_subjectLabel(sb).toUpperCase(), '$sum soru kaçtı')];
    for (var i = 0; i < list.length; i++) {
      final t = list[i].key, n = list[i].value;
      final ex = examCounts?[t.id];
      block.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          color: i.isEven ? _paleBlue : PdfColors.white,
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(t.name, style: k.b(8.8), maxLines: 2),
                    pw.Text(
                      '${ex != null && ex > 1 ? '$ex denemede kaçtı · ' : ''}kapatmak ~${fmtH(hoursToClose(s, t))}',
                      style: k.t(7, color: _grey),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(flex: 2, child: k.fill(n / maxCount, ex != null && ex > 1 ? _red : _orange)),
              pw.SizedBox(width: 6),
              pw.SizedBox(width: 40, child: pw.Text('$n soru', style: k.b(8.8))),
              pw.SizedBox(
                width: 92,
                child: pw.Align(alignment: pw.Alignment.centerRight, child: _statusChip(k, s, t)),
              ),
            ],
          ),
        ),
      );
    }
    out.addAll(_keep(block));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Tek deneme
// ---------------------------------------------------------------------------

Future<Uint8List> examReportPdf(AppState s, MockExam m, ReportFonts f, {DateTime? now}) async {
  final a = analyzeExam(s, m);
  final secs = [
    for (final x in a.sections)
      if (x.total > 0) x,
  ];
  final c = secs.fold(0, (x, e) => x + e.correct), w = secs.fold(0, (x, e) => x + e.wrong), bl = secs.fold(0, (x, e) => x + e.blank);
  final total = a.total;
  final k = _Kit(f, _examTitle(m), 'DENEME ANALİZ KÂĞIDI', '${m.kind}  ·  ${fmtDate(m.date)}  ·  $total soru', now ?? DateTime.now());
  final warnings = examWarnings(s, m, now: now);
  final pr = projectGaps(s, a);
  final same = [...s.examsOf(m.kind).where((x) => x.id != m.id && x.date.isBefore(m.date))]..sort((x, y) => y.date.compareTo(x.date));
  final prev = same.firstOrNull;

  final doc = pw.Document(title: '${_examTitle(m)} analiz', author: 'ÇAKIR', creator: 'ÇAKIR');
  doc.addPage(
    pw.MultiPage(
      pageTheme: k.theme(),
      header: k.header,
      footer: k.footer,
      build: (ctx) => [
        // Özet
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: k.card(
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('TOPLAM NET', style: k.b(9, color: _grey)),
                    pw.Text(fmtNet(m.net), style: k.t(40, font: f.heavy)),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        pw.Expanded(child: k.dot(_green, '$c', 'Doğru')),
                        pw.Expanded(child: k.dot(_red, '$w', 'Yanlış')),
                        pw.Expanded(child: k.dot(_amber, '$bl', 'Boş')),
                      ],
                    ),
                    if (prev != null) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Önceki ${m.kind} denemesi (${fmtDateShort(prev.date)}): ${fmtNet(prev.net)} net  »  '
                        '${m.net >= prev.net ? '+' : ''}${fmtNet(m.net - prev.net)}',
                        style: k.b(8.5, color: m.net >= prev.net ? _green : _red),
                      ),
                    ],
                  ],
                ),
                color: _paleGreen,
                padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 12),
              ),
            ),
            pw.SizedBox(width: 18),
            k.donut(c, w, bl, '$total', 'soru'),
            pw.SizedBox(width: 12),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                k.legend(_green, 'Doğru', '$c soru · ${_pct(c / math.max(1, total))}'),
                k.legend(_red, 'Yanlış', '$w soru · ${_pct(w / math.max(1, total))}'),
                k.legend(_amber, 'Boş', '$bl soru · ${_pct(bl / math.max(1, total))}'),
              ],
            ),
          ],
        ),

        k.h('DERSLERE GÖRE'),
        _sectionTable(k, secs),
        _subTests(k, m),

        if (a.comments.isNotEmpty) ...[
          k.h('GENEL YORUM'),
          k.card(pw.Column(children: [for (final x in a.comments) k.bullet(_clean(x))]), color: _paleAmber),
        ],

        if (warnings.isNotEmpty)
          ..._keep([k.h('ÖNCEKİ VE SONRAKİ DENEMELERLE KIYAS', trailing: 'arada ne çalıştığına bakarak'), ..._warnings(k, s, m, warnings)]),

        // Konu dağılımı
        if (m.missed.isNotEmpty) ...[
          ..._keep([
            k.h('KONU DAĞILIMI: YANLIŞ VE BOŞ YAPTIĞIN KONULAR', trailing: '${m.missed.values.fold(0, (x, e) => x + e)} soru'),
            ..._topicBlocks(k, s, m.missed),
          ]),
        ] else
          k.card(
            pw.Text(
              'Bu denemede yanlış ve boşlarının konularını işaretlememişsin. Uygulamada Düzenle » "Yanlış / boş konuları işaretle" '
              'yaparsan bu kâğıtta konu dağılımı, öncelik sırası ve kapatma süresi de çıkar.',
              style: k.b(9, color: _red),
            ),
            color: _paleRed,
          ),

        // Boşlar
        k.h('BOŞLAR'),
        for (final x in secs)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              children: [
                pw.SizedBox(width: 120, child: pw.Text(x.section.name, style: k.b(9))),
                pw.Expanded(child: k.fill(x.total == 0 ? 0 : x.blank / x.total, _amber)),
                pw.SizedBox(
                  width: 50,
                  child: pw.Text('  ${x.blank} / ${x.total}', style: k.b(9, color: const PdfColor.fromInt(0xFFC98A00))),
                ),
              ],
            ),
          ),
        if (secs.isNotEmpty)
          () {
            final worst = [...secs]..sort((x, y) => y.blank.compareTo(x.blank));
            final top = worst.first;
            if (bl == 0) {
              return pw.Text('Hiç boş yok: her soruya girmişsin. Yanlışların azsa bu iyi, çoksa eleme yapmayı öğren.', style: k.t(8, color: _grey));
            }
            return pw.Text(
              '$bl boşun ${top.blank} tanesi ${top.section.name} bölümünde. Boş yanlıştan iyidir; ama bir bölümde boşların çoğunluktaysa '
              'konu hiç çalışılmamış demektir.',
              style: k.t(8, color: _grey),
            );
          }(),

        // Öncelik sırası ve tahmin
        if (pr != null && pr.steps.isNotEmpty) ...[
          ..._keep([
            k.h('ÖNCELİK SIRASI', trailing: 'en az sürede en çok net getirenden'),
            for (var i = 0; i < math.min(8, pr.steps.length); i++)
              () {
                final st = pr.steps[i];
                final colors = [_blue, _blue, _red, _green, _purple, _orange, _blue, _red];
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        width: 18,
                        height: 18,
                        alignment: pw.Alignment.center,
                        decoration: pw.BoxDecoration(color: colors[i], shape: pw.BoxShape.circle),
                        child: pw.Text('${i + 1}', style: k.b(8.5, color: PdfColors.white)),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(st.gap.topic.name, style: k.b(9.5)),
                            pw.Text(
                              '${_subjectLabel(st.gap.topic.subject)} · ${st.gap.count} soru kaçtı · ${fmtH(st.gap.hours)}'
                              '${s.statusOf(st.gap.topic.id) == TopicStatus.done ? ' · bitmiş konu: özet tekrar + soru' : ' · önce konu, sonra soru'}',
                              style: k.t(7.8, color: _grey),
                            ),
                            pw.Text(
                              'Buraya kadar toplam ${fmtH(st.hours)} » YKS\'de +${fmtNet(st.gain)} net, ~${fmtRank(st.rank)}. sıra (${st.score.round()} puan)',
                              style: k.b(7.8, color: _green),
                            ),
                            _studyBox(k, s, st.gap.topic),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }(),
          ]),
          pw.SizedBox(height: 6),
          k.card(
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('ŞİMDİ', style: k.b(8, color: _grey)),
                      pw.Text('~${fmtRank(pr.now.rank)}.', style: k.t(20, font: f.heavy)),
                      pw.Text('${pr.type} sıralama · ${pr.now.score.round()} puan', style: k.t(8, color: _grey)),
                      pw.Text('TYT ${fmtNet(pr.tytNow)} · AYT ${fmtNet(pr.aytNow)}', style: k.t(8, color: _grey)),
                    ],
                  ),
                ),
                pw.Text('»', style: k.b(20, color: _green)),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('EKSİKLER KAPANINCA', style: k.b(8, color: _grey)),
                      pw.Text(
                        '~${fmtRank(pr.after.rank)}.',
                        style: k.t(20, font: f.heavy, color: _green),
                      ),
                      pw.Text('${pr.type} sıralama · ${pr.after.score.round()} puan', style: k.t(8, color: _grey)),
                      pw.Text('TYT ${fmtNet(pr.tytAfter)} · AYT ${fmtNet(pr.aytAfter)}', style: k.t(8, color: _grey)),
                    ],
                  ),
                ),
              ],
            ),
            color: _paleGreen,
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Toplam ${fmtH(a.totalHours)}; günde ${a.dailyFocusMinutes} dakika ayırırsan ${a.daysToClose} günde biter. '
            'Deneme $total soruluk; tam sınava oranlandı. ${pr.otherNote}. Sıralama ve puanlar YKS 2024–2025 sonuçlarına göre yaklaşıktır.',
            style: k.t(7.3, color: _grey),
          ),
        ],
      ],
    ),
  );
  return doc.save();
}

// ---------------------------------------------------------------------------
// Bugüne kadar
// ---------------------------------------------------------------------------

Future<Uint8List> allExamsReportPdf(AppState s, ReportFonts f, {DateTime? now}) async {
  final exams = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  final when = now ?? DateTime.now();
  final range = exams.isEmpty ? 'henüz deneme yok' : '${fmtDateShort(exams.first.date)} – ${fmtDate(exams.last.date)}';
  final k = _Kit(f, 'Bugüne kadar: ${exams.length} deneme', 'TÜM DENEMELER', range, when);

  // Satır verileri
  final rows = [for (final m in exams) (m: m, total: _totalOf(m), blank: math.max(0, _totalOf(m) - m.correct - m.wrong))];
  final allQ = rows.fold(0, (a, r) => a + r.total);
  final allC = exams.fold(0, (a, m) => a + m.correct), allW = exams.fold(0, (a, m) => a + m.wrong);
  final allB = rows.fold(0, (a, r) => a + r.blank);
  final allNet = allC - allW / 4;

  // Derslere göre toplam (TYT ve AYT ayrı).
  final secAgg = <String, ({String name, int n, int q, int c, int w, double first, double last})>{};
  for (final r in rows) {
    for (final e in r.m.scores.entries) {
      final sec = _sectionByKey(r.m.kind, e.key);
      if (sec == null) continue;
      final id = '${r.m.kind}-${e.key}';
      final q = e.value.totalOr(sec.count);
      final ratio = q == 0 ? 0.0 : e.value.net / q;
      final o = secAgg[id];
      secAgg[id] = (
        name: '${r.m.kind} ${sec.name}',
        n: (o?.n ?? 0) + 1,
        q: (o?.q ?? 0) + q,
        c: (o?.c ?? 0) + e.value.correct,
        w: (o?.w ?? 0) + e.value.wrong,
        first: o?.first ?? ratio,
        last: ratio,
      );
    }
  }

  // Konu toplamları: denemelerde kaçan + kaç denemede.
  final missed = <String, int>{}, examCounts = <String, int>{};
  for (final m in exams) {
    for (final e in m.missed.entries) {
      missed[e.key] = (missed[e.key] ?? 0) + e.value;
      examCounts[e.key] = (examCounts[e.key] ?? 0) + 1;
    }
  }
  final repeated = {
    for (final e in missed.entries)
      if ((examCounts[e.key] ?? 0) > 1) e.key: e.value,
  };
  final once = {
    for (final e in missed.entries)
      if ((examCounts[e.key] ?? 0) <= 1) e.key: e.value,
  };
  final gapHours = missed.keys.fold(0.0, (a, id) {
    final t = s.curriculum.topicById[id];
    return t == null ? a : a + hoursToClose(s, t);
  });
  final studied = [
    for (final x in topicTotals(s))
      if (x.questions > 0 || x.minutes > 0) x,
  ]..sort((a, b) => b.questions.compareTo(a.questions));
  final last = exams.lastOrNull;
  final road = roadmap(s, now: when);
  final maxRatio = rows.fold(0.05, (a, r) => math.max(a, r.total == 0 ? 0.0 : r.m.net / r.total));
  final lastWarnings = last == null ? const <ExamWarning>[] : examWarnings(s, last, now: when);

  final doc = pw.Document(title: 'ÇAKIR bugüne kadar', author: 'ÇAKIR', creator: 'ÇAKIR');
  doc.addPage(
    pw.MultiPage(
      pageTheme: k.theme(),
      header: k.header,
      footer: k.footer,
      build: (ctx) => [
        pw.Row(
          children: [
            for (final (label, value, color) in [
              ('DENEME', '${exams.length}', _paleBlue),
              ('ÇÖZÜLEN SORU', fmtInt(allQ), _paleBlue),
              ('TOPLAM NET', fmtNet(allNet), _paleGreen),
              ('BAŞARI', allQ == 0 ? '—' : _pct(math.max(0, allNet / allQ)), _paleAmber),
            ]) ...[
              pw.Expanded(
                child: k.card(
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(label, style: k.b(8, color: _grey)),
                      pw.Text(value, style: k.t(22, font: f.heavy)),
                    ],
                  ),
                  color: color,
                ),
              ),
              if (label != 'BAŞARI') pw.SizedBox(width: 8),
            ],
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            pw.Expanded(child: k.bar([(allC, _green), (allW, _red), (allB, _amber)], height: 10)),
            pw.SizedBox(width: 10),
            pw.Text('$allC doğru · $allW yanlış · $allB boş', style: k.b(8.5)),
          ],
        ),

        k.h('DENEMELER', trailing: 'başarı = net ÷ soru'),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(1.4),
            1: pw.FlexColumnWidth(4.2),
            2: pw.FlexColumnWidth(0.9),
            3: pw.FlexColumnWidth(0.9),
            4: pw.FlexColumnWidth(0.8),
            5: pw.FlexColumnWidth(0.8),
            6: pw.FlexColumnWidth(0.8),
            7: pw.FlexColumnWidth(1.1),
            8: pw.FlexColumnWidth(1.1),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
              children: [
                for (final h in ['Tarih', 'Deneme', 'Tür', 'Soru', 'D', 'Y', 'B', 'Net', 'Başarı'])
                  k.cell(h, style: k.b(8.3, color: PdfColors.white)),
              ],
            ),
            for (var i = 0; i < rows.length; i++)
              pw.TableRow(
                decoration: pw.BoxDecoration(color: i.isEven ? _paleBlue : PdfColors.white),
                verticalAlignment: pw.TableCellVerticalAlignment.middle,
                children: [
                  k.cell(fmtDateShort(rows[i].m.date), style: k.t(8.3)),
                  k.cell(_examTitle(rows[i].m), style: k.b(8.3)),
                  k.cell(rows[i].m.kind, style: k.b(8.3, color: rows[i].m.kind == 'TYT' ? _blue : _purple)),
                  k.cell('${rows[i].total}', style: k.t(8.3)),
                  k.cell('${rows[i].m.correct}', style: k.b(8.3, color: _green)),
                  k.cell('${rows[i].m.wrong}', style: k.b(8.3, color: _red)),
                  k.cell('${rows[i].blank}', style: k.b(8.3, color: const PdfColor.fromInt(0xFFC98A00))),
                  k.cell(fmtNet(rows[i].m.net), style: k.b(9)),
                  k.cell(rows[i].total == 0 ? '—' : _pct(math.max(0, rows[i].m.net / rows[i].total)), style: k.t(8.3)),
                ],
              ),
          ],
        ),

        if (rows.length > 1) ...[
          k.h('GELİŞİM', trailing: 'her sütun bir deneme; mavi TYT, mor AYT'),
          k.card(
            pw.SizedBox(
              height: 120,
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  for (final r in rows)
                    pw.Expanded(
                      child: pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                        child: pw.Column(
                          mainAxisAlignment: pw.MainAxisAlignment.end,
                          children: [
                            pw.Text(fmtNet(r.m.net), style: k.b(8)),
                            pw.SizedBox(height: 2),
                            pw.Container(
                              height: 4 + 70 * (r.total == 0 ? 0 : math.max(0, r.m.net / r.total) / maxRatio).clamp(0, 1).toDouble(),
                              decoration: pw.BoxDecoration(
                                color: r.m.kind == 'TYT' ? _blue : _purple,
                                borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(4)),
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(fmtDateShort(r.m.date), style: k.t(7, color: _grey)),
                            pw.Text(r.total == 0 ? '' : _pct(math.max(0, r.m.net / r.total)), style: k.t(7, color: _grey)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],

        if (road != null) ..._roadSection(k, s, road),

        if (secAgg.isNotEmpty) ...[
          k.h('DERSLERE GÖRE TOPLAM', trailing: 'ilk » son: o dersteki başarı oranı'),
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(3),
              1: pw.FlexColumnWidth(1),
              2: pw.FlexColumnWidth(1),
              3: pw.FlexColumnWidth(0.9),
              4: pw.FlexColumnWidth(0.9),
              5: pw.FlexColumnWidth(0.9),
              6: pw.FlexColumnWidth(1.1),
              7: pw.FlexColumnWidth(2.4),
              8: pw.FlexColumnWidth(1.7),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
                children: [
                  for (final h in ['Ders', 'Adet', 'Soru', 'D', 'Y', 'B', 'Net', 'Başarı', 'İlk » son'])
                    k.cell(h, style: k.b(8.3, color: PdfColors.white)),
                ],
              ),
              for (final (i, e) in secAgg.values.indexed)
                () {
                  final b = math.max(0, e.q - e.c - e.w);
                  final net = e.c - e.w / 4;
                  final r = e.q == 0 ? 0.0 : net / e.q;
                  final up = e.last - e.first;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(color: i.isEven ? _paleBlue : PdfColors.white),
                    verticalAlignment: pw.TableCellVerticalAlignment.middle,
                    children: [
                      k.cell(e.name, style: k.b(8.5)),
                      k.cell('${e.n}', style: k.t(8.3)),
                      k.cell('${e.q}', style: k.t(8.3)),
                      k.cell('${e.c}', style: k.b(8.3, color: _green)),
                      k.cell('${e.w}', style: k.b(8.3, color: _red)),
                      k.cell('$b', style: k.b(8.3, color: const PdfColor.fromInt(0xFFC98A00))),
                      k.cell(fmtNet(net), style: k.b(8.8, color: net < 0 ? _red : _ink)),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 5),
                        child: pw.Row(
                          children: [
                            pw.Expanded(child: k.fill(r, _ratioColor(r))),
                            pw.SizedBox(width: 4),
                            pw.Text(_pct(math.max(0, r)), style: k.t(7.3, color: _grey)),
                          ],
                        ),
                      ),
                      k.cell(
                        e.n < 2 ? 'tek deneme' : '${_pct(math.max(0, e.first))} » ${_pct(math.max(0, e.last))}',
                        style: k.b(8, color: e.n < 2 ? _grey : (up >= 0 ? _green : _red)),
                      ),
                    ],
                  );
                }(),
            ],
          ),
        ],

        if (repeated.isNotEmpty) ...[
          k.h('TEKRAR EDEN EKSİKLER', trailing: 'birden çok denemede kaçan konular'),
          k.card(
            pw.Text(
              '${repeated.length} konu birden fazla denemede kaçtı. Bunlar tesadüf değil: konu kapanmadan deneme çözmek aynı yanlışı tekrar ettirir. '
              'Önce bu listeyi bitir.',
              style: k.b(8.8, color: _red),
            ),
            color: _paleRed,
          ),
          ..._topicBlocks(k, s, repeated, examCounts: examCounts),
        ],
        if (once.isNotEmpty)
          ..._keep([k.h('DİĞER EKSİKLER', trailing: 'bir denemede kaçan konular'), ..._topicBlocks(k, s, once, examCounts: examCounts)]),
        if (missed.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text(
              'Toplam ${missed.length} eksik konu, ${missed.values.fold(0, (a, b) => a + b)} soru. Hepsini kapatmak yaklaşık ${fmtH(gapHours)} sürer; '
              'günde ${s.settings.dailyMinutes ~/ 2} dakika ayırırsan ${(gapHours * 60 / math.max(30, s.settings.dailyMinutes ~/ 2)).ceil()} günde biter.',
              style: k.b(8.5),
            ),
          ),

        k.h('KONU KONU ÇALIŞMAN', trailing: 'uygulamaya girdiğin soru ve süreler'),
        if (studied.isEmpty)
          pw.Text(
            'Henüz konu konu soru veya süre girmemişsin. Günlük çalışmanı girersen burada hangi konudan kaç soru çözdüğün görünür.',
            style: k.t(8.5, color: _grey),
          )
        else
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(5),
              1: pw.FlexColumnWidth(1.1),
              2: pw.FlexColumnWidth(1.4),
              3: pw.FlexColumnWidth(1.2),
              4: pw.FlexColumnWidth(1.3),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
                children: [
                  for (final h in ['Konu', 'Soru', 'D / Y', 'Başarı', 'Süre']) k.cell(h, style: k.b(8.3, color: PdfColors.white)),
                ],
              ),
              for (final (i, x) in studied.take(25).indexed)
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: i.isEven ? _paleBlue : PdfColors.white),
                  children: [
                    k.cell('${x.topic.name}  ·  ${_subjectLabel(x.topic.subject)}', style: k.t(8.2)),
                    k.cell('${x.questions}', style: k.b(8.3)),
                    k.cell('${x.correct} / ${x.wrong}', style: k.t(8.3)),
                    k.cell(x.rate == null ? '—' : _pct(x.rate!), style: k.t(8.3)),
                    k.cell(x.minutes == 0 ? '—' : fmtMinutes(x.minutes), style: k.t(8.3)),
                  ],
                ),
            ],
          ),

        if (lastWarnings.isNotEmpty)
          ..._keep([
            k.h('SON DENEMEDEN UYARILAR', trailing: '${_examTitle(last!)} · ${fmtDateShort(last.date)}'),
            ..._warnings(k, s, last, lastWarnings),
          ]),
      ],
    ),
  );
  return doc.save();
}

/// Dosya adı: "CAKIR_Analiz_OBA-Deneme-1_2026-12-05.pdf".
String reportFileName(MockExam? m, {DateTime? now}) {
  String slug(String x) => fold(x).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  if (m == null) return 'CAKIR_Bugune_Kadar_${ymd(now ?? DateTime.now())}.pdf';
  final n = slug(_examTitle(m));
  return 'CAKIR_Analiz_${n.isEmpty ? m.kind : n}_${ymd(m.date)}.pdf';
}

/// Yol haritası: şimdi » eksikler kapanınca, denemeden denemeye sıralama, konu konu takvim.
List<pw.Widget> _roadSection(_Kit k, AppState s, Roadmap r) {
  final f = k.f;
  pw.Widget col(String title, ({int rank, double score}) x, double tyt, double ayt, PdfColor c) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title, style: k.b(8, color: _grey)),
        pw.Text(
          '~${fmtRank(x.rank)}.',
          style: k.t(22, font: f.heavy, color: c),
        ),
        pw.Text('${r.type} sıralama · ${x.score.round()} puan', style: k.t(8, color: _grey)),
        pw.Text('TYT ${fmtNet(tyt)} · AYT ${fmtNet(ayt)}', style: k.t(8, color: _grey)),
      ],
    ),
  );
  final out = <pw.Widget>[
    k.h('YOL HARİTASI: NEREYE GİDİYORSUN?', trailing: 'tüm denemeler, tam sınava oranlı'),
    k.card(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              col('ŞİMDİ', r.now, r.tytNow, r.aytNow, _ink),
              pw.Text('»', style: k.b(22, color: _green)),
              pw.SizedBox(width: 16),
              col('EKSİKLER KAPANINCA', r.after, r.tytAfter, r.aytAfter, _green),
            ],
          ),
          if (r.now.rank > r.after.rank) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              '${fmtH(r.openHours)} çalışmayla yaklaşık ${fmtRank(r.now.rank - r.after.rank)} kişinin önüne geçersin '
              '(+${(r.after.score - r.now.score).round()} puan)${r.finish == null ? '' : '; günde ${r.focusMinutes} dakikayla ${fmtDate(r.finish!)}\'e kadar biter'}.',
              style: k.b(9),
            ),
          ],
          if (r.banked > 0)
            pw.Text(
              'Kapattığın ${r.closed.length} konu YKS\'de ~+${fmtNet(r.banked)} net: sonraki denemede ~${fmtRank(r.withBanked.rank)}. sıraya yakın görmelisin.',
              style: k.b(8.5, color: _green),
            ),
          if (r.goal != null && r.goalNeed != null)
            pw.Text(
              r.goalStep == 0
                  ? 'Hedef (${fmtRank(r.goal!.rank)}. sıra): şu an hedef aralığındasın.'
                  : r.goalStep != null
                  ? 'Hedef (${fmtRank(r.goal!.rank)}. sıra): listedeki ${r.goalStep}. konu bitince hedef aralığına girersin.'
                  : 'Hedef (${fmtRank(r.goal!.rank)}. sıra): eksikler kapandıktan sonra da '
                        '${[if (r.goalNeed!.tyt > 0) 'TYT +${fmtNet(r.goalNeed!.tyt)}', if (r.goalNeed!.ayt > 0) 'AYT +${fmtNet(r.goalNeed!.ayt)}'].join(', ')} net lazım.',
              style: k.b(8.5, color: _purple),
            ),
        ],
      ),
      color: _paleGreen,
    ),
  ];
  if (r.history.length > 1) {
    out.add(pw.SizedBox(height: 8));
    out.add(
      pw.Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (var i = 0; i < r.history.length; i++)
            () {
              final h = r.history[i];
              final d = i == 0 ? 0 : r.history[i - 1].rank - h.rank;
              return pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: const pw.BoxDecoration(color: _paleBlue, borderRadius: pw.BorderRadius.all(pw.Radius.circular(8))),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('${fmtDateShort(h.exam.date)} · ${h.exam.kind} · ${fmtNet(h.exam.net)} net', style: k.t(7.3, color: _grey)),
                    pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text('~${fmtRank(h.rank)}.', style: k.b(9.5)),
                        if (i > 0) pw.Text('  ${d >= 0 ? '+' : '-'}${fmtRank(d.abs())}', style: k.b(7.5, color: d >= 0 ? _green : _red)),
                      ],
                    ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
  if (r.steps.isNotEmpty) {
    out.add(pw.SizedBox(height: 8));
    out.add(pw.Text('Hangi konuyu çalışırsan ne olur? (birden çok denemede kaçanlar öne alındı)', style: k.b(9)));
    out.add(pw.SizedBox(height: 4));
    final colors = [_blue, _purple, _red, _green, _orange];
    for (var i = 0; i < math.min(10, r.steps.length); i++) {
      final st = r.steps[i];
      final hit = r.goalStep == i + 1;
      out.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                width: 16,
                height: 16,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(color: colors[i % colors.length], shape: pw.BoxShape.circle),
                child: pw.Text('${i + 1}', style: k.b(7.5, color: PdfColors.white)),
              ),
              pw.SizedBox(width: 7),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('${st.gap.topic.name}  ·  ${_subjectLabel(st.gap.topic.subject)}', style: k.b(8.8)),
                    pw.Text(
                      '${fmtH(st.gap.hours)} · ${st.gap.count} soru kaçtı${st.gap.exams > 1 ? ' · ${st.gap.exams} denemede' : ''} · '
                      '${fmtDateShort(st.finish)}\'a kadar » YKS\'de toplam +${fmtNet(st.gain)} net, ~${fmtRank(st.rank)}. sıra (${st.score.round()} puan)'
                      '${hit ? '  · HEDEF ARALIĞI' : ''}',
                      style: k.b(7.6, color: hit ? _purple : _green),
                    ),
                    _studyBox(k, s, st.gap.topic),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (r.steps.length > 10) out.add(pw.Text('… ve ${r.steps.length - 10} konu daha (uygulamada Yol haritası).', style: k.t(7.5, color: _grey)));
  }
  out.add(
    pw.Text(
      '${r.notes.join(' · ')}. Bir konudan YKS\'de genelde 1–2 soru çıkar; kazançlar buna göre. Sıralama ve puanlar YKS 2024–2025 sonuçlarına göre yaklaşık.',
      style: k.t(7.2, color: _grey),
    ),
  );
  return _keep(out);
}

/// Konunun altına: tıklanabilir video, şimdiye kadar çözdüğün, iPad'de dolduracağın kutular.
pw.Widget _studyBox(_Kit k, AppState s, Topic t) {
  final v = s.videoFor(t);
  final st = s.statsOf(t.id);
  pw.Widget box(String label, {double w = 34}) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(label, style: k.t(7.3, color: _grey)),
      pw.SizedBox(width: 3),
      pw.Container(
        width: w,
        height: 12,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: const PdfColor.fromInt(0xFFB8C0D6), width: 0.7),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
        ),
      ),
      pw.SizedBox(width: 8),
    ],
  );
  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 3),
    padding: const pw.EdgeInsets.fromLTRB(7, 4, 7, 4),
    decoration: const pw.BoxDecoration(color: _paleBlue, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.UrlLink(
          destination: v.url,
          child: pw.Text(
            v.pinned ? 'VİDEO: ${v.label}${v.minutes == null ? '' : ' · ${v.minutes} dk'}  (dokun, aç)' : 'VİDEO: ${v.label}  (dokun, ara)',
            style: pw.TextStyle(font: k.f.bold, fontSize: 7.6, color: _blue, decoration: pw.TextDecoration.underline),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          st.questions == 0 && st.minutes == 0
              ? 'Şimdiye kadar: bu konuya soru ya da süre girmedin.'
              : 'Şimdiye kadar: ${st.questions} soru · ${st.correct} D · ${st.wrong} Y'
                    '${st.correct + st.wrong == 0 ? '' : ' · başarı %${(100 * st.correct / (st.correct + st.wrong)).round()}'}'
                    '${st.minutes == 0 ? '' : ' · ${fmtMinutes(st.minutes)}'}',
          style: k.t(7.3, color: _ink),
        ),
        pw.SizedBox(height: 3),
        pw.Row(children: [box('İzledim (dk)'), box('Soru'), box('D', w: 26), box('Y', w: 26), box('Tarih', w: 40)]),
      ],
    ),
  );
}
