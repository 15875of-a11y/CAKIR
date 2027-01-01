// Analiz PDF'i, devam: Dersler, Konular, Yanlışlar, Denemeler, Hedef, Plan, Gelişim, Ek.
import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../gamify.dart';
import '../goal.dart';
import '../lifetime.dart';
import '../mistakes.dart';
import '../models.dart';
import '../projections.dart';
import '../rank_model.dart';
import '../rank_sim.dart';
import '../util.dart';
import '../week.dart';
import 'book.dart';
import 'charts.dart';
import 'cover.dart';
import 'facts.dart';
import 'kit.dart';
import 'sections_a.dart';
import 'story.dart';
import 'tr_ek.dart';

String _ago(int d) => d <= 0 ? 'bugün' : (d == 1 ? 'dün' : nb('$d gün önce'));
String _agoShort(int d) => d <= 0 ? 'bugün' : (d == 1 ? 'dün' : nb('$d gün'));

/// Ders rengiyle küçük kare + ad.
pw.Widget _subName(Kit k, String name, PdfColor c, {double size = 10.4, int max = 1}) => pw.Row(
  children: [
    Draw(k, (p) => p.rect(0, 0, 8, 8, fill: c, r: 2.4), w: 8, h: 8),
    pw.SizedBox(width: 6),
    pw.Expanded(child: k.t(name, size: size, max: max, lh: 1.15)),
  ],
);

// ---------------------------------------------------------------------------
// 4 · Dersler
// ---------------------------------------------------------------------------

Sec? secSubjects(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st;
  final named = [for (final e in f.subs) if (e.ls.id != null) e];
  if (named.isEmpty) return null;
  final hue = secHues['ders']!;
  final s = Sec(no, 'ders', 'Dersler', 'Dersler', hue, 'library', lead: st.subjectsLead(), prompts: const ['Hangi dersi erteliyorum, neden?', 'Bu ay hangi dersi bir basamak yukarı taşıyacağım?', 'Kolay geldiği için fazla çalıştığım ders', 'Öğretmenime soracağım soru']);

  final all = f.subs;
  final tot = math.max(1, r.total.minutes);
  final th0 = (1.5 * (all.length + 1)).clamp(13.0, 30.0) * gu;
  s.add((h) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.SizedBox(
        width: 14.5 * gu,
        height: h ?? th0,
        child: k.col([
          pw.Expanded(
            child: bookTower(k, [
              for (final e in all)
                if (e.a.minutes > 0) Spine(e.name.replaceAll('Din Kültürü ve Ahlak Bilgisi', 'Din Kültürü'), hShort(e.a.minutes), e.a.minutes.toDouble(), subjectColor(e.subject)),
            ]),
          ),
          k.t('kitap ne kadar kalınsa o kadar çalışmışsın', size: 9, c: ink2, align: 1, fill: true),
        ], h: double.infinity),
      ),
      pw.SizedBox(width: gu),
      pw.Expanded(
        child: tableFrame(k, hue, [th(k, 33, 'Ders'), th(k, 14, 'Süre', align: 2), th(k, 9, 'Pay', align: 2), th(k, 13, 'Soru', align: 2), th(k, 24, 'Doğruluk', align: 2), th(k, 15, 'Son', align: 2)], [
          for (final e in all)
            tableRow(k, [
              Cell(33, _subName(k, e.name, subjectColor(e.subject))),
              Cell(14, k.t(hShort(e.a.minutes), size: 10.2), align: 2),
              Cell(9, k.t(pct(e.a.minutes / tot), size: 10.2, c: ink2), align: 2),
              Cell(13, k.t(e.a.questions == 0 ? '–' : fmtInt(e.a.questions), size: 10.2), align: 2),
              Cell(24, accCell(k, e.a, w: 28), align: 2),
              Cell(15, k.t(_agoShort(e.daysSince(f.now)), size: 9.8, c: e.daysSince(f.now) >= 14 ? badInk : ink2), align: 2),
            ], link: 'ders-${e.id}', line: e != all.last),
        ]),
      ),
    ],
  ), id: 'ders-tablo', mark: 'Ders kulesi ve tablo');

  final main = [for (final e in named) if (e.a.minutes >= 30) e].take(14).toList();
  final nv = st.neverSubjects();
  final idle = st.idleSubjects();
  if (nv.isNotEmpty || idle.isNotEmpty) {
    s.add((h) => k.card(
      k.col([
        pw.Row(children: [k.ico('bed', size: 15, c: warnInk), pw.SizedBox(width: 6), k.h('Rafta uyuyanlar', size: 17.5, c: warnInk)]),
        k.gap(3),
        if (idle.isNotEmpty) k.t('2 haftadır açılmayan: ${andList([for (final e in idle.take(6)) '${e.name} (${nb('${e.daysSince(f.now)} gün')})'])}.', size: 10.8),
        if (nv.isNotEmpty) k.t('Hiç kaydı olmayan: ${andList(nv.length > 7 ? [...nv.take(6), '${nv.length - 6} ders daha'] : nv)}.', size: 10.8),
      ]),
      h: h,
      fill: hx(0xFFF8E3),
      line: hx(0xF0D48A),
      shadow: false,
    ));
  }

  // Önceki 4 hafta → son 4 hafta
  final mv = <(SubFacts, double, double)>[
    for (final e in named)
      if (f.weekly(e) case (final now, final prev) when now + prev >= 15) (e, prev / 60, now / 60),
  ]..sort((a, b) => (b.$3 - b.$2).compareTo(a.$3 - a.$2));
  if (mv.length >= 3) {
    final shown = mv.length <= 10 ? mv : [...mv.take(5), ...mv.sublist(mv.length - 5)];
    final mx = shown.fold(1.0, (a, e) => math.max(a, math.max(e.$2, e.$3))) * 1.04;
    s.add((h) => k.headCard(
      'Kim büyüdü, kim küçüldü?',
      k.col([
        for (final (e, a, b) in shown)
          pw.SizedBox(
            height: k.dense == 0 ? 1.25 * gu : 1.1 * gu,
            child: pw.Row(children: [
              pw.SizedBox(width: 118, child: _subName(k, e.name, subjectColor(e.subject), size: 10.4)),
              pw.Expanded(child: dumbbell(k, hue, a: a, b: b, mx: mx)),
              pw.SizedBox(width: 10),
              pw.SizedBox(width: 92, child: k.t('${nb('${d1(a)} sa')} iken ${nb('${d1(b)} sa')}', size: 10, c: ink2, align: 2)),
              pw.SizedBox(width: 8),
              pw.SizedBox(width: 50, child: pw.Align(alignment: pw.Alignment.centerRight, child: k.pill(
                (b - a).abs() < .1 ? 'aynı' : '${b > a ? '+' : '–'}${d1((b - a).abs())}',
                bg: (b - a).abs() < .1 ? hx(0xEDF1F7) : (b > a ? goodPale : badPale),
                c: (b - a).abs() < .1 ? ink2 : (b > a ? goodInk : badInk),
                size: 9.2,
              ))),
            ]),
          ),
        k.gap(4),
        pw.Row(children: [
          Draw(k, (p) => p.circle(4.5, 4.5, 3.7, fill: white, stroke: hue.fill, sw: 1.6), w: 9, h: 9), pw.SizedBox(width: 5), k.t('önceki dönem', size: 9.6, c: ink2),
          pw.SizedBox(width: 14),
          Draw(k, (p) => p.circle(4.5, 4.5, 4.2, fill: hue.fill), w: 9, h: 9), pw.SizedBox(width: 5), k.t('son 4 hafta', size: 9.6, c: ink2),
          pw.Expanded(child: k.t('haftalık ortalama saat', size: 9.6, c: ink2, align: 2)),
        ]),
      ]),
      color: hue.ink, icon: 'trending-up', sub: 'önceki 4 haftaya göre haftalık süren', h: h,
    ), id: 'ders-degisim', mark: 'Kim büyüdü, kim küçüldü?');
  }

  for (var i = 0; i < main.length; i++) {
    final e = main[i];
    s.add((h) => _subjectCard(x, e, i + 1, h), id: 'ders-${e.id}', mark: e.name, breakBefore: i == 0);
  }
  return s;
}

