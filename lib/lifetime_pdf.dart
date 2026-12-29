// "Bugüne kadarki analiz" PDF'i: tüm çalışma kayıtlarının özeti, grafikleri ve yorumları.
part of 'report_pdf.dart';

/// Dosya adı: "Bugüne kadarki analiz 29.12.2026.pdf".
String lifetimeFileName({DateTime? now}) {
  final d = now ?? DateTime.now();
  return 'Bugüne kadarki analiz ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}.pdf';
}

String _lh(int minutes) {
  if (minutes < 60) return '$minutes dk';
  final h = minutes / 60;
  return h >= 100 ? '${h.round()} sa' : '${h.toStringAsFixed(1).replaceAll('.', ',').replaceFirst(',0', '')} sa';
}

String _dm(DateTime d) => '${d.day}.${d.month}';

/// Dikey çubuk grafik: [tops] çubuğun üstündeki küçük yazılar, [line] kesikli hedef çizgisi.
pw.Widget _vbars(
  _Kit k,
  List<num> values,
  List<String> labels, {
  List<PdfColor>? colors,
  PdfColor color = _blue,
  double height = 92,
  List<String>? tops,
  double? line,
  String? lineLabel,
}) {
  final mx = values.fold<double>(0, (a, v) => math.max(a, v.toDouble()));
  final hasLine = line != null && line > 0;
  final top = math.max(mx, hasLine ? line : 0) <= 0 ? 1.0 : math.max(mx, hasLine ? line : 0).toDouble();
  final room = height - (tops == null && !hasLine ? 2 : 10);
  final gutter = hasLine && lineLabel != null ? 30.0 : 0.0;
  final n = values.length;
  final every = n > 24 ? 3 : (n > 14 ? 2 : 1);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.SizedBox(
        height: height,
        child: pw.Stack(
          children: [
            pw.Positioned.fill(
              child: pw.Container(
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _track, width: 1))),
              ),
            ),
            // Hedef çizgisi çubukların arkasında kalır; yazısı sağdaki boşlukta.
            if (hasLine) ...[
              pw.Positioned(
                left: 0,
                right: 0,
                bottom: line / top * room,
                child: pw.Container(
                  height: 0.8,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: _red, width: 0.8, style: pw.BorderStyle.dashed)),
                  ),
                ),
              ),
              if (lineLabel != null)
                pw.Positioned(
                  right: 0,
                  bottom: line / top * room + 1.5,
                  child: pw.SizedBox(
                    width: gutter,
                    child: pw.Text(lineLabel, style: k.b(5.6, color: _red), textAlign: pw.TextAlign.right, maxLines: 2),
                  ),
                ),
            ],
            pw.Positioned.fill(
              child: pw.Padding(
                padding: pw.EdgeInsets.only(right: gutter),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < n; i++)
                      pw.Expanded(
                        child: pw.Padding(
                          padding: pw.EdgeInsets.symmetric(horizontal: n > 20 ? 0.8 : 2.5),
                          child: pw.Column(
                            mainAxisAlignment: pw.MainAxisAlignment.end,
                            children: [
                              if (tops != null && tops[i].isNotEmpty)
                                pw.Text(tops[i], style: k.t(n > 20 ? 5 : 6, color: _grey, height: 1), maxLines: 1),
                              pw.Container(
                                height: values[i] <= 0 ? 0 : math.max(1.5, values[i] / top * room),
                                decoration: pw.BoxDecoration(
                                  color: colors?[i] ?? color,
                                  borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(2)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 2),
      pw.Padding(
        padding: pw.EdgeInsets.only(right: gutter),
        child: pw.Row(
          children: [
            for (var i = 0; i < n; i++)
              pw.Expanded(
                child: pw.Text(
                  i % every == 0 ? labels[i] : '',
                  style: k.t(n > 20 ? 5.2 : 6.4, color: _grey, height: 1),
                  textAlign: pw.TextAlign.center,
                  maxLines: 1,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Yatay satır: ad, dolu çubuk, sağda değerler.
pw.Widget _hrow(_Kit k, String name, double ratio, PdfColor c, String right, {String? sub, double nameW = 128}) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 5),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.SizedBox(
        width: nameW,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(name, style: k.b(8.6), maxLines: 1),
            if (sub != null) pw.Text(sub, style: k.t(6.8, color: _grey, height: 1.2), maxLines: 1),
          ],
        ),
      ),
      pw.Expanded(child: k.fill(ratio, c, height: 8)),
      pw.SizedBox(width: 8),
      pw.SizedBox(width: 150, child: pw.Text(right, style: k.t(8, height: 1.2), textAlign: pw.TextAlign.right)),
    ],
  ),
);

PdfColor _accColor(double? a) => a == null ? _grey : (a >= .7 ? _green : (a >= .5 ? _amber : _red));
String _accText(double? a) => a == null ? '—' : _pct(a);

pw.Widget _note(_Kit k, LifeNote n) {
  final (c, bg, tag) = switch (n.tone) {
    LifeTone.good => (_green, _paleGreen, 'İYİ GİDİYOR'),
    LifeTone.warn => (_orange, _paleAmber, 'DİKKAT'),
    LifeTone.info => (_blue, _paleBlue, 'BİLGİ'),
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
          width: 104,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              k.chip(tag, c),
              pw.SizedBox(height: 3),
              pw.Text(n.title, style: k.b(8.6)),
            ],
          ),
        ),
        pw.Expanded(child: pw.Text(_clean(n.text), style: k.t(8.6, height: 1.4))),
      ],
    ),
  );
}

