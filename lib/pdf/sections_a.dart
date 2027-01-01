// Analiz PDF'i, ilk bölümler: Harita, Bir bakışta, Zaman, Soru.
import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../lifetime.dart';
import '../models.dart';
import '../util.dart';
import 'book.dart';
import 'charts.dart';
import 'cover.dart';
import 'facts.dart';
import 'kit.dart';
import 'story.dart';

/// Bölüm renkleri: sayfa kenarında gökkuşağı sırasıyla.
final secHues = <String, Hue>{
  'harita': Hue(hx(0x22304F), hx(0x5B7099)),
  'bakis': Hue(hx(0x0B7383), hx(0x1BA3B5)),
  'zaman': Hue(hx(0x1D5FC0), hx(0x4388EC)),
  'soru': Hue(hx(0x4549C6), hx(0x7074EC)),
  'ders': Hue(hx(0x743BBB), hx(0x9A66E0)),
  'konu': Hue(hx(0x9F2483), hx(0xCB52AE)),
  'yanlis': Hue(hx(0xBC2746), hx(0xE95A73)),
  'deneme': Hue(hx(0xB24718), hx(0xEE7E42)),
  'hedef': Hue(hx(0x8A5B00), hx(0xDDA02B)),
  'plan': Hue(hx(0x477210), hx(0x7FAF35)),
  'gelisim': Hue(hx(0x147343), hx(0x38B074)),
  'ek': Hue(hx(0x46556C), hx(0x8292AB)),
};

/// Doğru / yanlış / boş.
final cRight = good, cWrong = bad, cBlank = hx(0xB9C4D4);

class Ctx {
  Ctx(this.k, this.f, this.st, this.b);
  final Kit k;
  final Facts f;
  final Story st;
  final Book b;
  LifetimeReport get r => f.r;
}

// ---------------------------------------------------------------------------
// Ortak parçalar
// ---------------------------------------------------------------------------

/// Tablo hücresi: genişlik payı ve içerik.
class Cell {
  Cell(this.flex, this.w, {this.align = 0});
  final int flex, align;
  final pw.Widget w;
}

pw.Widget tableRow(Kit k, List<Cell> cells, {double? h, PdfColor? fill, bool line = true, String? link}) {
  final row = pw.Container(
    height: h ?? k.rowH,
    padding: const pw.EdgeInsets.symmetric(horizontal: 9),
    decoration: CardDeco(k, fillColor: fill ?? const PdfColor(1, 1, 1, 0), r: 0, shadow: false, under: !line ? null : (p) => p.line(8, p.h - .3, p.w - 8, p.h - .3, hair, sw: .6)),
    child: pw.Row(
      children: [
        for (final c in cells)
          pw.Expanded(
            flex: c.flex,
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(right: 4),
              child: pw.Align(alignment: c.align == 0 ? pw.Alignment.centerLeft : (c.align == 1 ? pw.Alignment.center : pw.Alignment.centerRight), child: c.w),
            ),
          ),
      ],
    ),
  );
  return link == null || !(k.hasDest?.call(link) ?? true) ? row : pw.Link(destination: link, child: row);
}

/// Renkli başlık satırlı, sayfalara bölünebilen tablo çerçevesi.
pw.Widget tableFrame(Kit k, Hue hue, List<Cell> head, List<pw.Widget> rows, {double headH = 1.5 * gu, double? h, String? cont}) => pw.Container(
  height: h,
  decoration: CardDeco(k, line: hue.ink, lw: 1, r: 7, head: hue.ink, headH: headH),
  child: VCol(k, [tableRow(k, head, h: headH, line: false), ...rows], fill: h != null),
);

Cell th(Kit k, int flex, String s, {int align = 0}) => Cell(flex, k.t(s, size: 9.4, c: white, max: 1), align: align);

/// Büyük sayı + açıklama (kutusuz).
pw.Widget bigStat(Kit k, String v, String label, {required PdfColor c, double size = 27, String? icon}) => k.col([
  k.big(v, size: size, c: c, icon: icon),
  k.t(label, size: 9.6, c: ink2, lh: 1.25),
]);

/// Değişim rozeti: ok + oran.
pw.Widget delta(Kit k, double v, {String suffix = '', bool points = false, bool goodUp = true}) {
  final flat = v.abs() < (points ? .01 : .02);
  final up = v > 0;
  final ok = flat ? null : up == goodUp;
  final txt = points ? '${(v.abs() * 100).round()} puan' : pct(v.abs());
  return k.pill(
    nb('${flat ? 'aynı' : txt}$suffix'),
    bg: ok == null ? hx(0xEDF1F7) : (ok ? goodPale : badPale),
    c: ok == null ? ink2 : (ok ? goodInk : badInk),
    icon: flat ? 'minus' : (up ? 'arrow-up-right' : 'arrow-down-right'),
    size: 8.8,
  );
}

/// Gri açıklama satırı, başında ampul.
pw.Widget remark(Kit k, String s, {required PdfColor c, double size = 10.6, String icon = 'lightbulb'}) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Padding(padding: const pw.EdgeInsets.only(top: 1), child: k.ico(icon, size: 12.5, c: c, sw: 2)),
    pw.SizedBox(width: 6),
    pw.Expanded(child: k.t(s, size: size, lh: 1.3)),
  ],
);

PdfColor pcolor(int argb) => hx(argb & 0xFFFFFF);
PdfColor subjectColor(Subject? s) => s == null ? hx(0x8292AB) : hx(s.color.toARGB32() & 0xFFFFFF);

/// Doğruluk çubuğu + yüzde.
pw.Widget accCell(Kit k, LifeAgg a, {double w = 34, int minQ = 1}) {
  final v = a.acc;
  if (v == null || a.gq < minQ) return k.t('–', size: 10, c: faint);
  final c = v >= .7 ? good : (v >= .5 ? warn : bad);
  return pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.SizedBox(width: w, child: k.meter(v, c, h: 5)),
      pw.SizedBox(width: 5),
      k.t(pct(v), size: 10),
    ],
  );
}

// ---------------------------------------------------------------------------
// Harita
// ---------------------------------------------------------------------------