pw.Widget _subjectCard(Ctx x, SubFacts e, int n, double? h) {
  final k = x.k, f = x.f, st = x.st;
  final hue = Hue.of(subjectColor(e.subject));
  final tight = k.dense > 0;
  final ws = e.weeks.length > 18 ? e.weeks.sublist(e.weeks.length - 18) : e.weeks;
  final wk = f.r.weeks.length > 18 ? f.r.weeks.sublist(f.r.weeks.length - 18) : f.r.weeks;
  final g = e.graded(8);
  final rows = tight ? 4 : 5;
  final worst = g.take(tight ? 2 : 3).where((t) => t.a.acc! < .75).toList();
  final best = g.reversed.where((t) => t.a.acc! >= .6 && !worst.contains(t)).take(rows - worst.length).toList();
  final next = f.nextTopic(e);
  final late = e.daysSince(f.now) >= 14;

  pw.Widget line(String icon, PdfColor c, String name, pw.Widget end) => pw.Padding(
    padding: pw.EdgeInsets.only(bottom: tight ? 3.2 : 4.2),
    child: pw.Row(children: [
      k.ico(icon, size: 10.5, c: c, sw: 2.6),
      pw.SizedBox(width: 4),
      pw.Expanded(child: k.t(esc(name), size: 10.2, max: 1, lh: 1.18)),
      pw.SizedBox(width: 6),
      end,
    ]),
  );

  return k.headCard(
    '$n  ${e.name}',
    k.col([
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // süre
          pw.Expanded(
            flex: 27,
            child: k.col([
              k.t('hafta hafta süre', size: 9.2, c: ink2),
              k.gap(2),
              miniBars(k, [for (final v in ws) v.toDouble()], hue, h: tight ? 38 : 46, ends: wk.length < 2 ? null : [dm(wk.first.start), 'bu hafta']),
              k.gap(tight ? 4 : 7),
              if (e.topicCount > 0) ...[
                pw.Row(children: [
                  pw.Expanded(child: k.t('biten konu', size: 9.6, c: ink2)),
                  k.t('${e.done} / ${e.topicCount}', size: 10.2),
                ]),
                k.gap(2),
                k.meter(e.done / e.topicCount, hue.fill, h: 5.5),
              ],
            ]),
          ),
          pw.SizedBox(width: gu),
          // konular
          pw.Expanded(
            flex: 43,
            child: k.col([
              k.t(g.isEmpty ? 'en çok çalıştığın konular' : 'en zayıf ve en iyi konuların', size: 9.2, c: ink2),
              k.gap(tight ? 3 : 4),
              if (g.isNotEmpty) ...[
                for (final t in worst) line('arrow-down-right', t.a.acc! < .5 ? badInk : (t.a.acc! < .7 ? warnInk : ink2), f.label(t), accCell(k, t.a, w: 24)),
                for (final t in best) line('arrow-up-right', t.a.acc! < .7 ? ink2 : goodInk, f.label(t), accCell(k, t.a, w: 24)),
              ] else
                for (final t in e.topics.take(rows)) line('bookmark', hue.ink, f.label(t), k.t(hShort(t.a.minutes), size: 10.2, c: ink2)),
              if (g.isEmpty && e.topics.isEmpty) k.t('Bu dersin kayıtlarında konu seçili değil.', size: 10.2, c: ink2),
            ]),
          ),
          pw.SizedBox(width: gu),
          // yorum
          pw.Expanded(
            flex: 44,
            child: k.col([
              remark(k, st.subjectComment(e), c: hue.ink, size: 10.3),
              if (e.budget != null) ...[k.gap(tight ? 3 : 5), remark(k, st.needText(e), c: hue.ink, size: 10.3, icon: 'scale')],
            ]),
          ),
        ],
      ),
      if (h == null) k.gap(tight ? 3 : 5) else pw.Spacer(),
      pw.Container(
        padding: const pw.EdgeInsets.only(top: 3.5),
        decoration: CardDeco(k, fillColor: const PdfColor(1, 1, 1, 0), r: 0, shadow: false, under: (p) => p.line(0, .4, p.w, .4, hue.soft, sw: .8, dash: const [.1, 3])),
        child: pw.Row(children: [
          k.ico('history', size: 10.5, c: late ? badInk : ink2, sw: 2.1),
          pw.SizedBox(width: 4),
          k.t('son çalışma ${_ago(e.daysSince(f.now))}', size: 9.8, c: late ? badInk : ink2),
          pw.SizedBox(width: 12),
          pw.Expanded(child: next == null ? pw.SizedBox() : k.t('[[arrow-right]] Sırada: **${esc(f.labelOf(next))}**', size: 10, align: 2, max: 1)),
        ]),
      ),
    ], h: h == null ? null : double.infinity),
    color: hue.ink,
    sub: [hours(e.a.minutes), if (e.a.questions > 0) nb('${fmtInt(e.a.questions)} soru'), if (e.a.acc != null) 'doğruluk ${pct(e.a.acc!)}'].join('  ·  '),
    h: h,
    pad: pw.EdgeInsets.fromLTRB(12, tight ? 7 : 9, 11, tight ? 5 : 7),
  );
}

// ---------------------------------------------------------------------------
// 5 · Konular
// ---------------------------------------------------------------------------

Sec? secTopics(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st;
  if (r.topics.isEmpty) return null;
  final hue = secHues['konu']!;
  final s = Sec(no, 'konu', 'Konular', 'Konular', hue, 'target', lead: st.topicsLead(), prompts: const ['En çok ertelediğim konu hangisi?', 'Bu konuyu bir arkadaşıma nasıl anlatırdım?', 'Ezberleyip mantığını bilmediğim konu', 'Bu hafta bitireceğim üç konu']);

  if (f.priorities.isNotEmpty) {
    final ps = f.priorities.take(8).toList();
    final used = <String>{};
    final what = [for (final p in ps) st.priorityDo(p, used)];
    s.add((h) => k.title('Önce bunlar', c: hue.ink, icon: 'flag', right: 'kaçan soru × YKS\'deki ağırlık sırasıyla'), id: 'konu-oncelik', mark: 'Öncelik listesi', keep: true);
    s.blks.add(TableBlk(
      [
        for (var i = 0; i < ps.length; i++)
          () {
            final p = ps[i];
            final q = p.freq.perExam;
            return tableRow(k, [
              Cell(6, Draw(k, (c) => c
                ..circle(9, 9, 9, fill: i < 3 ? hue.ink : hue.soft)
                ..text('${i + 1}', 9 - .4, 13.6, size: 14, color: i < 3 ? white : hue.ink, script: true, align: 1), w: 18, h: 18)),
              Cell(36, pw.Padding(padding: const pw.EdgeInsets.only(right: 8), child: k.col([
                k.t(esc(f.labelOf(p.topic)), size: 11.2, lh: 1.14, max: 2),
                k.t(p.topic.subject.fullName, size: 9, c: ink2, lh: 1.2, max: 1),
              ]))),
              Cell(20, k.col([accCell(k, p.life.a, w: 34), k.t(nb('${p.life.a.gq} soruda'), size: 8.8, c: ink2, lh: 1.25)])),
              Cell(13, k.col([k.h(q < .05 ? '–' : '~${d1(q)}', size: 15, c: ink, lh: 1), k.t('soru / yıl', size: 8.8, c: ink2, lh: 1.15)])),
              Cell(46, k.t(what[i], size: 10, lh: 1.22, max: 3)),
              Cell(5, k.box(s: 12, c: hue.ink), align: 2),
            ], h: (k.dense == 0 ? 3 : 2.75) * gu, line: i != ps.length - 1);
          },
      ],
      (rows, cont, h) => tableFrame(k, hue, [th(k, 6, 'Sıra'), th(k, 36, 'Konu'), th(k, 20, 'Doğruluğun'), th(k, 13, 'YKS\'de'), th(k, 46, 'Ne yapmalı?'), th(k, 5, '', align: 2)], rows, h: h),
      gap: .5,
      minRows: 3,
    ));
    s.add((h) => k.t('YKS\'deki soru sayısı 2018–2026 sınavlarının konu dağılımından yaklaşık ortalamadır. Doğruluk yalnız sonucu girilen sorulardan hesaplanır.', size: 9, c: ink2, lh: 1.25), gap: .5);
  }

  final top = r.topics.take(8).toList();
  final mx = top.first.a.minutes.toDouble();
  final stale = f.stale.take(8).toList();
  pw.Widget topCard(double? h) => k.headCard(
    'En çok emek verdiklerin',
    k.col([
      for (final t in top)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4.5),
          child: k.col([
            pw.Row(children: [pw.Expanded(child: k.t(esc(f.label(t)), size: 10, max: 1, lh: 1.15)), pw.SizedBox(width: 6), k.t(hShort(t.a.minutes), size: 10, c: ink2)]),
            k.gap(1.5),
            Draw(k, (p) => p.corners(0, 0, math.max(3, p.w * t.a.minutes / math.max(1, mx)), p.h, 0, 2.5, 2.5, 0, hue.fill), h: 5),
          ]),
        ),
    ]),
    color: hue.ink, icon: 'book-open', h: h,
  );
  pw.Widget staleCard(double? h) => k.headCard(
    'Tozlananlar',
    k.col([
      k.t('3 haftadan uzun süredir dönmediğin konular. Her birine ${nb('10 soru')} yeter: unutmadığını gör.', size: 10.2, lh: 1.28),
      k.gap(6),
      for (final t in stale)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Row(children: [
            k.box(s: 10, c: hue.ink),
            pw.SizedBox(width: 6),
            pw.Expanded(child: k.t(esc(f.label(t)), size: 10.2, max: 1, lh: 1.18)),
            pw.SizedBox(width: 6),
            k.t(nb('${daysBetween(t.last!, f.t0)} gün'), size: 10, c: ink2),
          ]),
        ),
    ]),
    color: hue.ink, icon: 'cloud', h: h,
  );
  if (top.length >= 3) {
    s.add((h) => stale.isEmpty ? topCard(h) : k.cols([topCard(h), staleCard(h)], h: h), id: 'konu-emek', mark: stale.isEmpty ? 'En çok emek verdiklerin' : 'Emek verdiklerin ve tozlananlar');
  }
  final quad = [f.solid, f.easy, f.method, f.first];
  if (quad.fold(0, (a, b) => a + b.length) >= 6) {
    final zones = [
      ('Sağlam', 'çok emek, iyi sonuç', hx(0x0B6B5B), hx(0xE9F7F4)),
      ('Kolay kazanç', 'az emek, iyi sonuç', hx(0x3557C9), hx(0xEDF1FC)),
      ('Yöntem değiştir', 'çok emek, düşük sonuç', hx(0xC2332B), hx(0xFDEEEC)),
      ('Temelden başla', 'az emek, düşük sonuç', hx(0x9A6200), hx(0xFFF6E0)),
    ];
    final pick = <LifeTopic>{...f.method.take(4), ...f.first.take(3), ...f.solid.take(3), ...f.easy.take(2)};
    s.add((h) => k.headCard(
      'Emek–sonuç haritası',
      k.col([
        k.grow(h, 17 * gu, effortMap(
          k,
          hue,
          [
            for (var i = 0; i < 4; i++)
              for (final t in quad[i]) Dot(esc(cut(f.label(t), 26)), t.a.minutes.toDouble(), t.a.acc!, i, label: pick.contains(t)),
          ],
          midX: f.midMinutes.toDouble(),
          midY: Facts.goodAcc,
          zones: zones,
        )),
        k.gap(5),
        remark(k, 'Her nokta bir konu. Sağ alttaki konularda soru sayısını değil **yöntemi** değiştir; sol alttakiler ilk ciddi emeği bekliyor.', c: hue.ink),
      ], h: h == null ? null : double.infinity),
      color: hue.ink, icon: 'map', sub: 'en az 10 sonuçlu sorusu olan konular; dik çizgi ortanca süren (${dur(f.midMinutes)})', h: h,
    ), id: 'konu-harita', mark: 'Emek–sonuç haritası', grow: 4, breakBefore: f.priorities.length >= 5);

    pw.Widget list(int i, double? h) => k.card(
      k.col([
        pw.Row(children: [
          Draw(k, (p) => p.circle(4.5, 4.5, 4.5, fill: zoneDots[i]), w: 9, h: 9),
          pw.SizedBox(width: 5),
          pw.Expanded(child: k.h(zones[i].$1, size: 16, c: zones[i].$3)),
          k.t(nb('${quad[i].length} konu'), size: 9.4, c: ink2),
        ]),
        k.gap(4),
        for (final t in quad[i].take(5))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Row(children: [
              pw.Expanded(child: k.t(esc(f.label(t)), size: 10, max: 1, lh: 1.18)),
              pw.SizedBox(width: 5),
              k.t(pct(t.a.acc!), size: 10, c: ink),
            ]),
          ),
        if (quad[i].isEmpty) k.t('bu kutuda konu yok', size: 10, c: ink2),
        if (quad[i].length > 5) k.t('ve ${nb('${quad[i].length - 5} konu')} daha', size: 9.2, c: ink2),
      ]),
      h: h,
      line: mix(zones[i].$3, white, .6),
      pad: const pw.EdgeInsets.fromLTRB(10, 8, 10, 7),
    );
    s.add((h) => k.cols([list(1, h), list(0, h)], h: h, gap: .75 * gu));
    s.add((h) => k.cols([list(3, h), list(2, h)], h: h, gap: .75 * gu), gap: .5);
  }

  return s;
}