pw.Widget _kpi(_Kit k, String label, String value, String sub, PdfColor bg) => k.card(
  pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label, style: k.b(7.4, color: _grey)),
      pw.SizedBox(height: 2),
      pw.Text(value, style: k.t(18, font: k.f.heavy, height: 1.1), maxLines: 1),
      pw.Text(sub, style: k.t(7, color: _grey, height: 1.2), maxLines: 1),
    ],
  ),
  color: bg,
  padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
);

pw.Widget _kpiRow(_Kit k, List<pw.Widget> cards) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 8),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < cards.length; i++) ...[
        if (i > 0) pw.SizedBox(width: 8),
        pw.Expanded(child: cards[i]),
      ],
    ],
  ),
);

pw.Widget _chartCard(_Kit k, pw.Widget chart, String caption) => k.card(
  pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      chart,
      pw.SizedBox(height: 6),
      pw.Text(_clean(caption), style: k.t(8, color: _grey, height: 1.35)),
    ],
  ),
  color: PdfColors.white,
  padding: const pw.EdgeInsets.fromLTRB(10, 10, 10, 8),
);

/// Bugüne kadarki analiz PDF'i.
Future<Uint8List> lifetimeReportPdf(AppState s, ReportFonts f, {DateTime? now}) async {
  final when = now ?? DateTime.now();
  final r = buildLifetime(s, now: when);
  final t0 = dayOf(when);
  final range = r.isEmpty ? 'henüz kayıt yok' : '${fmtDateShort(r.first!)} – ${fmtDate(t0)}';
  final k = _Kit(f, 'Bugüne kadarki analiz', 'TÜM ÇALIŞMALAR', range, when);
  final t = r.total;
  final tgt = s.hourTargets;

  final body = <pw.Widget>[];
  void section(String title, List<pw.Widget> kids, {String? trailing}) {
    body.addAll(_keep([k.h(title, trailing: trailing), ...kids]));
  }

  // ---- Özet ----
  body.add(
    pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Text(
        r.isEmpty
            ? 'Henüz çalışma kaydın yok. Kronometreyle ya da elle kayıt girdikçe bu rapor dolar.'
            : '${r.name.isEmpty ? 'Bu rapor' : '${_clean(r.name)}, bu rapor'} ÇAKIR\'a girdiğin ${fmtInt(t.logs)} çalışma kaydından'
                  '${r.exams.isEmpty ? '' : ' ve ${r.exams.length} denemeden'} hazırlandı: ${fmtDate(r.first!)} – ${fmtDate(t0)} (${r.spanDays} gün).',
        style: k.t(9.2, height: 1.4),
      ),
    ),
  );
  if (!r.isEmpty) {
    body.add(
      _kpiRow(k, [
        _kpi(k, 'TOPLAM SÜRE', _lh(t.minutes), fmtMinutes(t.minutes), _paleBlue),
        _kpi(k, 'ÇÖZÜLEN SORU', fmtInt(t.questions), t.perHour == null ? 'saatte soru: —' : 'saatte ${t.perHour!.round()} soru', _paleBlue),
        _kpi(k, 'DOĞRULUK', _accText(t.acc), t.gq == 0 ? 'doğru/yanlış girilmemiş' : '${fmtInt(t.gq)} soruda • net ${fmtBigNet(t.gc - t.gw / 4)}', _paleGreen),
        _kpi(k, 'ÇALIŞILAN GÜN', '${r.activeDays} / ${r.spanDays}', r.spanDays == 0 ? '' : '${_pct(r.activeDays / r.spanDays)} gün', _paleAmber),
      ]),
    );
    body.add(
      _kpiRow(k, [
        _kpi(k, 'GÜNLÜK ORTALAMA', fmtMinutes(r.avgActive), 'çalıştığın günlerde • tümü ${fmtMinutes(r.avgAll)}', _palePurple),
        _kpi(k, 'EN UZUN SERİ', '${r.longestStreak} gün', r.currentStreak > 0 ? 'şu an ${r.currentStreak} gün' : 'şu an seri yok', _palePurple),
        _kpi(
          k,
          'EN İYİ GÜN',
          r.bestDay == null ? '—' : fmtMinutes(r.byDay[r.bestDay]!.minutes),
          r.bestDay == null ? '' : fmtDayLong(r.bestDay!),
          _palePurple,
        ),
        _kpi(k, 'YKS\'YE KALAN', r.daysToExam > 0 ? '${r.daysToExam} gün' : '—', fmtDate(s.settings.examDate), _paleRed),
      ]),
    );
  }
  section('Genel değerlendirme', [for (final n in r.notes) _note(k, n)]);
  if (r.tips.isNotEmpty) {
    section('Ne yapmalısın?', [for (final x in r.tips) k.bullet(_clean(x), color: _gold)]);
  }
  if (r.isEmpty) {
    final doc = pw.Document(title: 'Bugüne kadarki analiz', author: 'ÇAKIR', creator: 'ÇAKIR');
    doc.addPage(pw.MultiPage(pageTheme: k.theme(), header: k.header, footer: k.footer, build: (_) => body));
    return doc.save();
  }

  // ---- Hedefler ----
  final hitRows = <pw.Widget>[
    if (r.pastDays > 0)
      _hrow(k, 'Günlük hedef', r.daysTarget / r.pastDays, _green, '${r.daysTarget} / ${r.pastDays} gün (${_pct(r.daysTarget / r.pastDays)})', sub: fmtMinutes(tgt.target)),
    if (r.pastDays > 0 && tgt.min > 0)
      _hrow(k, 'Asgari', r.daysMin / r.pastDays, _amber, '${r.daysMin} / ${r.pastDays} gün (${_pct(r.daysMin / r.pastDays)})', sub: fmtMinutes(tgt.min)),
    if (r.pastWeeks > 0 && s.settings.weeklyQuestions > 0)
      _hrow(
        k,
        'Haftalık soru hedefi',
        r.weeksGoal / r.pastWeeks,
        _blue,
        '${r.weeksGoal} / ${r.pastWeeks} hafta (${_pct(r.weeksGoal / r.pastWeeks)})',
        sub: '${fmtInt(s.settings.weeklyQuestions)} soru',
      ),
  ];
  if (hitRows.isNotEmpty) {
    section('Hedefleri tutma', [k.card(pw.Column(children: hitRows), padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6))], trailing: 'bugün hariç');
  }

  // ---- Zaman ----
  final weeks = r.weeks.length > 20 ? r.weeks.sublist(r.weeks.length - 20) : r.weeks;
  final weekTarget = (s.settings.dailyMinutes <= 0 ? 240 : s.settings.dailyMinutes) * 7 / 60;
  final wStartName = trWeekdays[s.settings.planDay - 1].toLowerCase();
  final lastW = r.weeks.length >= 2 ? r.weeks[r.weeks.length - 2] : null;
  section('Haftalık çalışma süresi', [
    _chartCard(
      k,
      _vbars(
        k,
        [for (final w in weeks) w.a.minutes / 60],
        [for (final w in weeks) _dm(w.start)],
        tops: [for (final w in weeks) w.a.minutes == 0 ? '' : _lh(w.a.minutes).replaceAll(' sa', '').replaceAll(' dk', 'dk')],
        colors: [for (final w in weeks) sameDay(w.start, weeks.last.start) ? _gold : _blue],
        line: weekTarget,
        lineLabel: 'hedef ${weekTarget.round()} sa',
      ),
      'Saat olarak, haftalar $wStartName başlar (sarı: bu hafta, ${r.weeks.last.activeDays} gün çalıştın). '
      '${lastW == null ? '' : 'Geçen hafta ${_lh(lastW.a.minutes)}, ${fmtInt(lastW.a.questions)} soru. '}'
      '${r.weeks.length > 20 ? 'Son 20 hafta gösteriliyor.' : ''}',
    ),
  ], trailing: '${r.weeks.length} hafta');

  if (t.questions > 0) {
    final wq = s.settings.weeklyQuestions;
    section('Haftalık soru', [
      _chartCard(
        k,
        _vbars(
          k,
          [for (final w in weeks) w.a.questions],
          [for (final w in weeks) _dm(w.start)],
          tops: [for (final w in weeks) w.a.questions == 0 ? '' : '${w.a.questions}'],
          colors: [for (final w in weeks) wq > 0 && w.a.questions >= wq ? _green : (sameDay(w.start, weeks.last.start) ? _gold : _purple)],
          line: wq > 0 ? wq.toDouble() : null,
          lineLabel: wq > 0 ? 'hedef $wq' : null,
        ),
        'Her haftanın çözdüğün soru sayısı${wq > 0 ? ' (yeşil: haftalık hedefi tutan hafta)' : ''}. Bir haftada en çok ${fmtInt(r.weeks.map((w) => w.a.questions).reduce(math.max))} soru çözdün.',
      ),
    ]);
  }

  {
    final hs = k.b(7.6, color: _grey);
    final rows = r.weeks.reversed.take(16).toList();
    section('Hafta hafta', [
      k.card(
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(1.9),
            1: pw.FlexColumnWidth(1.0),
            2: pw.FlexColumnWidth(0.8),
            3: pw.FlexColumnWidth(0.9),
            4: pw.FlexColumnWidth(0.8),
            5: pw.FlexColumnWidth(0.8),
            6: pw.FlexColumnWidth(0.9),
            7: pw.FlexColumnWidth(1.0),
          },
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _track, width: 0.6)),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _paleBlue),
              children: [
                k.cell('HAFTA', style: hs),
                k.cell('SÜRE', style: hs, align: pw.Alignment.centerRight),
                k.cell('GÜN', style: hs, align: pw.Alignment.centerRight),
                k.cell('SORU', style: hs, align: pw.Alignment.centerRight),
                k.cell('DOĞRU', style: hs, align: pw.Alignment.centerRight),
                k.cell('YANLIŞ', style: hs, align: pw.Alignment.centerRight),
                k.cell('BOŞ', style: hs, align: pw.Alignment.centerRight),
                k.cell('DOĞRULUK', style: hs, align: pw.Alignment.centerRight),
              ],
            ),
            for (final w in rows)
              pw.TableRow(
                decoration: sameDay(w.start, r.weeks.last.start) ? const pw.BoxDecoration(color: _paleAmber) : null,
                children: [
                  k.cell('${fmtDateShort(w.start)} – ${fmtDateShort(addDays(w.start, 6))}', style: k.b(8.2)),
                  k.cell(w.a.minutes == 0 ? '—' : _lh(w.a.minutes), align: pw.Alignment.centerRight),
                  k.cell('${w.activeDays}', align: pw.Alignment.centerRight),
                  k.cell(w.a.questions == 0 ? '—' : fmtInt(w.a.questions), align: pw.Alignment.centerRight),
                  k.cell(w.a.gq == 0 ? '—' : fmtInt(w.a.gc), align: pw.Alignment.centerRight, style: k.t(8.6, color: _green)),
                  k.cell(w.a.gq == 0 ? '—' : fmtInt(w.a.gw), align: pw.Alignment.centerRight, style: k.t(8.6, color: _red)),
                  k.cell(w.a.gq == 0 ? '—' : fmtInt(math.max(0, w.a.gq - w.a.gc - w.a.gw)), align: pw.Alignment.centerRight, style: k.t(8.6, color: _grey)),
                  k.cell(_accText(w.a.acc), align: pw.Alignment.centerRight, style: k.b(8.4, color: _accColor(w.a.acc))),
                ],
              ),
          ],
        ),
        color: PdfColors.white,
        padding: const pw.EdgeInsets.all(4),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Text(
          'Yeniden eskiye${r.weeks.length > 16 ? ', son 16 hafta' : ''}; sarı satır bu hafta. Doğru, yanlış ve boş yalnız sonucunu girdiğin sorulardan.',
          style: k.t(7.4, color: _grey),
        ),
      ),
    ]);
  }

  final days30 = [for (var i = 29; i >= 0; i--) addDays(t0, -i)];
  final (last30, prev30) = r.window(30);
  section('Son 30 gün', [
    _chartCard(
      k,
      _vbars(
        k,
        [for (final d in days30) r.byDay[d]?.minutes ?? 0],
        [for (final d in days30) '${d.day}'],
        colors: [
          for (final d in days30)
            (r.byDay[d]?.minutes ?? 0) >= s.targetFor(d) ? _green : ((r.byDay[d]?.minutes ?? 0) >= tgt.min && tgt.min > 0 ? _amber : _orange),
        ],
        line: tgt.target.toDouble(),
        lineLabel: 'hedef',
        height: 84,
      ),
      'Gün gün çalışma süresi (yeşil: hedef tuttu, sarı: asgariyi geçti, turuncu: altında). '
      'Son 30 günde ${_lh(last30.minutes)}, ${fmtInt(last30.questions)} soru'
      '${prev30.minutes > 0 ? '; önceki 30 gün ${_lh(prev30.minutes)}, ${fmtInt(prev30.questions)} soru' : ''}.',
    ),
  ]);

  final pk = r.peakHours;
  section('Günün saatleri', [
    _chartCard(
      k,
      _vbars(
        k,
        [for (var h = 0; h < 24; h++) r.hourMinutes[h] / 60],
        [for (var h = 0; h < 24; h++) h.toString().padLeft(2, '0')],
        colors: [for (var h = 0; h < 24; h++) pk != null && (h == pk.$1 || h == (pk.$1 + 1) % 24) ? _gold : _blue],
        height: 76,
      ),
      pk == null
          ? 'Kayıtların saatine göre toplam çalışma.'
          : 'Toplam çalışmanın saatlere dağılımı. En yoğun aralık ${pk.$1.toString().padLeft(2, '0')}:00–${pk.$2.toString().padLeft(2, '0')}:00 (sarı).',
    ),
  ]);

  final order = [for (var i = 0; i < 7; i++) (s.settings.planDay - 1 + i) % 7];
  final wdAvg = [for (final i in order) r.weekdayCount[i] == 0 ? 0.0 : r.weekdayMinutes[i] / r.weekdayCount[i]];
  section('Haftanın günleri', [
    _chartCard(
      k,
      _vbars(
        k,
        wdAvg,
        [for (final i in order) trWeekdaysShort[i]],
        tops: [for (final v in wdAvg) v <= 0 ? '' : fmtMinutes(v.round())],
        colors: [for (final i in order) i >= 5 ? _purple : _blue],
        height: 76,
      ),
      'Her günün ortalama çalışma süresi (o günden kaç tane geçtiyse ona bölündü; mor: hafta sonu).',
    ),
  ]);

  // ---- Dersler ----
  final named = [for (final x in r.subjects) if (x.a.minutes > 0 || x.a.questions > 0) x]..sort((a, b) => b.a.minutes.compareTo(a.a.minutes));
  pw.Widget subjTable() {
    final hs = k.b(7.6, color: _grey);
    return pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(2.6),
        1: pw.FlexColumnWidth(1.1),
        2: pw.FlexColumnWidth(1.6),
        3: pw.FlexColumnWidth(0.9),
        4: pw.FlexColumnWidth(1.5),
        5: pw.FlexColumnWidth(1.0),
        6: pw.FlexColumnWidth(1.1),
      },
      border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _track, width: 0.6)),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _paleBlue),
          children: [
            k.cell('DERS', style: hs),
            k.cell('SÜRE', style: hs, align: pw.Alignment.centerRight),
            k.cell('PAY', style: hs),
            k.cell('SORU', style: hs, align: pw.Alignment.centerRight),
            k.cell('D / Y / B', style: hs, align: pw.Alignment.center),
            k.cell('DOĞRU', style: hs, align: pw.Alignment.centerRight),
            k.cell('SON', style: hs, align: pw.Alignment.centerRight),
          ],
        ),
        for (final x in named)
          pw.TableRow(
            verticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              k.cell(x.name, style: k.b(8.4)),
              k.cell(_lh(x.a.minutes), align: pw.Alignment.centerRight),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 5),
                child: pw.Row(
                  children: [
                    pw.Expanded(child: k.fill(named.first.a.minutes == 0 ? 0 : x.a.minutes / named.first.a.minutes, _blue, height: 6)),
                    pw.SizedBox(width: 4),
                    pw.SizedBox(width: 22, child: pw.Text(t.minutes == 0 ? '' : _pct(x.a.minutes / t.minutes), style: k.t(7, color: _grey), textAlign: pw.TextAlign.right)),
                  ],
                ),
              ),
              k.cell(x.a.questions == 0 ? '—' : fmtInt(x.a.questions), align: pw.Alignment.centerRight),
              k.cell(x.a.gq == 0 ? '—' : '${x.a.gc} / ${x.a.gw} / ${math.max(0, x.a.gq - x.a.gc - x.a.gw)}', align: pw.Alignment.center, style: k.t(8)),
              k.cell(_accText(x.a.acc), align: pw.Alignment.centerRight, style: k.b(8.4, color: _accColor(x.a.acc))),
              k.cell(x.last == null ? '—' : (daysBetween(x.last!, t0) == 0 ? 'bugün' : '${daysBetween(x.last!, t0)} g'), align: pw.Alignment.centerRight, style: k.t(8, color: x.last != null && daysBetween(x.last!, t0) >= 14 ? _red : _ink)),
            ],
          ),
      ],
    );
  }

  final ungraded = t.ungraded;
  section('Dersler', [
    k.card(subjTable(), color: PdfColors.white, padding: const pw.EdgeInsets.all(4)),
    pw.Padding(
      padding: const pw.EdgeInsets.only(top: 4),
      child: pw.Text('Doğruluk yalnız doğru/yanlışını girdiğin sorulardan hesaplanır. "Son": dersi en son kaç gün önce çalıştın (kırmızı: 14 gün ve üstü).', style: k.t(7.4, color: _grey)),
    ),
  ], trailing: '${named.length} ders');

  if (t.gq > 0) {
    final bl = math.max(0, t.gq - t.gc - t.gw);
    section('Doğru, yanlış, boş', [
      k.card(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            k.donut(t.gc, t.gw, bl, _accText(t.acc), 'doğruluk'),
            pw.SizedBox(width: 18),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  k.legend(_green, 'Doğru: ${fmtInt(t.gc)}', _pct(t.gc / t.gq)),
                  k.legend(_red, 'Yanlış: ${fmtInt(t.gw)}', '${_pct(t.gw / t.gq)} • 4 yanlış 1 doğruyu götürür: ${fmtBigNet(t.gw / 4)} net kayıp'),
                  k.legend(_amber, 'Boş: ${fmtInt(bl)}', _pct(bl / t.gq)),
                  if (ungraded > 0) k.legend(_track, 'Sonucu girilmemiş: ${fmtInt(ungraded)} soru', 'doğruluğa katılmadı'),
                ],
              ),
            ),
          ],
        ),
        color: PdfColors.white,
      ),
    ]);
  }

  // ---- Konular ----
  final topTopics = r.topics.take(15).toList();
  if (topTopics.isNotEmpty) {
    final hs = k.b(7.6, color: _grey);
    String st(TopicStatus x) => switch (x) {
      TopicStatus.done => 'bitti',
      TopicStatus.studying => 'çalışıyor',
      _ => '—',
    };
    section('En çok çalıştığın konular', [
      k.card(
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(3.2),
            1: pw.FlexColumnWidth(1.8),
            2: pw.FlexColumnWidth(1.0),
            3: pw.FlexColumnWidth(0.9),
            4: pw.FlexColumnWidth(1.0),
            5: pw.FlexColumnWidth(0.9),
          },
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _track, width: 0.6)),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _paleBlue),
              children: [
                k.cell('KONU', style: hs),
                k.cell('DERS', style: hs),
                k.cell('SÜRE', style: hs, align: pw.Alignment.centerRight),
                k.cell('SORU', style: hs, align: pw.Alignment.centerRight),
                k.cell('DOĞRU', style: hs, align: pw.Alignment.centerRight),
                k.cell('DURUM', style: hs, align: pw.Alignment.centerRight),
              ],
            ),
            for (final x in topTopics)
              pw.TableRow(
                verticalAlignment: pw.TableCellVerticalAlignment.middle,
                children: [
                  k.cell(x.name, style: k.b(8.2)),
                  k.cell(x.subject, style: k.t(7.8, color: _grey)),
                  k.cell(_lh(x.a.minutes), align: pw.Alignment.centerRight),
                  k.cell(x.a.questions == 0 ? '—' : fmtInt(x.a.questions), align: pw.Alignment.centerRight),
                  k.cell(_accText(x.a.acc), align: pw.Alignment.centerRight, style: k.b(8.2, color: _accColor(x.a.acc))),
                  k.cell(st(x.status), align: pw.Alignment.centerRight, style: k.t(7.8, color: x.status == TopicStatus.done ? _green : _grey)),
                ],
              ),
          ],
        ),
        color: PdfColors.white,
        padding: const pw.EdgeInsets.all(4),
      ),
    ], trailing: '${r.topics.length} konuda kayıt var');
  }

  final weak = [for (final x in r.topics) if (x.a.gq >= 15 && x.a.acc! < .6) x]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
  if (weak.isNotEmpty) {
    section('Doğruluğu düşük konular', [
      k.card(
        pw.Column(
          children: [
            for (final x in weak.take(10))
              _hrow(k, x.name, x.a.acc!, _accColor(x.a.acc), '${_pct(x.a.acc!)} • ${x.a.gc} D / ${x.a.gw} Y • ${fmtInt(x.a.gq)} soru', sub: x.subject, nameW: 170),
          ],
        ),
        color: _paleRed,
        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Text('En az 15 sorusunun sonucunu girdiğin ve doğruluğu %60\'ın altında kalan konular. Önce konu tekrarı, sonra kısa testler.', style: k.t(7.4, color: _grey)),
      ),
    ]);
  }

  // ---- Nasıl çalışıyorsun ----
  List<pw.Widget> breakdown(Map<String, LifeAgg> m, String Function(String) name, PdfColor c) {
    final es = m.entries.toList()..sort((a, b) => b.value.minutes.compareTo(a.value.minutes));
    final mx = es.isEmpty ? 0 : es.first.value.minutes;
    return [
      for (final e in es)
        if (e.value.minutes > 0 || e.value.questions > 0)
          _hrow(
            k,
            name(e.key),
            mx == 0 ? 0 : e.value.minutes / mx,
            c,
            '${_lh(e.value.minutes)} • ${fmtInt(e.value.questions)} soru • ${_accText(e.value.acc)}',
            sub: t.minutes == 0 ? null : '${_pct(e.value.minutes / t.minutes)} süre',
          ),
    ];
  }

  final kinds = breakdown(r.byKind, (x) => lifeKindNames[x] ?? x, _purple);
  if (kinds.isNotEmpty) {
    section('Çalışma türü', [k.card(pw.Column(children: kinds), color: _palePurple, padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6))], trailing: 'süre • soru • doğruluk');
  }
  final placesW = breakdown(r.byPlace, lifePlaceName, _blue);
  if (r.byPlace.keys.any((x) => x.isNotEmpty)) {
    section('Çalıştığın yer', [k.card(pw.Column(children: placesW), padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6))], trailing: 'süre • soru • doğruluk');
  }
  if (r.byMood.isNotEmpty || r.ratingCount.isNotEmpty) {
    final moodTotal = r.byMood.values.fold<int>(0, (a, x) => math.max(a, x.minutes));
    final rateTotal = r.ratingCount.values.fold<int>(0, (a, x) => math.max(a, x));
    section('Ruh hâli ve verim', trailing: 'oturum • süre • doğruluk', [
      k.card(
        pw.Column(
          children: [
            for (var i = 4; i >= 0; i--)
              if (r.byMood[i] != null)
                _hrow(
                  k,
                  lifeMoodNames[i],
                  moodTotal == 0 ? 0 : r.byMood[i]!.minutes / moodTotal,
                  i >= 3 ? _green : (i == 2 ? _blue : _red),
                  '${r.byMood[i]!.logs} oturum • ${_lh(r.byMood[i]!.minutes)} • ${_accText(r.byMood[i]!.acc)}',
                  sub: 'ruh hâli',
                ),
            for (var i = 3; i >= 0; i--)
              if (r.ratingCount[i] != null)
                _hrow(
                  k,
                  lifeRatingNames[i],
                  rateTotal == 0 ? 0 : r.ratingCount[i]! / rateTotal,
                  i >= 2 ? _green : (i == 1 ? _amber : _red),
                  '${r.ratingCount[i]} oturum',
                  sub: 'oturum değerlendirmesi',
                ),
          ],
        ),
        color: _paleGreen,
        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6),
      ),
    ]);
  }

  // ---- Denemeler ----
  for (final kind in ['TYT', 'AYT']) {
    final ex = [for (final m in r.exams) if (m.kind == kind) m];
    if (ex.isEmpty) continue;
    final shown = ex.length > 16 ? ex.sublist(ex.length - 16) : ex;
    final best = ex.map((x) => x.net).reduce(math.max);
    section('$kind denemeleri', [
      _chartCard(
        k,
        _vbars(
          k,
          [for (final m in shown) math.max(0, m.net)],
          [for (final m in shown) _dm(m.date)],
          tops: [for (final m in shown) fmtNet(m.net)],
          colors: [for (final m in shown) m.net == best ? _green : (kind == 'TYT' ? _blue : _purple)],
          height: 80,
        ),
        '${ex.length} deneme • ilk ${fmtNet(ex.first.net)}, son ${fmtNet(ex.last.net)}, en iyi ${fmtNet(best)} net (yeşil). '
        'Ortalama ${fmtNet(ex.fold(0.0, (a, m) => a + m.net) / ex.length)} net.${ex.length > 16 ? ' Son 16 deneme gösteriliyor.' : ''}',
      ),
    ], trailing: '${ex.length} deneme');
  }

  final doc = pw.Document(title: 'Bugüne kadarki analiz', author: 'ÇAKIR', creator: 'ÇAKIR');
  doc.addPage(pw.MultiPage(pageTheme: k.theme(), header: k.header, footer: k.footer, build: (_) => body));
  return doc.save();
}