/// Kapaktan sonraki sayfa: soru → kısa cevap → sayfa.
Sec secMap(Ctx x, List<Sec> secs) {
  final k = x.k, f = x.f, r = x.r;
  final hue = secHues['harita']!;
  final s = Sec('', 'harita', 'Ne nerede?', 'Harita', hue, 'map', lead: 'Sorunu bul, kısa cevabını oku, ayrıntı için satıra dokun. Üç dakikan varsa: {{bakis|mektubu oku}}, {{konu|ilk üç konuya bak}}, {{plan|yarının satırını seç}}.');
  bool has(String id) => secs.any((e) => e.id == id);

  final rows = <(String, String, String, String)>[];
  void q(String id, String icon, String ask, String ans) {
    if (has(id) && ans.isNotEmpty) rows.add((id, icon, ask, ans));
  }

  final t = r.total;
  q('bakis', 'sparkles', 'Kısaca durumum ne?', '${hours(t.minutes)}, ${nb('${fmtInt(t.questions)} soru')}${t.acc == null ? '' : ', doğruluk ${pct(t.acc!)}'}');
  q('zaman', 'clock', 'Hangi saatte çalışıyorum?', f.peak == null ? '' : '${clock(f.peak!.$1)}–${clock(f.peak!.$2)}${r.spanDays >= 14 ? ', en iyi gün ${trWeekdays[f.bestWd]}' : ''}');
  q('soru', 'pencil', 'Haftada kaç soru çözüyorum?', f.avgWeeksN == 0 ? nb('${fmtInt(t.questions)} soru, henüz ilk hafta') : 'son ${nb('${f.avgWeeksN} haftada')} ortalama ${nb(fmtInt(f.avgWeekQ))}');
  final named = [for (final e in f.subs) if (e.ls.id != null) e];
  q('ders', 'library', 'Hangi derse ne kadar verdim?', named.isEmpty ? '' : '${named.first.name} önde: ${hours(named.first.a.minutes)}');
  q('konu', 'target', 'Önce hangi konuyu düzeltmeliyim?', f.priorities.isEmpty ? '${nb('${r.topics.length} konu')} çalışılmış' : '${esc(cut(f.labelOf(f.priorities.first.topic), 34))}, doğruluk ${pct(f.priorities.first.acc!)}');
  q('yanlis', 'circle-x', 'Yanlışlarıma döndüm mü?', f.mk.todo == 0 ? '' : '${nb(fmtInt(f.mk.todo))} sorunun ${nb('${fmtInt(f.mk.done)} tanesine')}');
  q('deneme', 'chart-line', 'Netim artıyor mu?', [
    for (final kind in const ['TYT', 'AYT'])
      if (f.exams(kind) case final e when e.isNotEmpty) e.length == 1 ? '$kind ${fmtNet(e.first.net)}' : '$kind ${fmtNet(e.first.net)} ile başladı, şimdi ${fmtNet(e.last.net)}',
  ].join('; '));
  q('hedef', 'flag', 'YKS\'ye yetişiyor muyum?', r.daysToExam <= 0 ? '' : '${nb('${fmtInt(r.daysToExam)} gün')} var, ${_behind(f)}');
  q('plan', 'calendar-check', 'Yarın ne yapacağım?', 'kayıtlarından çıkan 7 günlük taslak');
  q('gelisim', 'trophy', 'Kaçıncı seviyedeyim?', 'seviye ${f.game.level}, ${f.game.rank.name}');
  q('ek', 'table', 'Ham tablolar nerede?', 'haftalar, son 30 gün, bütün konular');

  s.add((h) => tableFrame(
    k,
    hue,
    [th(k, 30, 'Sorun'), th(k, 46, 'Kısa cevap'), th(k, 9, 'Sayfa', align: 1), th(k, 9, 'Okudum', align: 1)],
    [
      for (final (id, icon, ask, ans) in rows)
        tableRow(k, [
          Cell(30, pw.Row(children: [
            k.dotIcon(icon, d: 19, bg: secs.firstWhere((e) => e.id == id).hue.ink),
            pw.SizedBox(width: 7),
            pw.Expanded(child: k.t(ask, size: 10.8, lh: 1.16, max: 2)),
          ])),
          Cell(46, k.h(ans, size: 15, lh: 1.05, max: 2, c: secs.firstWhere((e) => e.id == id).hue.ink)),
          Cell(9, k.pill('${x.b.page(id)}', bg: secs.firstWhere((e) => e.id == id).hue.pale, c: secs.firstWhere((e) => e.id == id).hue.ink, size: 11), align: 1),
          Cell(9, k.box(s: 12, c: secs.firstWhere((e) => e.id == id).hue.ink), align: 1),
        ], h: 2.5 * gu, link: id, line: id != rows.last.$1),
    ],
    headH: 1.5 * gu,
    h: h,
  ));

  // Derse göre bul
  if (named.isNotEmpty && has('ders')) {
    s.add((h) => k.col([
      k.title('Derse göre bul', c: hue.ink, icon: 'search', right: 'derse dokun, kartı açılsın'),
      k.gap(6),
      pw.Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final e in named)
            pw.Link(
              destination: x.b.page('ders-${e.id}') > 0 ? 'ders-${e.id}' : 'ders-tablo',
              child: pw.Container(
                padding: const pw.EdgeInsets.fromLTRB(7, 3.2, 8, 3.2),
                decoration: CardDeco(k, line: hx(0xCBD5E3), lw: .8, r: 20, shadow: false),
                child: pw.Row(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    Draw(k, (p) => p.rect(0, 0, 8, 8, fill: subjectColor(e.subject), r: 2.4), w: 8, h: 8),
                    pw.SizedBox(width: 5),
                    k.t(nb(e.name), size: 10.4),
                    pw.SizedBox(width: 5),
                    k.t('s. ${x.b.page('ders-${e.id}') > 0 ? x.b.page('ders-${e.id}') : x.b.page('ders-tablo')}', size: 9.2, c: ink2),
                  ],
                ),
              ),
            ),
        ],
      ),
    ], h: h));
  }

  // İşaretlerin dili
  s.add((h) => k.card(
    k.col([
      k.title('İşaretlerin dili', c: hue.ink, icon: 'info', size: 17),
      k.gap(5),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: k.col([
            k.t('==Fosforlu== yer: bu sayfanın asıl sayısı.', size: 10.4),
            k.gap(3),
            k.t('++Yeşil++ iyi gidiyor, !!kırmızı!! ilgi istiyor.', size: 10.4),
            k.gap(3),
            k.t('[[lightbulb]] Ampulün yanındaki cümle yorumdur.', size: 10.4),
          ])),
          pw.SizedBox(width: gu),
          pw.Expanded(child: k.col([
            pw.Row(children: [
              Draw(k, (p) => p.line(0, 5, 26, 5, ink2, sw: 1.2, dash: const [4, 3]), w: 26, h: 10),
              pw.SizedBox(width: 6),
              pw.Expanded(child: k.t('Kesik çizgi hedefin.', size: 10.4)),
            ]),
            k.gap(3),
            pw.Row(children: [k.box(s: 10), pw.SizedBox(width: 6), pw.Expanded(child: k.t('Kutucuğu bitirince işaretle.', size: 10.4))]),
            k.gap(3),
            k.t('{{harita|Altı çizili mavi yazı}} seni o sayfaya götürür.', size: 10.4),
          ])),
        ],
      ),
    ]),
    h: h,
    line: hue.soft,
  ));
  return s;
}