// ---------------------------------------------------------------------------
// 6 · Yanlışlar
// ---------------------------------------------------------------------------

Sec? secMistakes(Ctx x, String no) {
  final k = x.k, m = x.f.mk, st = x.st;
  if (m.todo == 0) return null;
  final hue = secHues['yanlis']!;
  final s = Sec(no, 'yanlis', 'Yanlışlar', 'Yanlışlar', hue, 'rotate-ccw', lead: st.mistakesLead(), prompts: const ['En sık yaptığım hata ve panzehiri', 'Bu hafta unutmayacağım üç tuzak', 'Yeniden çözeceğim soru']);
  final p0 = m.done / m.todo;

  s.add((h) => k.headCard(
    'Geri dönüş çubuğun',
    k.col([
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          k.h(pct(p0), size: 40, c: hue.ink, lh: .95),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(bottom: 5), child: k.t('kontrol edildi: ${nb('${fmtInt(m.done)} / ${fmtInt(m.todo)}')}', size: 11))),
        ],
      ),
      k.gap(6),
      k.meter(p0, hue.fill, h: 13),
      k.gap(9),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (i, v, n) in [
            (26, fmtInt(m.left), 'soru seni bekliyor'),
            (19, fmtInt(m.wrong), 'yanlış'),
            (19, fmtInt(m.blank), 'boş'),
            (25, '${fmtInt(m.weekDone)} / ${fmtInt(m.weekTodo)}', 'bu hafta bakılan'),
            if (m.examTodo > 0) (28, '${fmtInt(m.examDone)} / ${fmtInt(m.examTodo)}', 'denemelerden bakılan'),
          ])
            pw.Expanded(flex: i, child: bigStat(k, v, n, c: ink, size: 22)),
        ],
      ),
    ]),
    color: hue.ink, icon: 'rotate-ccw', sub: 'yanlış ve boş sorular', h: h,
  ), id: 'yanlis-durum', mark: 'Kontrol durumu');

  const ic = {'bilgi': 'brain', 'islem': 'calculator', 'dikkat': 'eye', 'sure': 'hourglass'};
  final rt = m.reasonTotal;
  s.add((h) => k.headCard(
    rt > 0 ? 'Yanlışlar neden oluyor?' : 'Yanlışının adını koy',
    k.col([
      if (rt > 0) ...[
        for (final e in (mistakeReasons.keys.toList()..sort((a, b) => (m.reasons[b] ?? 0).compareTo(m.reasons[a] ?? 0))))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Row(children: [
              k.dotIcon(ic[e]!, d: 20, bg: e == m.topReason ? hue.ink : hue.soft, c: e == m.topReason ? white : hue.ink),
              pw.SizedBox(width: 7),
              pw.SizedBox(width: 92, child: k.t(mistakeReasons[e]!, size: 11)),
              pw.Expanded(child: Draw(k, (p) => p.corners(0, 0, math.max(2, p.w * (m.reasons[e] ?? 0) / math.max(1, m.reasons.values.fold(1, math.max))), p.h, 0, 3, 3, 0, e == m.topReason ? hue.fill : hue.soft), h: 11)),
              pw.SizedBox(width: 8),
              pw.SizedBox(width: 74, child: k.t('${nb('${m.reasons[e] ?? 0} soru')} · ${pct((m.reasons[e] ?? 0) / rt)}', size: 10.2, c: ink2)),
            ]),
          ),
        k.gap(3),
        remark(k, st.reasonText(), c: hue.ink, size: 11),
      ] else ...[
        k.t(st.reasonText(), size: 11),
        k.gap(7),
        for (var i = 0; i < 4; i += 2)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 7),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final e in mistakeReasons.keys.toList().sublist(i, i + 2))
                  pw.Expanded(
                    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      k.dotIcon(ic[e]!, d: 20, bg: hue.ink),
                      pw.SizedBox(width: 7),
                      pw.Expanded(child: k.col([k.t(mistakeReasons[e]!, size: 11, lh: 1.15), k.t(mistakeReasonHints[e]!, size: 9.8, c: ink2, lh: 1.2)])),
                      pw.SizedBox(width: 6),
                    ]),
                  ),
              ],
            ),
          ),
      ],
    ]),
    color: hue.ink, icon: 'circle-help', sub: rt > 0 ? nb('nedeni yazılan $rt soru') : null, h: h,
  ), id: 'yanlis-neden', mark: 'Neden oluyor?');

  final subs = [for (final e in m.subjects.values) if (e.todo > 0) e]..sort((a, b) => b.left.compareTo(a.left));
  if (subs.length >= 2) {
    final top = subs.take(8).toList();
    final mx = top.fold(1, (a, e) => math.max(a, e.todo));
    s.add((h) => k.headCard(
      'Hangi derste birikti?',
      k.col([
        for (final e in top)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(children: [
              pw.SizedBox(width: 112, child: _subName(k, e.name, hx(e.color.toARGB32() & 0xFFFFFF), size: 10.6)),
              pw.Expanded(child: Draw(k, (p) {
                final wd = p.w * e.done / mx, wl = p.w * e.left / mx;
                if (wd > 0) p.corners(0, 0, wd, p.h, 0, wl > 0 ? 0 : 3, wl > 0 ? 0 : 3, 0, good);
                if (wl > 0) p.corners(wd + (wd > 0 ? 2 : 0), 0, math.max(2, wl - (wd > 0 ? 2 : 0)), p.h, 0, 3, 3, 0, hue.soft);
              }, h: 11)),
              pw.SizedBox(width: 8),
              pw.SizedBox(width: 92, child: k.t('${nb('${e.left} bekliyor')}${e.done > 0 ? ' · ${nb('${e.done} tamam')}' : ''}', size: 9.8, c: ink2)),
            ]),
          ),
        k.gap(2),
        pw.Row(children: [
          Draw(k, (p) => p.rect(0, 0, 9, 9, fill: good, r: 2.4), w: 9, h: 9), pw.SizedBox(width: 5), k.t('kontrol edildi', size: 9.6, c: ink2),
          pw.SizedBox(width: 14),
          Draw(k, (p) => p.rect(0, 0, 9, 9, fill: hue.soft, r: 2.4), w: 9, h: 9), pw.SizedBox(width: 5), k.t('bekliyor', size: 9.6, c: ink2),
        ]),
      ]),
      color: hue.ink, icon: 'library', sub: 'çalışma kayıtlarındaki yanlış ve boşlar', h: h,
    ));
  }

  final pend = m.pending.take(24).toList();
  if (pend.isNotEmpty) {
    s.add((h) => k.title('Sırayla bitir', c: hue.ink, icon: 'list-checks', right: m.pending.length > pend.length ? 'en yeni ${pend.length}; toplam ${nb('${m.pending.length} kayıt')}' : 'en yeniden eskiye'), id: 'yanlis-liste', mark: 'Bekleyen yanlışlar', keep: true);
    s.blks.add(TableBlk(
      [
        for (final e in pend)
          () => tableRow(k, [
            Cell(6, k.box(s: 11, c: hue.ink)),
            Cell(13, k.t(dm(e.date), size: 10, c: ink2)),
            Cell(48, _subName(k, esc(x.f.itemLabel(e)), hx(e.color.toARGB32() & 0xFFFFFF), size: 10.6)),
            Cell(20, k.t(e.isExam ? 'deneme' : e.subtitle, size: 10, c: ink2, max: 1)),
            Cell(11, k.t('${e.wrong}', size: 10.4), align: 2),
            Cell(9, k.t('${e.blank}', size: 10.4), align: 2),
            Cell(12, k.t('${e.left}', size: 10.4, c: badInk), align: 2),
          ], line: e != pend.last),
      ],
      (rows, cont, h) => tableFrame(k, hue, [th(k, 6, ''), th(k, 13, 'Gün'), th(k, 48, 'Konu'), th(k, 20, 'Ders'), th(k, 11, 'Yanlış', align: 2), th(k, 9, 'Boş', align: 2), th(k, 12, 'Kalan', align: 2)], rows, h: h),
      gap: .5,
    ));
  }
  return s;
}