String _behind(Facts f) {
  final b = f.budget;
  if (b == null) return '${f.r.daysToExam ~/ 7} hafta';
  final low = [for (final s in b.subjects) if (s.recentWeekH < f.needMin(s)) s].length;
  return low == 0 ? 'bütün dersler tempoda' : nb('$low ders') + (low == b.subjects.length ? ' de önerinin altında' : ' önerinin altında');
}

// ---------------------------------------------------------------------------
// 1 · Bir bakışta
// ---------------------------------------------------------------------------

Sec secGlance(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st;
  final hue = secHues['bakis']!;
  final s = Sec(no, 'bakis', 'Bir bakışta', 'Bakış', hue, 'sparkles', prompts: const ['Bu sayfadan aklımda kalan tek cümle', 'Beni en çok şaşırtan sayı']);

  // Koçun mektubu
  s.add((h) => k.card(
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Column(children: [
          Draw(k, (p) => hawkFace(p, 0, 0, 66), w: 66, h: 66),
          k.gap(3),
          k.h('Çakır', size: 15, c: hue.ink),
          k.t('koçun', size: 9, c: ink2),
        ]),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: k.col([
            k.h(st.name.isEmpty ? 'Selam,' : 'Selam ${st.name},', size: 24, c: hue.ink),
            k.gap(3),
            for (final p in st.letter()) ...[k.t(p, size: 11.6, lh: 1.36), k.gap(5)],
            k.t(st.letterEnd, size: 11.6, lh: 1.36),
          ]),
        ),
      ],
    ),
    h: h,
    line: hue.soft,
    pad: const pw.EdgeInsets.fromLTRB(14, 15, 16, 12),
    tape: hx(0xA9E2DA),
  ));

  // Altı sayı
  final t = r.total;
  final wk = r.weeks.length > 1 ? r.weeks : const <LifeWeek>[];
  double? ch(num a, num b) => f.win == 0 || b == 0 ? null : a / b - 1;
  pw.Widget tile(String icon, String label, String value, String note, {List<double> v = const [], double? d, bool points = false}) => k.card(
    k.col([
      pw.Row(children: [
        k.ico(icon, size: 12, c: hue.ink, sw: 2.1),
        pw.SizedBox(width: 5),
        pw.Expanded(child: k.t(label, size: 10, c: ink2, max: 1)),
        if (d != null) delta(k, d, points: points),
      ]),
      pw.SizedBox(height: 2),
      pw.Expanded(
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: k.col([k.big(value, size: 28, lh: .98), k.t(note, size: 9.4, c: ink2, lh: 1.2, max: 1)]),
            ),
            if (v.length >= 3) spark(k, v, hue.fill, w: 48, h: 25),
          ],
        ),
      ),
    ]),
    line: hue.soft,
    pad: const pw.EdgeInsets.fromLTRB(10, 8, 9, 7),
  );
  final tiles = <pw.Widget>[
    tile('clock', 'Toplam süre', hShort(t.minutes), 'günde ort. ${dur(r.avgAll)}', v: [for (final w in wk) w.a.minutes.toDouble()], d: ch(f.w1.minutes, f.w0.minutes)),
    tile('pencil', 'Çözülen soru', fmtInt(t.questions), t.perHour == null ? 'sonucu girilen ${fmtInt(t.gq)}' : 'saatte ${t.perHour!.round()} soru', v: [for (final w in wk) w.a.questions.toDouble()], d: ch(f.w1.questions, f.w0.questions)),
    tile('crosshair', 'Doğruluk', t.acc == null ? '–' : pct(t.acc!), t.acc == null ? 'sonuç girilmemiş' : nb('${fmtInt(t.gq)} soruda'), v: [for (final w in wk) if (w.a.gq >= 15) w.a.acc! * 100], d: st.accMove, points: true),
    tile('calendar-check', 'Çalışılan gün', '${r.activeDays} / ${r.spanDays}', r.activeDays >= r.spanDays ? 'hiç boş gün yok' : 'her 10 günün ${(r.activeDays / math.max(1, r.spanDays) * 10).round().clamp(1, 9)} tanesi', v: [for (final w in wk) w.activeDays.toDouble()], d: f.win == 0 || f.active0 == 0 ? null : f.active1 / f.active0 - 1),
    tile('flame', 'En uzun seri', nb('${r.longestStreak} gün'), r.currentStreak > 0 ? 'şu an ${nb('${r.currentStreak} gün')}' : 'şu an seri yok'),
    tile('hourglass', 'YKS\'ye kalan', r.daysToExam > 0 ? nb('${fmtInt(r.daysToExam)} gün') : '–', r.daysToExam > 0 ? '${nb('${r.daysToExam ~/ 7} hafta')}, ${dmy(f.s.settings.examDate)}' : dmy(f.s.settings.examDate)),
  ];
  s.add((h) {
    final hh = ((h ?? 11 * gu) - gu * .75) / 2;
    return k.col([
      k.cols(tiles.sublist(0, 3), gap: .75 * gu, h: hh),
      pw.SizedBox(height: gu * .75),
      k.cols(tiles.sublist(3), gap: .75 * gu, h: hh),
    ], h: h);
  });
  if (f.win > 0 && f.w0.minutes > 0) {
    s.add((h) => pw.Padding(padding: const pw.EdgeInsets.only(top: 2.8), child: k.t('Rozetteki oklar ${st.winName} ile ${st.prevName} arasındaki farktır.', size: 9, c: ink2, align: 2, lh: 1.25, fill: true)), gap: 0);
  }

  // Beş gösterge
  final gs = f.gauges;
  if (gs.length >= 3) {
    s.add((h) => k.card(
      k.col([
        pw.Row(children: [
          k.ico('gauge', size: 14, c: hue.ink, sw: 2.2),
          pw.SizedBox(width: 6),
          k.h('Göstergelerin', size: 17, c: hue.ink),
          pw.SizedBox(width: 10),
          pw.Expanded(child: k.t(st.gaugeText(), size: 10.4, align: 2, max: 1)),
        ]),
        k.gap(6),
        k.cols([
          for (final g in gs)
            pw.Link(
              destination: g.dest,
              child: k.col([
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(bottom: 1.5), child: k.t(g.name, size: 10.8, max: 1))),
                    k.h(pct(g.v), size: 17, c: ink, lh: 1),
                  ],
                ),
                k.gap(3),
                k.meter(g.v, g.v >= .7 ? good : (g.v >= .45 ? warn : bad), h: 7),
                k.gap(2),
                k.t(g.note, size: 8.8, c: ink2, lh: 1.15, max: 1),
              ]),
            ),
        ], gap: gu),
      ]),
      h: h,
      line: hue.soft,
      pad: const pw.EdgeInsets.fromLTRB(12, 8, 12, 7),
    ), id: 'bakis-gosterge');
  }

  // Üç not
  pw.Widget note(String title, String icon, PdfColor bg, PdfColor fold, PdfColor c, List<String> items, {bool todo = false, double? h}) => k.card(
    k.col([
      pw.Row(children: [k.ico(icon, size: 14, c: c, sw: 2.2), pw.SizedBox(width: 5), k.h(title, size: 18, c: c)]),
      k.gap(5),
      for (final i in items) todo ? k.todo(i, c: c, size: 10.6) : k.bullet(i, dot: c, size: 10.6, gap: 5),
    ]),
    h: h,
    fill: bg,
    line: bg,
    r: 2,
    fold: fold,
    pad: const pw.EdgeInsets.fromLTRB(10, 10, 9, 10),
  );
  s.add((h) => k.cols([
    note('İyi giden', 'smile', hx(0xDDF4E5), hx(0xB9E3C8), goodInk, st.goodNotes(), h: h),
    note('Dikkat', 'triangle-alert', hx(0xFFF1B8), hx(0xF0DA83), warnInk, st.warnNotes(), h: h),
    note('Bu hafta yap', 'list-checks', hx(0xDCEAFF), hx(0xB9D1F7), hx(0x1D5FC0), st.doNotes(), todo: true, h: h),
  ], h: h), grow: 2);
  return s;
}

// ---------------------------------------------------------------------------
// 2 · Zaman
// ---------------------------------------------------------------------------

Sec secTime(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st;
  final hue = secHues['zaman']!;
  final s = Sec(no, 'zaman', 'Zaman', 'Zaman', hue, 'clock', lead: st.timeLead(), prompts: const [
    'Haftaya hangi günü güçlendireceğim?',
    'En verimli saatimi hangi derse ayıracağım?',
    'Boş geçen günlerde ne oldu?',
  ]);

  // Hafta hafta (en çok 26)
  final ws = r.weeks.length > 26 ? r.weeks.sublist(r.weeks.length - 26) : r.weeks;
  final off = r.weeks.length - ws.length;
  if (ws.length >= 2) {
    s.add(
      (h) => k.headCard(
        'Hafta hafta çalışma',
        k.col([
          k.grow(h, 9 * gu, barsChart(
            k,
            hue,
            v: [for (final w in ws) w.a.minutes / 60],
            labels: [for (final w in ws) '${w.start.day} ${trMonthsShort[w.start.month - 1]}'],
            target: f.weekTarget / 60,
            targetLabel: 'hedef\n${tick(f.weekTarget / 60)} saat',
            fmt: (v) => hours(v * 60),
            unit: 'saat',
            best: f.bestWeek - off >= 0 && f.bestWeek != r.weeks.length - 1 ? f.bestWeek - off : null,
            bestNote: 'en iyi haftan',
            lastPartial: true,
          )),
          k.gap(6),
          remark(k, st.weekComment(), c: hue.ink),
        ], h: h == null ? null : double.infinity),
        color: hue.ink,
        icon: 'chart-column',
        sub: off > 0 ? 'son 26 hafta; hafta ${trWeekdays[f.s.settings.planDay - 1].toLowerCase()} başlar' : 'hafta ${trWeekdays[f.s.settings.planDay - 1].toLowerCase()} başlar',
        h: h,
      ),
      id: 'zaman-hafta',
      mark: 'Hafta hafta çalışma',
      grow: 4,
    );
  }

  s.add(
    (h) => k.headCard(
      'Günün saatleri',
      k.col([
        k.grow(h, 8.5 * gu, hoursChart(k, hue, r.hourMinutes, peak: f.peak)),
        k.gap(6),
        remark(k, st.hourComment(), c: hue.ink),
      ], h: h == null ? null : double.infinity),
      color: hue.ink,
      icon: 'sun',
      sub: 'hangi saatte ne kadar çalıştın',
      h: h,
    ),
    id: 'zaman-saat',
    mark: 'Günün saatleri',
    grow: 2,
  );

  final pastN = f.dTarget + f.dMin + f.dSome + f.dZero;
  s.add(
    (h) => k.cols([
      k.headCard(
        'Haftanın günleri',
        k.col([
          k.grow(h, 6.5 * gu, weekdaysChart(k, hue, f.dayAvg, fmt: (v) => v < 1 ? '–' : hShort(v).replaceAll('\u00a0sa', ''), best: f.bestWd)),
          k.gap(5),
          remark(k, st.weekdayComment(), c: hue.ink, size: 10.2),
        ], h: h == null ? null : double.infinity),
        color: hue.ink,
        icon: 'calendar-days',
        sub: 'ortalama saat',
        h: h,
      ),
      k.headCard(
        'Hedefi tuttun mu?',
        pastN == 0 ? remark(k, 'Bugün ilk günün. Yarından başlayarak her gün burada sayılır: hedefi tutan, asgariyi tutan, boş geçen.', c: hue.ink) : k.col([
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              k.h('${f.dTarget}', size: 36, c: hue.ink, lh: .95),
              pw.SizedBox(width: 5),
              pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: k.t('günde hedefi tuttun (${nb('en az ${dur(f.target)}')}). Bakılan: ${nb('$pastN gün')}.', size: 10.4))),
            ],
          ),
          k.gap(5),
          segBar(k, [
            Part('Hedefi tuttu', f.dTarget.toDouble(), hue.ink, note: nb('${f.dTarget} gün')),
            Part('Asgariyi tuttu', f.dMin.toDouble(), hue.fill, note: nb('${f.dMin} gün, en az ${dur(f.minTarget)}')),
            Part('Az çalıştı', f.dSome.toDouble(), hue.soft, note: nb('${f.dSome} gün'), dark: false),
            Part('Boş geçti', f.dZero.toDouble(), hx(0xDCE2EB), note: nb('${f.dZero} gün'), dark: false),
          ], perRow: 2, barH: 22, size: 9.8),
        ]),
        color: hue.ink,
        icon: 'target',
        sub: 'bugün hariç',
        h: h,
      ),
    ], h: h),
    grow: 2,
  );

  // Takvim
  final months = <DateTime>[];
  for (var m = DateTime(f.t0.year, f.t0.month); !m.isBefore(DateTime(r.first!.year, r.first!.month)) && months.length < 12; m = DateTime(m.year, m.month - 1)) {
    months.insert(0, m);
  }
  int? level(DateTime d) {
    if (d.isBefore(r.first!) || d.isAfter(f.t0)) return null;
    final m = r.byDay[d]?.minutes ?? 0;
    if (m <= 0) return (r.byDay[d]?.questions ?? 0) > 0 ? 1 : 0;
    final tg = f.s.targetFor(d);
    if (m >= tg) return 4;
    return m >= tg * .66 ? 3 : (m >= tg * .33 ? 2 : 1);
  }

  const cell = 20.0;
  pw.Widget month(DateTime m) {
    var min = 0, days = 0;
    for (final e in r.byDay.entries) {
      if (e.key.year == m.year && e.key.month == m.month) {
        min += e.value.minutes;
        if (e.value.minutes > 0 || e.value.questions > 0) days++;
      }
    }
    return monthGrid(k, hue, m, level, title: '${trMonths[m.month - 1]}${m.month == 1 || m == months.first ? ' ${m.year}' : ''}', right: '${hShort(min)} · ${nb('$days gün')}', today: f.t0, cell: cell);
  }

  const levels = [(0, 'çalışma yok'), (1, 'hedefin üçte birinden az'), (2, 'üçte biri ile üçte ikisi arası'), (3, 'hedefe az kalmış'), (4, 'hedefi tutmuş')];
  pw.Widget square(int i) => Draw(k, (p) => p.rect(0, 0, 13, 13, fill: heatSteps(hue)[i], r: 3), w: 13, h: 13);
  pw.Widget todaySquare() => Draw(k, (p) => p.rect(.6, .6, 11.8, 11.8, stroke: ink, sw: 1.2, r: 3.4), w: 13, h: 13);
  pw.Widget legend() => pw.Padding(
    padding: const pw.EdgeInsets.only(left: 14, top: 2),
    child: k.col([
      k.h('Renkler ne diyor?', size: 15, c: hue.ink),
      k.gap(6),
      for (final (i, n) in levels)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(children: [square(i), pw.SizedBox(width: 6), pw.Expanded(child: k.t(n, size: 10.2, lh: 1.2))]),
        ),
      pw.Row(children: [todaySquare(), pw.SizedBox(width: 6), pw.Expanded(child: k.t('bugün', size: 10.2, lh: 1.2))]),
    ]),
  );
  final rows = <pw.Widget Function()>[];
  for (var i = 0; i < months.length; i += 3) {
    final row = months.sublist(i, math.min(months.length, i + 3));
    final weeks = row.map((m) => ((DateTime(m.year, m.month + 1, 0).day + m.weekday - 1) / 7).ceil()).reduce(math.max);
    rows.add(
      () => pw.SizedBox(
        height: 36 + cell * weeks,
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < 3; j++) pw.Expanded(child: j < row.length ? month(row[j]) : (j == row.length ? legend() : pw.SizedBox())),
          ],
        ),
      ),
    );
  }
  if (months.length % 3 == 0) {
    rows.add(
      () => pw.SizedBox(
        height: 22,
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            k.t('az', size: 9.8, c: ink2),
            pw.SizedBox(width: 6),
            for (var i = 0; i < 5; i++) ...[square(i), pw.SizedBox(width: 3)],
            pw.SizedBox(width: 3),
            k.t('hedefi tutan gün', size: 9.8, c: ink2),
            pw.SizedBox(width: 16),
            todaySquare(),
            pw.SizedBox(width: 5),
            k.t('bugün', size: 9.8, c: ink2),
          ],
        ),
      ),
    );
  }
  s.blks.add(TableBlk(
    rows,
    (rows, cont, h) => k.headCard(
      cont ? 'Takvimin (devamı)' : 'Takvimin',
      k.col(rows),
      color: hue.ink, icon: 'calendar-days', sub: 'koyu kare: çok çalıştığın gün', h: h,
      pad: const pw.EdgeInsets.fromLTRB(8, 10, 8, 2),
    ),
    id: 'zaman-takvim',
    mark: 'Takvim',
    minRows: 1,
  ));

  // Rekorlar
  final rec = <(String, String, String, String)>[
    if (r.bestDay != null) ('sun', 'En uzun gün', dur(r.byDay[r.bestDay!]!.minutes), nb('${dLong(r.bestDay!)}, ${trWeekdays[r.bestDay!.weekday - 1]}')),
    if (r.bestQDay != null) ('zap', 'En çok soru', nb('${fmtInt(r.byDay[r.bestQDay!]!.questions)} soru'), nb('${dLong(r.bestQDay!)}, ${trWeekdays[r.bestQDay!.weekday - 1]}')),
    if (f.longest != null) ('timer', 'En uzun oturum', dur(f.longest!.minutes), _logName(x, f.longest!)),
    if (r.longestStreak > 1) ('flame', 'En uzun seri', nb('${r.longestStreak} gün'), f.streakFrom == null ? '' : '${dm(f.streakFrom!)} – ${dm(f.streakTo!)}'),
    if (r.longestStreak <= 1) ('repeat', 'Ortalama oturum', dur(f.avgSession), nb('${f.sessions} oturum')),
  ];
  s.add((h) => k.title('Rekorların', c: hue.ink, icon: 'trophy', right: 'ortalama oturumun ${dur(f.avgSession)}, toplam ${nb('${fmtInt(f.sessions)} oturum')}'), keep: true, id: 'zaman-rekor', mark: 'Rekorlar');
  s.add((h) => k.cols([
    for (final (icon, label, v, note) in rec)
      k.card(
        k.col([
          pw.Row(children: [k.dotIcon(icon, d: 18, bg: hue.ink), pw.SizedBox(width: 5), pw.Expanded(child: k.t(label, size: 9.8, c: ink2, lh: 1.1, max: 2))]),
          k.gap(4),
          k.h(v, size: 21, c: ink, lh: 1),
          k.t(note, size: 9.2, c: ink2, lh: 1.2, max: 2),
        ]),
        h: h,
        line: hue.soft,
        pad: const pw.EdgeInsets.fromLTRB(9, 8, 7, 7),
      ),
  ], gap: .67 * gu, h: h), gap: .5);

  if (r.spanDays >= 14 && f.peak != null) {
    s.filler((h) => k.headCard(
      'Haftanın ritmi',
      k.col([
        rhythm(k, hue, f.rhythm),
        k.gap(7),
        remark(k, st.rhythmComment(), c: hue.ink),
      ]),
      color: hue.ink, icon: 'activity', sub: 'hangi gün, hangi saatte masadasın; koyu kare en az yarım saat', h: h,
    ), id: 'zaman-ritim', mark: 'Haftanın ritmi');
  }

  // Nasıl, nerede, hangi kafayla
  final how = _howCards(x, hue);
  if (how.isNotEmpty) {
    s.add((h) => k.title('Nasıl, nerede, hangi kafayla?', c: hue.ink, icon: 'armchair'), keep: true, id: 'zaman-nasil', mark: 'Tür, yer, ruh hâli');
    for (var i = 0; i < how.length; i += 2) {
      final pair = how.sublist(i, math.min(how.length, i + 2));
      s.add((h) => pair.length == 1 ? pair.first(h) : k.cols([for (final c in pair) c(h)], h: h), gap: i == 0 ? .5 : 1);
    }
  }
  final rec2 = st.recipe();
  if (rec2.length >= 3) {
    s.add((h) => k.card(
      k.col([
        pw.Row(children: [
          Draw(k, (p) => hawkFace(p, 0, 0, 30), w: 30, h: 30),
          pw.SizedBox(width: 9),
          k.h('Verimli gününün tarifi', size: 21, c: hue.ink),
          pw.SizedBox(width: 10),
          pw.Expanded(child: k.t('kendi kayıtlarından çıkan malzemeler', size: 9.6, c: ink2, align: 2)),
        ]),
        k.gap(5),
        Draw(k, (p) => p.line(0, 1, p.w, 1, hx(0xE9A3A8), sw: 1.1), h: 2),
        k.gap(8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < rec2.length; i++) ...[
              if (i > 0) pw.SizedBox(width: 10),
              pw.Expanded(
                child: k.col([
                  pw.Row(children: [k.dotIcon(rec2[i].$1, d: 19, bg: hue.ink), pw.SizedBox(width: 5), pw.Expanded(child: k.t(rec2[i].$2, size: 9.8, c: ink2, max: 1))]),
                  k.gap(3),
                  k.h(nb(rec2[i].$3).length > 14 ? rec2[i].$3 : nb(rec2[i].$3), size: 16.5, lh: 1.02, max: 2),
                  k.gap(1),
                  k.t(rec2[i].$4, size: 9.2, c: ink2, lh: 1.2),
                ]),
              ),
            ],
          ],
        ),
        k.gap(8),
        k.todo('Bu hafta bir gün bu tarifi aynen uygula; akşam verimini uygulamada puanla.', c: hue.ink, size: 11, gap: 0),
      ]),
      h: h,
      fill: hx(0xFFFAEC),
      line: hx(0xEBD9AE),
      tape: hx(0xF6D98B),
      pad: const pw.EdgeInsets.fromLTRB(14, 13, 14, 10),
    ), id: 'zaman-tarif', mark: 'Verimli gününün tarifi');
  }
  return s;
}