// ---------------------------------------------------------------------------
// 7 · Denemeler
// ---------------------------------------------------------------------------

NetTarget? _target(Ctx x) {
  final g = x.f.s.settings.goal;
  if (g == null || YksData.instance == null) return null;
  try {
    return netsForRank(g.type, g.rank);
  } catch (_) {
    return null;
  }
}

Sec? secExams(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st;
  if (r.exams.isEmpty) return null;
  final hue = secHues['deneme']!;
  final s = Sec(no, 'deneme', 'Denemeler', 'Denemeler', hue, 'clipboard-list', lead: st.examsLead(), prompts: const ['Son denemede zamanım nerede gitti?', 'Bir sonraki denemede tek hedefim', 'Denemede sakin kalmak için ne yapacağım?', 'Hangi bölümden başlayacağım, neden?']);
  final tg = _target(x);
  for (final kind in const ['TYT', 'AYT']) {
    final e = f.exams(kind);
    if (e.isEmpty) continue;
    final target = tg == null ? null : (kind == 'TYT' ? tg.tyt : tg.ayt);
    final shown = e.length > 20 ? e.sublist(e.length - 20) : e;
    final secs = [for (final z in sectionsFor(kind, f.s.settings.field)) if (e.any((m) => m.scores[z.key] != null)) z];
    if (e.length >= 2) {
      s.add((h) => k.headCard(
        '$kind netlerin',
        k.col([
          k.grow(h, 9 * gu, lineChart(
            k,
            hue,
            v: [for (final m in shown) m.net],
            labels: [for (final m in shown) '${m.date.day} ${trMonthsShort[m.date.month - 1]}'],
            fmt: fmtNet,
            lo: 0,
            hi: kind == 'TYT' ? 120 : 80,
            target: target,
            targetLabel: target == null ? null : 'hedef\n${fmtNet((target * 4).round() / 4)}',
            labelAll: shown.length <= 8,
          )),
          k.gap(6),
          remark(k, st.examComment(e, kind), c: hue.ink),
        ], h: h == null ? null : double.infinity),
        color: hue.ink, icon: 'chart-line', sub: nb('${e.length} deneme'), h: h,
      ), id: 'deneme-$kind', mark: '$kind netleri', grow: 3, breakBefore: kind == 'AYT' && f.exams('TYT').isNotEmpty);

      if (secs.length >= 2) {
        final a = e.firstWhere((m) => m.scores.isNotEmpty), b = e.last;
        final mxN = secs.fold(1.0, (v, z) => math.max(v, z.count.toDouble()));
        s.add((h) => tableFrame(
          k,
          hue,
          [th(k, 25, 'Bölüm'), th(k, 11, 'İlk', align: 2), th(k, 11, 'Son', align: 2), th(k, 14, 'Fark', align: 2), th(k, 52, target == null ? 'İlk denemeden son denemeye' : 'İlkten sona (dik çizgi hedefin)', align: 1)],
          [
            for (final z in secs)
              () {
                final sa = a.scores[z.key], sb = b.scores[z.key];
                final d = sa == null || sb == null ? null : sb.net - sa.net;
                final t = tg?.sections.where((n) => (n.exam == 'TYT') == (kind == 'TYT') && n.key == z.key).firstOrNull?.net;
                return tableRow(k, [
                  Cell(25, k.t(z.name, size: 11)),
                  Cell(11, k.t(sa == null ? '–' : fmtNet(sa.net), size: 10.8, c: ink2), align: 2),
                  Cell(11, k.t(sb == null ? '–' : fmtNet(sb.net), size: 11.2), align: 2),
                  Cell(14, d == null ? k.t('–', size: 10) : k.pill('${d > 0 ? '+' : ''}${fmtNet(d)}', bg: d > 0 ? goodPale : (d < 0 ? badPale : hx(0xEDF1F7)), c: d > 0 ? goodInk : (d < 0 ? badInk : ink2), size: 9.6), align: 2),
                  Cell(52, pw.Padding(padding: const pw.EdgeInsets.only(left: 10), child: sa == null || sb == null ? pw.SizedBox() : dumbbell(k, hue, a: math.max(0, sa.net), b: math.max(0, sb.net), target: t, mx: mxN))),
                ], h: 1.75 * gu, line: z != secs.last);
              }(),
          ],
          h: h,
        ));
      }
    }
    // sonuç tablosu
    final list = e.reversed.take(12).toList();
    s.blks.add(TableBlk(
      [
        for (final m in list)
          () => tableRow(k, [
            Cell(13, k.t(dm(m.date), size: 10, c: ink2)),
            Cell(34, k.t(m.name.trim().isEmpty ? '$kind denemesi' : esc(m.name.trim()), size: 10.4, max: 1)),
            for (final z in secs) Cell(13, k.t(m.scores[z.key] == null ? '–' : fmtNet(m.scores[z.key]!.net), size: 10.2), align: 2),
            Cell(14, k.h(fmtNet(m.net), size: 15, c: hue.ink), align: 2),
          ], line: m != list.last),
      ],
      (rows, cont, h) => tableFrame(k, hue, [th(k, 13, 'Gün'), th(k, 34, '$kind denemesi'), for (final z in secs) th(k, 13, _secShort(z.name), align: 2), th(k, 14, 'Net', align: 2)], rows, h: h),
      minRows: 2,
      id: e.length < 2 ? 'deneme-$kind' : null,
      mark: e.length < 2 ? '$kind denemesi' : null,
    ));
    if (e.length == 1) s.add((h) => remark(k, st.examComment(e, kind), c: hue.ink, size: 11), gap: .5);

    // Sıradaki deneme: küçük hedefler ve doldurulacak kutular
    final nn = f.nextNets(kind, {
      if (tg != null)
        for (final n in tg.sections)
          if ((n.exam == 'TYT') == (kind == 'TYT')) n.key: n.net,
    });
    if (nn.length >= 2) {
      pw.Widget blank(double w) => Draw(k, (p) => p.rect(.5, .5, p.w - 1, p.h - 1, fill: white, stroke: hue.soft, sw: .9, r: 3, dash: const [3, 2]), w: w, h: 14);
      s.add((h) => k.card(
        k.col([
          pw.Row(children: [
            k.ico('crosshair', size: 15, c: hue.ink, sw: 2.1),
            pw.SizedBox(width: 6),
            k.h('Sıradaki $kind denemen', size: 18, c: hue.ink),
            pw.SizedBox(width: 10),
            pw.Expanded(child: k.t('tarih ……………   süre ……………   zorluk ……………', size: 9.8, c: ink2, align: 2, max: 1)),
          ]),
          k.gap(5),
          for (final n in nn)
            pw.SizedBox(
              height: k.rowH,
              child: pw.Row(children: [
                pw.Expanded(flex: 26, child: k.t(n.name, size: 10.8, max: 1)),
                pw.Expanded(flex: 17, child: k.t('son ${nb(fmtNet(n.last))}', size: 10.2, c: ink2)),
                pw.Expanded(flex: 24, child: pw.Align(alignment: pw.Alignment.centerLeft, child: k.pill(n.goal > n.last ? 'hedefin ${fmtNet(n.goal)}' : 'koru: ${fmtNet(n.goal)}', bg: hue.pale, c: hue.ink, size: 10))),
                pw.Expanded(flex: 20, child: pw.Row(children: [k.t('çıkan', size: 9.6, c: ink2), pw.SizedBox(width: 5), blank(38)])),
                pw.Expanded(flex: 36, child: pw.Row(children: [k.t('ders', size: 9.6, c: ink2), pw.SizedBox(width: 5), pw.Expanded(child: Draw(k, (p) => p.line(0, 11, p.w, 11, hx(0xC7D1E0), sw: .8, dash: const [.1, 3]), h: 13))])),
              ]),
            ),
        ]),
        h: h,
        line: hue.soft,
        fill: hx(0xFFFCF4),
        tape: mix(hue.fill, white, .62),
        pad: const pw.EdgeInsets.fromLTRB(12, 12, 12, 7),
      ), id: 'deneme-$kind-sira', mark: 'Sıradaki $kind denemen');
    }
  }

  // Denemelerde kaçan konular
  final miss = <String, int>{};
  for (final m in r.exams) {
    m.missed.forEach((t, n) => miss[t] = (miss[t] ?? 0) + n);
  }
  final ml = miss.entries.where((e) => e.value > 0 && f.s.curriculum.topicById[e.key] != null).toList()..sort((a, b) => b.value.compareTo(a.value));
  if (ml.isNotEmpty) {
    final top = ml.take(10).toList();
    final mx = top.first.value;
    s.add((h) => k.headCard(
      'Denemelerde en çok kaçanlar',
      k.col([
        for (var i = 0; i < top.length; i += 2)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(children: [
              for (var j = i; j < i + 2; j++) ...[
                if (j > i) pw.SizedBox(width: gu),
                pw.Expanded(
                  child: j >= top.length
                      ? pw.SizedBox()
                      : () {
                          final t = f.s.curriculum.topicById[top[j].key]!;
                          return pw.Row(children: [
                            pw.Expanded(flex: 62, child: _subName(k, esc(t.name), subjectColor(t.subject), size: 10.4)),
                            pw.SizedBox(width: 6),
                            pw.Expanded(flex: 26, child: Draw(k, (p) => p.corners(0, 0, math.max(3, p.w * top[j].value / mx), p.h, 0, 2.5, 2.5, 0, hue.fill), h: 7)),
                            pw.SizedBox(width: 6),
                            pw.SizedBox(width: 34, child: k.t(nb('${top[j].value} soru'), size: 9.8, c: ink2)),
                          ]);
                        }(),
                ),
              ],
            ]),
          ),
      ]),
      color: hue.ink, icon: 'crosshair', sub: 'bütün denemelerin toplamı', h: h,
    ), id: 'deneme-kacan', mark: 'Denemelerde kaçan konular');
  }
  return s;
}