String _logName(Ctx x, StudyLog l) {
  final t = x.f.s.curriculum.topicById[l.topicId];
  final sb = t?.subject ?? x.f.s.curriculum.subjectById[l.subjectId];
  return '${sb?.fullName ?? 'serbest çalışma'}, ${dm(l.date)}';
}

List<pw.Widget Function(double? h)> _howCards(Ctx x, Hue hue) {
  final k = x.k, r = x.r, t = x.r.total;
  final out = <pw.Widget Function(double? h)>[];
  // Etiket sütunu en uzun ada göre daralır; kalan genişlik çubukların.
  pw.Widget bars(List<(String, String?, double, String, String)> rows) {
    final mx = rows.fold(1.0, (a, e) => math.max(a, e.$3));
    final hs = [for (final e in rows) e.$5.isEmpty ? 19.0 : 25.0];
    return Draw(k, (p) {
      final x0 = rows.any((e) => e.$2 != null) ? 19.0 : 0.0;
      final lw = x0 + rows.fold(0.0, (a, e) => math.max(a, p.sw(e.$1, 10.2))) + 9;
      final rw = rows.fold(0.0, (a, e) => math.max(a, math.max(p.sw(e.$4, 10.2), p.sw(e.$5, 8.8))));
      var y = 0.0;
      for (final (i, (name, icon, v, right, note)) in rows.indexed) {
        final c = y + hs[i] / 2 - 2;
        final at = c - 6.5;
        if (icon != null) p.icon(icon, 0, at, 13, color: hue.ink);
        p
          ..text(name, x0, c + 3.6, size: 10.2)
          ..corners(lw, c - 4.5, math.max(3, (p.w - lw - rw - 8) * v / mx), 9, 0, 3, 3, 0, hue.fill)
          ..text(right, p.w - rw, note.isEmpty ? c + 3.6 : c - .8, size: 10.2);
        if (note.isNotEmpty) p.text(note, p.w - rw, c + 9.6, size: 8.8, color: ink2);
        y += hs[i];
      }
    }, h: hs.fold<double>(0, (a, b) => a + b));
  }

  String note(LifeAgg a) => a.acc == null || a.gq < 15 ? '' : 'doğruluk ${pct(a.acc!)}';

  final kinds = [for (final e in r.byKind.entries) if (e.key.isNotEmpty && e.value.minutes > 0) e]..sort((a, b) => b.value.minutes.compareTo(a.value.minutes));
  if (kinds.isNotEmpty) {
    const ic = {'video': 'video', 'vsoru': 'circle-play', 'kitap': 'book-open'};
    final km = kinds.fold(0, (a, e) => a + e.value.minutes), vm = r.byKind['video']?.minutes ?? 0;
    final vs = vm / math.max(1, km);
    out.add((h) => k.headCard(
      'Ne yaparak?',
      k.col([
        bars([for (final e in kinds) (lifeKindNames[e.key]!, ic[e.key], e.value.minutes.toDouble(), '${hShort(e.value.minutes)} · ${pct(e.value.minutes / km)}', note(e.value))]),
        k.gap(3),
        remark(k, vs > .5 ? 'Türü belli sürenin yarıdan fazlası video. İzlemek anlamak, çözmek öğrenmektir: her videonun ardından ${nb('20 soru')}.' : (vs < .08 ? 'Neredeyse hep soru çözüyorsun; takıldığın konuda kısa bir anlatım zaman kazandırır.' : 'Video ve soru dengesi yerinde: sürenin ${pct(1 - vs)} kadarı soru başında.'), c: hue.ink, size: 10.2),
      ]),
      color: hue.ink, icon: 'layers', sub: 'çalışma türü', h: h,
    ));
  }
  final places = [for (final e in r.byPlace.entries) if (e.key.isNotEmpty && e.value.minutes > 0) e]..sort((a, b) => b.value.minutes.compareTo(a.value.minutes));
  if (places.isNotEmpty) {
    const ic = {'okul': 'school', 'ev': 'house', 'dershane': 'building-2', 'kurs': 'book', 'kutuphane': 'library'};
    final g = [for (final e in places) if (e.value.gq >= 40) e]..sort((a, b) => b.value.acc!.compareTo(a.value.acc!));
    final gapA = g.length < 2 ? 0.0 : g.first.value.acc! - g.last.value.acc!;
    out.add((h) => k.headCard(
      'Nerede?',
      k.col([
        bars([for (final e in places.take(5)) (lifePlaceName(e.key), ic[e.key], e.value.minutes.toDouble(), hShort(e.value.minutes), note(e.value))]),
        k.gap(3),
        remark(k, gapA >= .05 ? '${lifePlaceName(g.first.key)}: doğruluk ${pct(g.first.value.acc!)}, ${lifePlaceName(g.last.key).toLowerCase()}: ${pct(g.last.value.acc!)}. Zor konuları ilkine sakla.' : 'Yer değişince doğruluğun pek değişmiyor: ortam değil, düzen kazandırıyor.', c: hue.ink, size: 10.2),
      ]),
      color: hue.ink, icon: 'map-pin', sub: 'çalıştığın yer', h: h,
    ));
  }
  if (r.byMood.isNotEmpty) {
    const ic = ['frown', 'annoyed', 'meh', 'smile', 'laugh'];
    final hi = LifeAgg(), lo = LifeAgg();
    for (final e in r.byMood.entries) {
      final d = e.key >= 3 ? hi : (e.key <= 1 ? lo : null);
      d
        ?..gq += e.value.gq
        ..gc += e.value.gc;
    }
    final cmp = hi.gq >= 30 && lo.gq >= 30;
    out.add((h) => k.headCard(
      'Hangi kafayla?',
      k.col([
        bars([for (var i = 4; i >= 0; i--) if (r.byMood[i] != null) (lifeMoodNames[i], ic[i], r.byMood[i]!.minutes.toDouble(), hShort(r.byMood[i]!.minutes), note(r.byMood[i]!))]),
        k.gap(3),
        remark(k, cmp
            ? ((hi.acc! - lo.acc!).abs() < .03
                ? 'İyi günde ${pct(hi.acc!)}, kötü günde ${pct(lo.acc!)}: moralin düşse de doğruluğun yerinde. Masaya oturman yetiyor.'
                : (hi.acc! > lo.acc!
                    ? 'İyi günde ${pct(hi.acc!)}, kötü günde ${pct(lo.acc!)}: keyifsizken yeni konu yerine tekrar yap.'
                    : 'Kötü günde bile ${pct(lo.acc!)}, iyi günde ${pct(hi.acc!)}: moralin bahane değilmiş.'))
            : 'Oturum sonunda nasıl hissettiğini seçtikçe karşılaştırma netleşir.', c: hue.ink, size: 10.2),
      ]),
      color: hue.ink, icon: 'smile', sub: 'ruh hâlin', h: h,
    ));
  }
  if (r.ratingCount.isNotEmpty) {
    final n = r.ratingCount.values.fold(0, (a, b) => a + b);
    final goodN = (r.ratingCount[2] ?? 0) + (r.ratingCount[3] ?? 0);
    out.add((h) => k.headCard(
      'Verimli miydi?',
      k.col([
        bars([for (var i = 3; i >= 0; i--) if (r.ratingCount[i] != null) (lifeRatingNames[i], const ['battery-full', 'circle-minus', 'check', 'check-check'][i], r.ratingCount[i]!.toDouble(), nb('${r.ratingCount[i]} oturum'), pct(r.ratingCount[i]! / n))]),
        k.gap(3),
        remark(k, '${nb('$n oturumun')} ${nb('$goodN tanesini')} verimli saymışsın (${pct(goodN / n)}).${(r.ratingCount[0] ?? 0) / n >= .2 ? ' Boşa giden oturumların ortak yanı ne? Saat mi, telefon mu?' : ''}', c: hue.ink, size: 10.2),
      ]),
      color: hue.ink, icon: 'gauge', sub: 'kendi puanın', h: h,
    ));
  }
  return t.minutes == 0 ? [] : out;
}