String _secShort(String n) => switch (n) {
  'Sosyal Bilimler' => 'Sosyal',
  'Temel Matematik' => 'Mat.',
  'Matematik' => 'Mat.',
  'Fen Bilimleri' => 'Fen',
  'Türk Dili ve Edebiyatı' => 'Edb.',
  'Felsefe Grubu' => 'Fel.',
  'Din Kültürü' => 'Din',
  _ => n.length > 9 ? '${n.substring(0, 7)}.' : n,
};

// ---------------------------------------------------------------------------
// 8 · Hedef
// ---------------------------------------------------------------------------

/// Tahmini sırayı gereğinden kesin göstermemek için yuvarlar.
String _est(num n) {
  final v = n.round();
  final q = v >= 100000 ? 1000 : (v >= 10000 ? 100 : 10);
  return nb('~${fmtInt((v / q).round() * q)}');
}

Sec? secGoal(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st, cfg = x.f.s.settings;
  if (r.daysToExam <= 0) return null;
  final hue = secHues['hedef']!;
  final s = Sec(no, 'hedef', 'Hedef', 'Hedef', hue, 'flag', lead: st.goalLead(), prompts: const ['Bu hedefi neden istiyorum?', 'Hedefime giderken vazgeçeceğim bir şey', 'Yorulduğumda okuyacağım cümle']);

  // Yolun haftaları
  final past = <int>[
    for (final w in r.weeks) w.a.minutes <= 0 ? 0 : (w.a.minutes >= f.weekTarget ? 4 : (w.a.minutes >= f.weekTarget * .66 ? 3 : (w.a.minutes >= f.weekTarget * .33 ? 2 : 1))),
  ];
  final shown = past.length > 60 ? past.sublist(past.length - 60) : past;
  final left = (r.daysToExam / 7).ceil();
  if (left <= 130) {
    s.add((h) => k.headCard(
      'Yolun haftaları',
      k.col([
        weekRoad(k, hue, shown, left),
        k.gap(7),
        pw.Row(children: [
          Draw(k, (p) => p.rect(.3, .3, 12.4, 12.4, stroke: ink, sw: 1.3, r: 3.4), w: 13, h: 13),
          pw.SizedBox(width: 5),
          k.t('bu hafta', size: 9.8, c: ink2),
          pw.SizedBox(width: 12),
          for (final c in heatSteps(hue).skip(1)) ...[Draw(k, (p) => p.rect(0, 0, 11, 11, fill: c, r: 2.6), w: 11, h: 11), pw.SizedBox(width: 2)],
          pw.SizedBox(width: 3),
          k.t('koyulaştıkça hedefe yakın hafta', size: 9.8, c: ink2),
          pw.SizedBox(width: 12),
          Draw(k, (p) => p.rect(.5, .5, 10, 10, fill: white, stroke: hx(0xC7D1E0), sw: .8, r: 2.6), w: 11, h: 11),
          pw.SizedBox(width: 5),
          pw.Expanded(child: k.t('boş kare: önündeki ${nb('$left hafta')}', size: 9.8, c: ink2)),
        ]),
      ]),
      color: hue.ink, icon: 'route', sub: 'her kare bir hafta, sondaki bayrak YKS', h: h,
    ), id: 'hedef-yol', mark: 'Yolun haftaları');
  }

  // Hedef ve tahmin
  final g = cfg.goal;
  final tg = _target(x);
  SimResult? sim;
  try {
    sim = simulate(f.s, now: f.now, draws: 600);
  } catch (_) {
    sim = null;
  }
  if (g != null || sim != null) {
    final prof = sim?.profile;
    pw.Widget goalCard(double? h) => k.headCard(
      'Hedefin',
      k.col([
        if (g != null) ...[
          k.h(esc(g.program), size: 20, c: hue.ink, max: 2),
          k.t('${g.type} başarı sırası yaklaşık ==${nb(fmtInt(g.rank))}==', size: 11),
        ] else
          k.t('Uygulamada hedef program seçmemişsin. Hedef seçince netlerin burada hedefle karşılaştırılır.', size: 11),
        if (tg != null && prof != null && prof.nets.isNotEmpty) ...[
          k.gap(7),
          for (final (n, now, t, mx) in [('TYT', prof.tyt, tg.tyt, 120.0), ('AYT', prof.ayt, tg.ayt, 80.0)])
            if (now > 0)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: k.col([
                  pw.Row(children: [
                    pw.Expanded(child: k.t('$n  **${nb('${d1(now)} net')}**', size: 10.8)),
                    k.t(t > now ? 'hedef ${nb(d1(t))}, kalan ${nb(d1(t - now))}' : 'hedefi ${nb(d1(t))} geçmişsin', size: 10, c: ink2),
                  ]),
                  k.gap(3),
                  k.meter(now / mx, hue.fill, mark: t / mx, h: 8),
                ]),
              ),
          k.t('dolu kısım şimdiki netin, dik çizgi hedef netin', size: 9, c: ink2),
        ] else if (tg != null) ...[
          k.gap(5),
          k.t('Bu sıra için yaklaşık ==${d1(tg.tyt)} TYT== ve ==${d1(tg.ayt)} AYT== neti gerekiyor.', size: 11),
        ],
      ]),
      color: hue.ink, icon: 'graduation-cap', h: h,
    );
    pw.Widget simCard(double? h) => k.headCard(
      'Bugün sınav olsa?',
      k.col([
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          k.h(_est(sim!.a.range.mid), size: 32, c: hue.ink, lh: .98),
          pw.SizedBox(width: 6),
          pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: k.t('tahmini ${sim.type} sıran', size: 10.4, c: ink2))),
        ]),
        k.gap(3),
        k.t('İyi bir günde ==${_est(sim.a.range.best)}==, kötü bir günde ${_est(sim.a.range.worst)}.', size: 11),
        k.gap(4),
        k.t('Bu bir tahmindir: son denemelerinin netleri, netlerindeki dalgalanma ve YÖK Atlas 2024–2025 yerleşme verisiyle hesaplandı.${sim.obpAssumed ? ' OBP girilmediği için ortanca değer kullanıldı.' : ''}', size: 9.6, c: ink2, lh: 1.28),
      ]),
      color: hue.ink, icon: 'compass', sub: 'tahmin', h: h,
    );
    s.add((h) => sim == null ? goalCard(h) : k.cols([goalCard(h), simCard(h)], h: h), id: 'hedef-sira', mark: 'Hedef ve tahmini sıra');
  }

  // Haftalık ihtiyaç ve tempo
  final bd = f.budget;
  if (bd != null && bd.subjects.isNotEmpty) {
    final list = [...bd.subjects]..sort((a, b) => (f.needMin(b) - b.recentWeekH).compareTo(f.needMin(a) - a.recentWeekH));
    final mx = list.fold(1.0, (a, e) => math.max(a, math.max(f.needMax(e), e.recentWeekH))) * 1.02;
    s.add((h) => k.title('Hangi derse haftada kaç saat?', c: hue.ink, icon: 'scale', right: 'en geride kalan en üstte'), keep: true, id: 'hedef-tempo', mark: 'Haftalık ihtiyaç ve tempo');
    s.blks.add(TableBlk(
      [
        for (final e in list)
          () {
            final lo = f.needMin(e), hi = f.needMax(e), p = e.recentWeekH;
            final low = p < lo, high = p > hi * 1.3;
            return tableRow(k, [
              Cell(30, _subName(k, e.subject.fullName, subjectColor(e.subject), size: 10.6)),
              Cell(16, k.t(p <= 0 ? 'kayıt yok' : nb('${d1(p)} sa'), size: 10.4, c: p <= 0 ? ink2 : ink), align: 2),
              Cell(18, k.t(nb(fmtRange(lo, hi)), size: 10.4, c: ink2), align: 2),
              Cell(44, pw.Padding(padding: const pw.EdgeInsets.only(left: 9), child: needTrack(k, hue, lo: lo, hi: hi, pace: p, mx: mx))),
              Cell(17, pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                k.ico(low ? 'arrow-up' : (high ? 'arrow-down' : 'check'), size: 11, c: low ? badInk : (high ? warnInk : goodInk), sw: 2.6),
                pw.SizedBox(width: 3),
                k.t(low ? 'artır' : (high ? 'azalt' : 'yerinde'), size: 10.2, c: low ? badInk : (high ? warnInk : goodInk)),
              ]), align: 2),
            ], line: e != list.last);
          },
      ],
      (rows, cont, h) => tableFrame(k, hue, [th(k, 30, 'Ders'), th(k, 16, 'Şimdiki', align: 2), th(k, 18, 'Önerilen', align: 2), th(k, 44, 'Açık şerit önerilen, nokta sen', align: 1), th(k, 17, 'Yorum', align: 2)], rows, h: h),
      gap: .5,
    ));
    s.add((h) => k.t('Öneri bir tahmindir: kalan gün × ayarındaki ${dur(cfg.minMinutes)} – ${dur(cfg.maxMinutes)} günlük süre, konuların YKS\'deki ağırlığına ve senin ihtiyacına göre bölünür. Şimdiki: son 4 haftanın haftalık ortalaması.', size: 9, c: ink2, lh: 1.25), gap: .5);
  }

  // Küçük artışın büyük etkisi (yer varsa)
  final wl = r.daysToExam / 7;
  s.filler((h) => k.card(
    pw.Row(children: [
      k.dotIcon('rocket', d: 34, bg: hue.ink),
      pw.SizedBox(width: 11),
      pw.Expanded(child: k.t('Haftaya yalnız ==1 saat== eklersen sınava kadar ${nb('${fmtInt(wl.floor())} saat')} daha çalışmış olursun. Bu, saatte 40 sorudan yaklaşık ==${nb('${fmtInt(wl.floor() * 40)} soru')}== eder.', size: 12)),
    ]),
    h: h,
    fill: hx(0xFFF8E3),
    line: hx(0xF0D48A),
  ));
  return s;
}

// ---------------------------------------------------------------------------
// 9 · Plan
// ---------------------------------------------------------------------------

Sec? secPlan(Ctx x, String no) {
  final k = x.k, f = x.f, s0 = x.f.s;
  final days = f.draft();
  if (days.isEmpty) return null;
  final hue = secHues['plan']!;
  final s = Sec(no, 'plan', '7 günlük taslak', 'Plan', hue, 'calendar-check', lead: 'Zayıf konularından, bekleyen yanlışlarından ve geride kalan derslerinden çıktı. Uymayanı çiz, kendi işini yaz.', prompts: const ['Bu hafta bittiğinde neyle gurur duyacağım?', 'Bu haftanın en büyük engeli ve çözümü']);

  final plan = f.weekPlan;
  if (plan != null && plan.goals.isNotEmpty) {
    s.add((h) => k.headCard(
      'Uygulamadaki bu haftanın hedefleri',
      k.col([
        for (final g in plan.goals.take(8))
          () {
            final gs = s0.goalStatus(plan, g);
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Row(children: [
                k.ico(gs.done ? 'square-check' : 'square', size: 13, c: gs.done ? goodInk : ink2),
                pw.SizedBox(width: 6),
                pw.Expanded(flex: 46, child: k.t(esc(g.title), size: 10.8, max: 1)),
                pw.Expanded(flex: 22, child: k.meter(gs.value, hue.fill, h: 6)),
                pw.SizedBox(width: 8),
                pw.Expanded(flex: 32, child: k.t(esc(gs.label.replaceAll('•', '·')), size: 9.8, c: ink2, max: 1)),
              ]),
            );
          }(),
      ]),
      color: hue.ink, icon: 'goal', h: h,
    ));
  }

  pw.Widget dayCard(DraftDay d, double? h) {
    final ts = d.tasks.take(k.dense == 0 ? 4 : 3).toList();
    return k.headCard(
      trWeekdays[d.date.weekday - 1],
      k.col([
        for (final t in ts)
          pw.Padding(
            padding: pw.EdgeInsets.only(bottom: k.dense == 0 ? 4.5 : 3.5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Padding(padding: const pw.EdgeInsets.only(top: 1.5), child: k.box(s: 11, c: hue.ink)),
                pw.SizedBox(width: 6),
                pw.Expanded(child: k.col([
                  k.t(esc(t.title), size: 10.8, lh: 1.16, max: 1),
                  k.t(esc(t.detail), size: 9.4, c: ink2, lh: 1.2, max: 1),
                ])),
                pw.SizedBox(width: 6),
                k.t(nb('${t.minutes} dk'), size: 9.6, c: ink2),
              ],
            ),
          ),
        if (ts.length < 4 && k.dense == 0)
          Draw(k, (p) {
            p
              ..rect(.5, 2, 10, 10, fill: white, stroke: hx(0xB8C6A4), sw: .8, r: 2)
              ..line(17, 12, p.w - 2, 12, hx(0xC9D3BB), sw: .8, dash: const [.1, 3]);
          }, h: 15),
      ]),
      color: hue.ink,
      sub: '${dLong(d.date)}  ·  ${dur(ts.fold(0, (a, t) => a + t.minutes))}',
      h: h,
      pad: const pw.EdgeInsets.fromLTRB(10, 8, 9, 4),
    );
  }

  pw.Widget promise(double? h) => k.card(
    k.col([
      pw.Row(children: [
        Draw(k, (p) => hawkFace(p, 0, 0, 30), w: 30, h: 30),
        pw.SizedBox(width: 8),
        pw.Expanded(child: k.h('Kendine söz', size: 19, c: hue.ink)),
      ]),
      k.gap(4),
      k.t('Bu hafta bozmayacağım tek kural:', size: 11),
      Draw(k, (p) {
        for (var y = 18.0; y < 46; y += 19) {
          p.line(0, y, p.w, y, hx(0xC9D3BB), sw: .8, dash: const [.1, 3]);
        }
      }, h: 42),
      k.t('İmza', size: 9.6, c: ink2),
    ]),
    h: h,
    fill: hx(0xF6FAEA),
    line: hue.soft,
    tape: hx(0xCFE6A8),
    pad: const pw.EdgeInsets.fromLTRB(12, 14, 12, 8),
  );
  for (var i = 0; i < 8; i += 2) {
    s.add((h) => k.cols([dayCard(days[i], h), i + 1 < 7 ? dayCard(days[i + 1], h) : promise(h)], h: h), id: i == 0 ? 'plan-gunler' : null);
  }
  return s;
}

// ---------------------------------------------------------------------------
// 10 · Gelişim
// ---------------------------------------------------------------------------

const _rankIcons = ['sprout', 'trending-up', 'shield', 'zap', 'sparkles', 'mountain', 'crown'];
String _badgeIcon(String id) => switch (id) {
  'ilk-adim' => 'footprints',
  'maraton' => 'activity',
  'ultra' => 'rocket',
  'soru-gunu' => 'cloud-lightning',
  'erken-kus' => 'sunrise',
  'keskin' => 'crosshair',
  'cok-yonlu' => 'puzzle',
  'saat-10' || 'saat-50' => 'clock',
  'saat-100' || 'saat-250' => 'timer',
  'konu-10' => 'sprout',
  'konu-50' => 'layers',
  'konu-100' => 'tree-deciduous',
  'soru-100' || 'soru-1000' => 'pencil',
  'soru-5000' => 'book-open',
  _ when id.startsWith('saat') => 'hourglass',
  _ when id.startsWith('soru') => 'library',
  _ when id.startsWith('seri') => 'flame',
  _ when id.startsWith('hedef') => 'target',
  _ when id.startsWith('kontrol') => 'list-checks',
  _ when id.startsWith('seviye') => 'medal',
  _ => 'clipboard-check',
};

final _tiers = [hx(0xB87345), hx(0x7C8CA3), hx(0xC99310), hx(0x1E9DB5)];