// ---------------------------------------------------------------------------
// 3 · Soru
// ---------------------------------------------------------------------------

Sec? secQuestions(Ctx x, String no) {
  final k = x.k, f = x.f, r = x.r, st = x.st, t = x.r.total;
  if (t.questions == 0) return null;
  final hue = secHues['soru']!;
  final s = Sec(no, 'soru', 'Soru', 'Soru', hue, 'pencil', lead: st.questionLead(), prompts: const ['Soru çözerken en çok nerede takılıyorum?', 'Hangi soru tipinde hızlanmak istiyorum?', 'Boş bırakmaya nasıl karar veriyorum?']);

  if (t.gq > 0) {
    final blank = math.max(0, t.gq - t.gc - t.gw);
    s.add((h) => k.headCard(
      'Doğru, yanlış, boş',
      k.col([
        segBar(k, [
          Part('Doğru', t.gc.toDouble(), cRight, note: nb('${fmtInt(t.gc)} soru')),
          Part('Yanlış', t.gw.toDouble(), cWrong, note: nb('${fmtInt(t.gw)} soru')),
          Part('Boş', blank.toDouble(), cBlank, note: nb('${fmtInt(blank)} soru'), dark: false),
        ], perRow: 3, barH: 30, size: 10.4),
        k.gap(4),
        remark(k, st.segComment(), c: hue.ink),
        if (t.ungraded > 0) ...[
          k.gap(4),
          remark(k, '${nb('${fmtInt(t.ungraded)} sorunun')} sonucu girilmemiş; yüzdelere katılmadı.', c: warnInk, icon: 'triangle-alert', size: 10.2),
        ],
      ]),
      color: hue.ink, icon: 'check-check', sub: 'sonucu girilen ${nb('${fmtInt(t.gq)} soru')}', h: h,
    ), id: 'soru-dyb', mark: 'Doğru, yanlış, boş');
  }

  // Dört sayı
  final best = st.bestSlot();
  final mini = <(String, String, String)>[
    if (t.perHour != null) ('gauge', '${t.perHour!.round()}', 'soru, saatte ortalama'),
    if (t.gq > 0) ('calculator', fmtBigNet(t.gc - t.gw / 4), 'toplam net'),
    if (t.gw > 0) ('circle-minus', fmtBigNet(t.gw / 4), 'net, yanlışların götürdüğü'),
    if (best != null) ('sun', pct(best.$2), 'en isabetli dilim: ${best.$1.split(' (').first}') else if (r.activeDays > 0) ('calendar-check', fmtInt((t.questions / r.activeDays).round()), 'soru, çalıştığın günde'),
  ];
  s.add((h) => k.cols([
    for (final (icon, v, label) in mini)
      k.card(bigStat(k, v, label, c: hue.ink, icon: icon, size: 25), h: h, line: hue.soft, pad: const pw.EdgeInsets.fromLTRB(10, 8, 6, 7)),
  ], gap: .67 * gu, h: h));

  final ws = r.weeks.length > 26 ? r.weeks.sublist(r.weeks.length - 26) : r.weeks;
  final goal = f.s.settings.weeklyQuestions;
  if (ws.length >= 2) {
    var bi = 0;
    for (var i = 0; i < ws.length; i++) {
      if (ws[i].a.questions > ws[bi].a.questions) bi = i;
    }
    s.add((h) => k.headCard(
      'Haftalık soru',
      k.col([
        k.grow(h, 8.5 * gu, barsChart(
          k,
          hue,
          v: [for (final w in ws) w.a.questions.toDouble()],
          labels: [for (final w in ws) '${w.start.day} ${trMonthsShort[w.start.month - 1]}'],
          target: goal > 0 ? goal.toDouble() : null,
          targetLabel: 'hedef\n${fmtInt(goal)}',
          fmt: (v) => fmtInt(v.round()),
          unit: 'soru',
          best: bi == ws.length - 1 ? null : bi,
          bestNote: 'en çok',
          lastPartial: true,
        )),
        k.gap(6),
        remark(k, st.weekQComment(), c: hue.ink),
      ], h: h == null ? null : double.infinity),
      color: hue.ink, icon: 'chart-column', sub: 'hafta başlangıcına göre', h: h,
    ), id: 'soru-hafta', mark: 'Haftalık soru', grow: 3);

    final av = [for (final w in ws) w.a.gq >= 15 ? w.a.acc : null];
    if (av.whereType<double>().length >= 2) {
      s.add((h) => k.headCard(
        'Doğruluk nereye gidiyor?',
        k.col([
          k.grow(h, 8 * gu, lineChart(
            k,
            hue,
            v: [for (final a in av) a == null ? null : a * 100],
            labels: [for (final w in ws) '${w.start.day} ${trMonthsShort[w.start.month - 1]}'],
            fmt: (v) => '%${v.round()}',
            ticks: [for (var t = av.whereType<double>().reduce(math.min) < .4 ? 0 : 40; t <= 100; t += 20) t.toDouble()],
            bands: [
              Band(70, 100, 'sağlam', mix(good, white, .88), goodInk),
              Band(50, 70, 'orta', mix(warn, white, .88), warnInk),
              Band(0, 50, 'zayıf', mix(bad, white, .90), badInk),
            ],
          )),
          k.gap(6),
          remark(k, st.accTrendComment(av), c: hue.ink),
        ], h: h == null ? null : double.infinity),
        color: hue.ink, icon: 'chart-line', sub: 'en az 15 sonuçlu soru olan haftalar', h: h,
      ), id: 'soru-dogruluk', mark: 'Doğruluk eğilimi', grow: 3);
    }
  }
  return s;
}