Sec? secGrowth(Ctx x, String no) {
  final k = x.k, st = x.st, g = x.f.game;
  final hue = secHues['gelisim']!;
  final s = Sec(no, 'gelisim', 'Gelişim', 'Gelişim', hue, 'trophy', lead: st.growthLead(), prompts: const ['Sıradaki rozet için ne yapacağım?', 'Geçen aydan bu yana neyi daha iyi yapıyorum?']);
  final cur = ranks.indexOf(g.rank), nr = nextRank(g.level);

  s.add((h) => k.headCard(
    'Seviye ${g.level}',
    k.col([
      pw.Row(children: [
        Draw(k, (p) {
          final c = hx(g.rank.color.toARGB32() & 0xFFFFFF);
          p
            ..svg('M12 1.5L21 6.2V17.8L12 22.5L3 17.8V6.2Z', 0, 0, 62, fill: inkOf(c, min: 4), stroke: mix(c, white, .45), sw: 1.4)
            ..text('${g.level}', 31, 42, size: 32, color: white, script: true, align: 1);
        }, w: 62, h: 62),
        pw.SizedBox(width: 13),
        pw.Expanded(
          child: k.col([
            pw.Row(children: [
              pw.Expanded(child: k.t('${nb('${fmtInt(g.intoLevel)} / ${fmtInt(g.levelSpan)} XP')} ile seviye ${nEk(g.level + 1, Ek.e)} ilerliyorsun', size: 11.4)),
              k.t(nb('toplam ${fmtInt(g.xp)} XP'), size: 10.2, c: ink2),
            ]),
            k.gap(4),
            k.meter(g.levelPct, hue.fill, h: 11),
            k.gap(5),
            k.t(nr == null ? 'En üst rütbedesin.' : 'Sonraki rütbe **${nr.name}**: seviye ${nr.from}. Kalan ${nb('${fmtInt(math.max(0, xpForLevel(nr.from) - g.xp))} XP')}.', size: 10.6, c: ink2),
          ]),
        ),
      ]),
      k.gap(9),
      // rütbe yolu
      Draw(k, (p) {
        final n = ranks.length;
        double cx(int i) => p.w / n * (i + .5);
        p
          ..line(cx(0), 13, cx(n - 1), 13, hair, sw: 3)
          ..line(cx(0), 13, cx(cur), 13, hue.fill, sw: 3);
        for (var i = 0; i < n; i++) {
          final on = i <= cur;
          p
            ..circle(cx(i), 13, 12.5, fill: white)
            ..circle(cx(i), 13, 11, fill: on ? (i == cur ? hue.ink : hue.fill) : hx(0xE6EBF3))
            ..icon(_rankIcons[i], cx(i) - 6.5, 6.5, 13, color: on ? white : faint, sw: 2.2)
            ..text(ranks[i].name, cx(i), 36, size: 9.4, color: i == cur ? ink : ink2, align: 1, bold: i == cur)
            ..text('seviye ${ranks[i].from}', cx(i), 47, size: 8.4, color: faint, align: 1);
        }
      }, h: 49),
    ]),
    color: hue.ink, icon: 'star', sub: 'XP yalnız kayıtlarından gelir: dakika, soru, doğru, seri, kontrol', h: h,
  ), id: 'gelisim-seviye', mark: 'Seviye ve rütbe');

  final earned = [for (final b in gameBadges) if (g.earned[b.id] != null) b]..sort((a, b) => g.earned[b.id]!.compareTo(g.earned[a.id]!));
  if (earned.isNotEmpty) {
    final shown = earned.take(12).toList();
    s.add((h) => k.title('Kazandığın rozetler', c: hue.ink, icon: 'award', right: earned.length > shown.length ? 'en yeni ${shown.length}; toplam ${nb('${earned.length} / ${gameBadges.length}')}' : nb('${earned.length} / ${gameBadges.length} rozet')), keep: true, id: 'gelisim-rozet', mark: 'Rozetler');
    for (var i = 0; i < shown.length; i += 6) {
      s.add((h) => pw.Row(
        children: [
          for (var j = i; j < i + 6; j++)
            pw.Expanded(child: j >= shown.length ? pw.SizedBox() : _badge(k, shown[j], g.earned[shown[j].id]!, j)),
        ],
      ), gap: i == 0 ? .5 : .25);
    }
  }

  final locked = [for (final b in gameBadges) if (g.earned[b.id] == null && b.goal > 1) b]..sort((a, b) => ((g.progress[b.id] ?? 0) / b.goal).compareTo((g.progress[a.id] ?? 0) / a.goal));
  final next = locked.take(6).toList();
  String val(num v) => v >= 1000 ? fmtInt(v.floor()) : d1(v.toDouble());
  pw.Widget nextCard(double? h) => k.headCard(
    'Sıradaki rozetler',
    k.col([
      for (final b in next)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Row(children: [
            k.dotIcon(_badgeIcon(b.id), d: 22, bg: hx(0xE6EBF3), c: ink2),
            pw.SizedBox(width: 8),
            pw.Expanded(child: k.col([
              pw.Row(children: [pw.Expanded(child: k.t(b.name, size: 10.8, lh: 1.2)), k.t(nb('${val(math.min(g.progress[b.id] ?? 0, b.goal))} / ${fmtInt(b.goal)}'), size: 9.8, c: ink2)]),
              k.gap(2),
              k.meter((g.progress[b.id] ?? 0) / b.goal, hue.fill, h: 5.5),
            ])),
          ]),
        ),
    ]),
    color: hue.ink, icon: 'medal', h: h,
  );
  pw.Widget mileCard(double? h) => k.headCard(
    'Kilometre taşları',
    k.col([
      for (final m in g.milestones.take(4))
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: k.col([
            pw.Row(children: [
              pw.Expanded(child: k.t('${m.name}: ${nb('${fmtInt(m.goal.round())} ${m.unit}')}', size: 10.8, lh: 1.2)),
              k.t(fmtInt(m.value.floor()), size: 10.2, c: ink2),
            ]),
            k.gap(2),
            k.meter(m.pct, hue.fill, h: 5.5),
            k.gap(1.5),
            k.t(m.eta == null ? 'kalan ${nb('${fmtInt(m.left.ceil())} ${m.unit}')}' : 'bu tempoyla yaklaşık ${dmy(m.eta!)}', size: 9.2, c: ink2),
          ]),
        ),
    ]),
    color: hue.ink, icon: 'mountain', h: h,
  );
  s.add((h) => next.isEmpty ? mileCard(h) : k.cols([nextCard(h), mileCard(h)], h: h), id: 'gelisim-sira', mark: 'Sıradaki rozetler ve kilometre taşları');
  return s;
}

/// Çıkartma gibi rozet.
pw.Widget _badge(Kit k, GameBadge b, DateTime at, int i) => Draw(k, (p) {
  final c = _tiers[b.tier];
  final cx = p.w / 2, r = 21.0;
  final tilt = (Rnd(i * 17 + b.id.length).next() - .5) * 12;
  p.rotated(cx, 25, tilt, () {
    p
      ..alpha(.14, () => p.circle(cx + 1, 27, r + 1.5, fill: hx(0x1E3357)))
      ..circle(cx, 25, r + 1.5, fill: white)
      ..circle(cx, 25, r - 1, fill: c)
      ..circle(cx, 25, r - 4, stroke: mix(c, white, .6), sw: .9)
      ..icon(_badgeIcon(b.id), cx - 10, 15, 20, color: white, sw: 1.9);
  });
  p
    ..text(b.name, cx, 60, size: 9.8, color: ink, align: 1)
    ..text('${tierNames[b.tier].toLowerCase()} · ${fmtDateShort(at)}', cx, 71, size: 8.4, color: ink2, align: 1);
}, h: 5.25 * gu);

// ---------------------------------------------------------------------------
// 11 · Ek
// ---------------------------------------------------------------------------

Sec? secAppendix(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, cfg = x.f.s.settings;
  final hue = secHues['ek']!;
  final s = Sec(no, 'ek', 'Ham tablolar', 'Tablolar', hue, 'table', lead: 'Yorumsuz sayılar: bir şeyi kontrol etmek istediğinde buraya bak.', prompts: const ['Bu tablolarda gözüme çarpan', 'Kontrol etmek istediğim sayı', 'Düzeltmem gereken kayıt', 'Gelecek ay bu tabloda görmek istediğim']);
  const rh = 1.25 * gu;

  List<Cell> agg(LifeAgg a, String days, pw.Widget goal) => [
    Cell(14, k.t(dur(a.minutes), size: 10), align: 2),
    Cell(11, k.t(days, size: 10), align: 2),
    Cell(12, k.t(a.questions == 0 ? '–' : fmtInt(a.questions), size: 10), align: 2),
    Cell(12, k.t(a.gq == 0 ? '–' : fmtInt(a.gc), size: 10), align: 2),
    Cell(12, k.t(a.gq == 0 ? '–' : fmtInt(a.gw), size: 10), align: 2),
    Cell(22, accCell(k, a, w: 30), align: 2),
    Cell(12, goal, align: 2),
  ];
  List<Cell> heads(String first) => [th(k, 34, first), th(k, 14, 'Süre', align: 2), th(k, 11, 'Gün', align: 2), th(k, 12, 'Soru', align: 2), th(k, 12, 'Doğru', align: 2), th(k, 12, 'Yanlış', align: 2), th(k, 22, 'Doğruluk', align: 2), th(k, 12, 'Hedef', align: 2)];
  pw.Widget goalCell(num ratio) => ratio >= 1 ? k.ico('check', size: 11, c: goodInk, sw: 2.8) : k.t(pct(ratio.toDouble()), size: 9.8, c: ink2);

  // Aylar (uzun geçmişte)
  final months = <DateTime, (LifeAgg, int, int)>{};
  for (var d = r.first!; !d.isAfter(f.t0); d = addDays(d, 1)) {
    final m = DateTime(d.year, d.month);
    final a = r.byDay[d];
    final (agg, act, tot) = months[m] ?? (LifeAgg(), 0, 0);
    if (a != null) agg.join(a);
    months[m] = (agg, act + (a != null && (a.minutes > 0 || a.questions > 0) ? 1 : 0), tot + 1);
  }
  final ws = r.weeks.reversed.toList();
  final longRun = ws.length > 18;
  if (longRun) {
    final ms = months.keys.toList().reversed.toList();
    s.add((h) => k.title('Ay ay', c: hue.ink, icon: 'calendar', right: 'en yeni üstte'), keep: true, id: 'ek-ay', mark: 'Ay ay tablo');
    s.blks.add(TableBlk(
      [
        for (final m in ms)
          () {
            final (a, act, tot) = months[m]!;
            return tableRow(k, [Cell(34, k.t('${trMonths[m.month - 1]} ${m.year}', size: 10)), ...agg(a, '$act / $tot', goalCell(a.minutes / math.max(1, f.target * tot)))], h: rh, line: m != ms.last);
          },
      ],
      (rows, cont, h) => tableFrame(k, hue, heads(cont ? 'Ay (devamı)' : 'Ay'), rows, h: h),
      gap: .5,
    ));
  }

  // Haftalar
  final wShown = longRun ? ws.take(14).toList() : ws;
  s.add((h) => k.title(longRun ? 'Son ${nb('${wShown.length} hafta')}' : 'Hafta hafta', c: hue.ink, icon: 'calendar-days', right: 'en yeni üstte'), keep: true, id: 'ek-hafta', mark: 'Hafta hafta tablo');
  s.blks.add(TableBlk(
    [
      for (final w in wShown)
        () => tableRow(k, [Cell(34, k.t('${dm(w.start)} – ${dm(addDays(w.start, 6))}', size: 10)), ...agg(w.a, '${w.activeDays} / 7', goalCell(w.a.minutes / math.max(1, f.weekTarget)))], h: rh, line: w != wShown.last),
    ],
    (rows, cont, h) => tableFrame(k, hue, heads(cont ? 'Hafta (devamı)' : 'Hafta'), rows, h: h),
    gap: .5,
  ));

  // Bütün konular: iki sütunlu dizin, ders ders
  if (r.topics.isNotEmpty) {
    final rows = <(bool, pw.Widget Function())>[];
    pw.Widget cell(String t, double w, {PdfColor? c}) => pw.SizedBox(width: w, child: k.t(t, size: 9.6, c: c ?? ink2, align: 2, max: 1));
    for (final e in f.subs) {
      if (e.topics.isEmpty) continue;
      final ts = [...e.topics]..sort((a, b) => b.a.minutes.compareTo(a.a.minutes));
      final c = subjectColor(e.subject);
      rows.add((true, () => pw.SizedBox(
        height: gu,
        child: pw.Row(children: [
          Draw(k, (p) => p.rect(0, 0, 8, 8, fill: c, r: 2.4), w: 8, h: 8),
          pw.SizedBox(width: 5),
          pw.Expanded(child: k.h(e.name, size: 13.5, c: inkOf(c), lh: 1, max: 1)),
          k.t(nb('${ts.length} konu'), size: 9, c: ink2),
        ]),
      )));
      for (final t in ts) {
        rows.add((false, () => pw.Container(
          height: gu,
          decoration: CardDeco(k, fillColor: const PdfColor(1, 1, 1, 0), r: 0, shadow: false, under: (p) => p.line(0, p.h - .2, p.w, p.h - .2, hair, sw: .45)),
          child: pw.Row(children: [
            pw.SizedBox(width: 12, child: t.status == TopicStatus.done ? k.ico('check', size: 8.5, c: goodInk, sw: 3) : (t.status == TopicStatus.studying ? Draw(k, (p) => p.circle(4, 4, 2.2, fill: warn), w: 8, h: 8) : pw.SizedBox())),
            pw.Expanded(child: k.t(esc(f.label(t)), size: 9.6, max: 1, lh: 1.1)),
            pw.SizedBox(width: 5),
            cell(hShort(t.a.minutes), 30, c: ink),
            cell(t.a.acc == null ? '–' : pct(t.a.acc!), 28, c: t.a.acc == null ? faint : (t.a.acc! >= .7 ? goodInk : (t.a.acc! >= .5 ? warnInk : badInk))),
            cell(t.last == null ? '–' : '${t.last!.day} ${trMonthsShort[t.last!.month - 1]}', 33),
          ]),
        )));
      }
    }
    s.add((h) => k.title('Bütün konular', c: hue.ink, icon: 'list', right: '${nb('${r.topics.length} konu')}; süre, doğruluk, son gün'), keep: true, id: 'ek-konu', mark: 'Bütün konular');
    s.blks.add(FlowBlk(
      rows,
      (cols, cont, h) => k.card(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cols.length; i++) ...[
              if (i > 0) pw.SizedBox(width: 18),
              pw.Expanded(child: k.col(cols[i])),
            ],
          ],
        ),
        h: h,
        line: hue.soft,
        pad: const pw.EdgeInsets.fromLTRB(11, 6, 11, 6),
      ),
      gap: .5,
    ));
    s.add((h) => pw.Row(children: [
      k.ico('check', size: 9.5, c: goodInk, sw: 3), pw.SizedBox(width: 4), k.t('uygulamada bitti işaretli', size: 9.2, c: ink2),
      pw.SizedBox(width: 14),
      Draw(k, (p) => p.circle(4, 4, 2.2, fill: warn), w: 8, h: 8), pw.SizedBox(width: 4), k.t('sürüyor', size: 9.2, c: ink2),
    ]), gap: .5);
  }

  // Son 30 gün: iki sütun
  final n = math.min(30, r.spanDays);
  final ds = [for (var i = 0; i < n; i++) addDays(f.t0, -i)];
  final half = (n / 2).ceil();
  pw.Widget dayTable(List<DateTime> d) => tableFrame(k, hue, [th(k, 30, 'Gün'), th(k, 24, 'Süre', align: 2), th(k, 14, 'Soru', align: 2), th(k, 16, 'D / Y', align: 2), th(k, 18, 'Doğruluk', align: 2)], [
    for (final q in d)
      () {
        final a = r.byDay[q];
        final none = a == null || (a.minutes <= 0 && a.questions <= 0);
        return tableRow(k, [
          Cell(30, k.t('${dm(q)}, ${trWeekdaysShort[q.weekday - 1]}', size: 9.8, c: none ? faint : ink)),
          Cell(24, k.t(none ? 'boş' : dur(a.minutes), size: 9.8, c: none ? faint : ink), align: 2),
          Cell(14, k.t(none || a.questions == 0 ? '–' : '${a.questions}', size: 9.8, c: none ? faint : ink), align: 2),
          Cell(16, k.t(none || a.gq == 0 ? '–' : '${a.gc} / ${a.gw}', size: 9.8, c: none ? faint : ink), align: 2),
          Cell(18, k.t(none || a.acc == null ? '–' : pct(a.acc!), size: 9.8, c: none ? faint : ink), align: 2),
        ], h: rh, line: q != d.last);
      }(),
  ]);
  s.add((h) => k.title('Son ${nb('$n gün')}', c: hue.ink, icon: 'calendar-check'), keep: true, id: 'ek-gun', mark: 'Son 30 gün');
  s.add((h) => n < 6 ? dayTable(ds) : k.cols([dayTable(ds.sublist(0, half)), dayTable(ds.sublist(half))]), gap: .5);

  // Nasıl hesaplandı
  s.add((h) => k.card(
    k.col([
      k.title('Sayılar nasıl hesaplandı?', c: hue.ink, icon: 'info', size: 17),
      k.gap(5),
      k.bullet('**Süre:** kronometreden ve elle girdiğin kayıtların toplamı. Gece yarısını geçen oturum, kaydedildiği güne yazılır.', size: 10.2, dot: hue.ink),
      k.bullet('**Doğruluk:** doğru ÷ sonucu girilen soru. Boşlar paydada vardır; sonucu girilmeyen sorular hesaba katılmaz.', size: 10.2, dot: hue.ink),
      k.bullet('**Net:** doğru − yanlış ÷ 4.  **Çalışılan gün:** en az bir kayıt olan gün.  **Hedef:** ayarlarındaki günlük süre (${dur(f.target)}).', size: 10.2, dot: hue.ink),
      k.bullet('**Hafta:** ${trWeekdays[cfg.planDay - 1].toLowerCase()} başlar. Ortalamalarda yalnız baştan sona geçen haftalar sayılır.', size: 10.2, dot: hue.ink),
      k.bullet('**Tahminler** (sıralama, haftalık ihtiyaç, varış tarihi) son tempona ve geçmiş YKS verisine dayanır; kesin sonuç değildir.', size: 10.2, dot: hue.ink, gap: 0),
    ]),
    h: h,
    line: hue.soft,
  ), id: 'ek-hesap', mark: 'Nasıl hesaplandı?');

  // Son sayfada yer kalırsa: yazdırıp doldurulan boş hafta.
  s.filler((h) => k.headCard(
    'Boş haftan',
    Draw(k, (p) {
      final cx = [0.0, p.w * .135, p.w * .60, p.w * .71, p.w * .83];
      const names = ['Gün', 'Ders ve konu', 'Soru', 'Süre', 'Yanlışa baktım'];
      for (final (i, n) in names.indexed) {
        p.text(n, cx[i] + (i == 0 ? 0 : 6), 9, size: 9.2, color: ink2);
      }
      final top = 15.0, rh = (p.h - top) / 7;
      for (var i = 0; i < 7; i++) {
        final y = top + rh * i, m = y + rh / 2;
        p
          ..line(0, y, p.w, y, hair, sw: .7)
          ..text(trWeekdays[(cfg.planDay - 1 + i) % 7], 0, m + 3.8, size: 11, color: ink)
          ..rect(cx[4] + 6, m - 5.5, 11, 11, stroke: hue.ink, sw: 1, r: 2.6);
      }
      for (var i = 1; i < 5; i++) {
        p.line(cx[i], 2, cx[i], p.h, hair, sw: .7);
      }
    }, h: h == null ? 15.0 + 7 * 1.75 * gu : h - 22 - 17),
    color: hue.ink, icon: 'calendar-days', sub: 'çoğalt, yazdır, doldur', h: h,
  ), id: 'ek-bos', mark: 'Boş hafta (doldurmalık)', grow: 7);
  return s;
}

// ---------------------------------------------------------------------------
// Kayıt yokken
// ---------------------------------------------------------------------------

Sec secEmpty(Ctx x) {
  final k = x.k;
  final hue = secHues['bakis']!;
  final s = Sec('', 'harita', 'Defterin boş', 'Başla', hue, 'sprout', prompts: const ['İlk haftanın hedefi']);
  s.add((h) => k.card(
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        Draw(k, (p) => hawkFace(p, 0, 0, 66), w: 66, h: 66),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: k.col([
            k.h(x.st.name.isEmpty ? 'Selam,' : 'Selam ${x.st.name},', size: 24, c: hue.ink),
            k.gap(4),
            k.t('Henüz çalışma kaydın yok; bu yüzden anlatacak bir hikâye de yok. Kronometreyi başlat ya da bir çalışma ekle. ==İlk haftadan sonra== bu defter dolmaya başlar.', size: 12, lh: 1.38),
          ]),
        ),
      ],
    ),
    h: h,
    line: hue.soft,
    pad: const pw.EdgeInsets.fromLTRB(14, 15, 16, 14),
    tape: hx(0xA9E2DA),
  ));
  s.add((h) => k.cols([
    for (final (icon, t, d) in const [
      ('timer', 'Süre tut', 'Koç sekmesinde kronometreyi başlat, ders ve konuyu seç.'),
      ('pencil', 'Soruyu yaz', 'Bitirince soru, doğru ve yanlış sayısını gir.'),
      ('repeat', 'Her gün dön', 'Az ama her gün: seri, en güçlü alışkanlıktır.'),
    ])
      k.card(k.col([k.dotIcon(icon, d: 26, bg: hue.ink), k.gap(6), k.h(t, size: 18, c: hue.ink), k.gap(2), k.t(d, size: 11)]), h: h, line: hue.soft),
  ], h: h));
  return s;
}
