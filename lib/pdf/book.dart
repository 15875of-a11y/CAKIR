// PDF defteri: bölümler, sayfa dizgisi, kenar sekmeleri, içindekiler bağlantıları.
// Bloklar kâğıdın karelerine oturtulur; kalan yer grafiklere dağıtılır, artarsa not alanı olur.
// Böylece yalnız başlığı olan ya da boş kalan sayfa çıkmaz.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'kit.dart';

const bodyTop = 3 * gu, bodyBottom = 56 * gu;

typedef BuildH = pw.Widget Function(double? h);

/// Sayfaya dizilen parça. [build] null yükseklikle ölçülür, sonra yerleşen yükseklikle çizilir.
class Blk {
  Blk(this.build, {this.id, this.mark, this.gap = 1, this.grow = 0, this.keep = false, this.breakBefore = false});
  final BuildH build;

  /// Bağlantı hedefi ve PDF yer imi adı.
  final String? id, mark;

  /// Üstündeki boşluk ve en çok uzayabileceği boy (kare).
  final double gap, grow;

  /// Sonraki blokla aynı sayfada kalsın.
  final bool keep;
  final bool breakBefore;
}

/// Satırları sayfalara bölünebilen tablo.
class TableBlk extends Blk {
  TableBlk(this.rows, this.frame, {super.id, super.mark, super.gap, super.keep, this.minRows = 4}) : super((h) => frame([for (final r in rows) r()], false, h));
  final List<pw.Widget Function()> rows;

  /// Satırları saran kutu: (satırlar, devam mı, yükseklik).
  final pw.Widget Function(List<pw.Widget> rows, bool cont, double? h) frame;
  final int minRows;
}

/// Sayfaya sütun sütun akan dizin (telefon rehberi gibi): satırlar eşit boyda, grup başlığı sütun dibinde kalmaz.
class FlowBlk extends Blk {
  FlowBlk(this.rows, this.frame, {super.id, super.mark, super.gap, super.keep, this.columns = 2, this.rowH = gu, this.minRows = 8}) : super((h) => pw.SizedBox());

  /// (grup başlığı mı, satır)
  final List<(bool, pw.Widget Function())> rows;
  final pw.Widget Function(List<List<pw.Widget>> cols, bool cont, double? h) frame;
  final int columns, minRows;
  final double rowH;
}

/// Bölüm: kenar sekmesi, renk, sayfalar.
class Sec {
  Sec(this.no, this.id, this.title, this.tab, this.hue, this.icon, {this.lead, this.prompts = const []});
  final String no, id, title, tab, icon;
  final Hue hue;

  /// Bölümün ana cümlesi.
  final String? lead;

  /// Sayfada yer kalırsa not alanının soruları.
  final List<String> prompts;

  /// Not sorularında sıra: bölüm içinde soru tekrar etmesin.
  int _asked = 0;
  final List<Blk> blks = [];

  /// Yalnız sayfada yer kalırsa konan ek parçalar (sırayla denenir, sığmayan atlanır).
  final List<Blk> fillers = [];
  int pages = 0, firstPage = 0;

  void add(BuildH b, {String? id, String? mark, double gap = 1, double grow = 0, bool keep = false, bool breakBefore = false}) =>
      blks.add(Blk(b, id: id, mark: mark, gap: gap, grow: grow, keep: keep, breakBefore: breakBefore));

  void filler(BuildH b, {String? id, String? mark, double grow = 0}) => fillers.add(Blk(b, id: id, mark: mark, grow: grow));
}

class _Placed {
  _Placed(this.build, this.y, this.h, {this.id, this.mark, this.grow = 0, this.gap = 1, this.keep = false, this.fixed = false});
  final BuildH build;
  double y, h;
  final String? id, mark;
  final double grow, gap;
  final bool keep;

  /// Bölünmüş tablo parçası ya da bölüm başlığı: başka sayfaya taşınmaz.
  final bool fixed;
}

class _PageSpec {
  _PageSpec(this.sec, this.index);
  final Sec sec;
  final int index;
  final List<_Placed> items = [];
  int dense = 0;

  double get end => items.isEmpty ? bodyTop : items.last.y + items.last.h;
  double get fill => (end - bodyTop) / (bodyBottom - bodyTop);

  /// Öğeleri üstten yeniden dizer.
  void restack() {
    var y = bodyTop;
    for (var i = 0; i < items.length; i++) {
      if (i > 0) y += items[i].gap * gu;
      items[i].y = y;
      y += items[i].h;
    }
  }
}

class Book {
  Book(this.k, {required this.title, required this.date, String? subject, String? keywords, this.home = 'harita'})
    : doc = pw.Document(title: title, author: 'ÇAKIR', creator: 'ÇAKIR', subject: subject, keywords: keywords, pageMode: PdfPageMode.outlines);

  final Kit k;
  final String title, date;

  /// "Haritaya dön" bağlantısının hedefi.
  final String home;
  final pw.Document doc;
  final List<Sec> secs = [];
  final Map<String, int> pageOf = {};
  final List<_PageSpec> _pages = [];

  /// Kapak: tam sayfa çizim.
  void Function(Pen p)? cover;

  late final pw.Context _mc = pw.Context(document: doc.document).inheritFromAll([pw.ThemeData.base()]);

  double _measure(pw.Widget w) => pw.Widget.measure(w, context: _mc, constraints: const pw.BoxConstraints(maxWidth: bodyW)).y;

  /// Kareye oturt; yarım puandan küçük fazlalık yeni kare açmaz ama yer de eksik kalmaz.
  double _snap(double v) => math.max((v / gu - .04).ceil() * gu, v + .02);

  /// Hedefin sayfa numarası (çizim sırasında hazırdır).
  int page(String id) => pageOf[id] ?? 0;
  int get total => _pages.length + (cover == null ? 0 : 1);

  // ---- bölüm başlığı ----
  pw.Widget _secHead(Sec s) => k.col([
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        Draw(k, (p) {
          p.circle(15, 15, 15, fill: s.hue.ink);
          if (s.no.isEmpty) {
            p.icon(s.icon, 7, 7, 16, color: white, sw: 2.2);
          } else {
            p.text(s.no, 15 - .8, 21.5, size: s.no.length > 1 ? 19 : 22, color: white, script: true, align: 1);
          }
        }, w: 30, h: 30),
        pw.SizedBox(width: 10),
        Draw(k, (p) {
          p.text(s.title, 0, 26, size: 33, color: s.hue.ink, script: true);
          final w = p.sw(s.title, 33, script: true);
          p.swash(1, 34, w + 6, s.hue.soft, sw: 3.2);
        }, h: 38, w: bodyW - 130),
        pw.Spacer(),
        k.ico(s.icon, size: 25, c: s.hue.soft, sw: 1.7),
      ],
    ),
    if (s.lead != null) ...[k.gap(8), k.t(s.lead!, size: 13, lh: 1.34)],
  ]);

  // ---- not alanı ----
  pw.Widget _notes(Sec s, String prompt, double h) => Draw(k, (p) {
    p
      ..rect(0, 0, p.w, p.h, fill: white, stroke: s.hue.soft, sw: 1, r: 7, dash: const [4, 3])
      ..icon('pencil-line', 10, 9, 13, color: s.hue.ink)
      ..text(prompt, 28, 20, size: math.min(15, 15 * (p.w - 38) / p.sw(prompt, 15, script: true)), color: s.hue.ink, script: true);
    for (var y = gu * 2.75; y < p.h - 8; y += gu * 1.5) {
      p.line(12, y, p.w - 12, y, hair, sw: .7, dash: const [.1, 3.2]);
    }
  }, h: h);

  // ---- dizgi ----
  /// Bölümü en az sayfaya sığdırır; aynı sayfa sayısında en rahat dizgi seçilir.
  void _compose(Sec s) {
    List<_PageSpec>? best;
    var at = 0;
    for (var d = 0; d < 3; d++) {
      k.dense = d;
      final p = _pack(s);
      if (best == null || p.length < best.length) {
        best = p;
        at = d;
      }
      if (best.length == 1) break;
    }
    k.dense = at;
    final pages = best!;
    _even(pages);
    for (final p in pages) {
      p.dense = at;
      _settle(p, s);
    }
    k.dense = 0;
    s.pages = pages.length;
    _pages.addAll(pages);
  }

  /// Son sayfa boş kalıyorsa öncekinin sonundaki blokları oraya taşır.
  void _even(List<_PageSpec> pages) {
    if (pages.length < 2) return;
    final last = pages.last, prev = pages[pages.length - 2];
    while (last.fill < .5) {
      if (last.items.isEmpty || last.items.first.fixed) return;
      var i = prev.items.length - 1;
      while (i > 0 && prev.items[i - 1].keep) {
        i--;
      }
      if (i <= 0) return;
      final group = prev.items.sublist(i);
      if (group.any((e) => e.fixed)) return;
      final size = group.fold(0.0, (a, e) => a + e.h + e.gap * gu);
      final prevFill = prev.fill - size / (bodyBottom - bodyTop);
      if (prevFill < .46 || last.end + size > bodyBottom) return;
      prev.items.removeRange(i, prev.items.length);
      last.items.insertAll(0, group);
      prev.restack();
      last.restack();
    }
  }

  List<_PageSpec> _pack(Sec s) {
    final pages = <_PageSpec>[];
    var cur = _PageSpec(s, 0);
    var y = bodyTop;
    void close() {
      pages.add(cur);
      cur = _PageSpec(s, pages.length);
      y = bodyTop;
    }

    final tight = const [1.0, 1.0, .5][k.dense];
    final head = _snap(_measure(_secHead(s)));
    cur.items.add(_Placed((h) => _secHead(s), y, head, id: s.id, mark: s.title, fixed: true));
    y += head;

    final hs = <Blk, double>{};
    double hOf(Blk b) => hs[b] ??= _snap(_measure(b.build(null)));

    for (var i = 0; i < s.blks.length; i++) {
      final b = s.blks[i];
      if (b.breakBefore && cur.items.isNotEmpty && (pages.isNotEmpty || cur.items.length > 1)) close();
      final bg = b.gap * tight;
      final gap = cur.items.isEmpty ? 0.0 : bg * gu;
      if (b is TableBlk) {
        _table(b, bg, () => y, (v) => y = v, () => cur, close);
        continue;
      }
      if (b is FlowBlk) {
        _flow(b, bg, () => y, (v) => y = v, () => cur, close);
        continue;
      }
      final h = hOf(b);
      // Başlık, sonraki bloğun en az bir parçasıyla aynı sayfada kalsın.
      var need = h;
      for (var j = i; s.blks[j].keep && j + 1 < s.blks.length; j++) {
        final n = s.blks[j + 1];
        need += n.gap * tight * gu + (n is FlowBlk ? 8 * gu : (n is TableBlk ? math.min(hOf(n), 8 * gu) : hOf(n)));
      }
      if (y + gap + need > bodyBottom + .5 && cur.items.isNotEmpty) {
        close();
        cur.items.add(_Placed(b.build, y, h, id: b.id, mark: b.mark, grow: b.grow, gap: bg, keep: b.keep));
        y += h;
      } else {
        cur.items.add(_Placed(b.build, y + gap, h, id: b.id, mark: b.mark, grow: b.grow, gap: bg, keep: b.keep));
        y += gap + h;
      }
    }
    if (cur.items.isNotEmpty) pages.add(cur);
    return pages;
  }

  void _table(TableBlk b, double gap0, double Function() y, void Function(double) setY, _PageSpec Function() cur, void Function() close) {
    final over = _measure(b.frame(const [], false, null));
    final rowH = [for (final r in b.rows) _measure(r())];
    var i = 0;
    var first = true;
    while (i < b.rows.length) {
      final gap = cur().items.isEmpty ? 0.0 : (first ? gap0 * gu : gu);
      final room = bodyBottom - y() - gap - over;
      var n = 0;
      var used = 0.0;
      while (i + n < b.rows.length && used + rowH[i + n] <= room + .5) {
        used += rowH[i + n];
        n++;
      }
      final left = b.rows.length - i;
      final enough = n == left || (n >= b.minRows && left - n >= 2) || (n >= b.minRows && cur().items.isEmpty);
      if (!enough && cur().items.isNotEmpty) {
        // Tek satır artmasın diye bir satır geri bırakılabilir.
        if (n == left - 1 && n - 1 >= b.minRows) {
          n--;
          used -= rowH[i + n];
        } else {
          close();
          continue;
        }
      }
      n = math.max(1, n);
      final part = b.rows.sublist(i, i + n);
      final cont = !first;
      final h = _snap(over + used);
      cur().items.add(_Placed((h) => b.frame([for (final r in part) r()], cont, h), y() + gap, h, id: first ? b.id : null, mark: first ? b.mark : null, gap: first ? gap0 : 1, fixed: n < b.rows.length));
      setY(y() + gap + h);
      i += n;
      first = false;
    }
  }

  void _flow(FlowBlk b, double gap0, double Function() y, void Function(double) setY, _PageSpec Function() cur, void Function() close) {
    final over = _measure(b.frame([for (var c = 0; c < b.columns; c++) const <pw.Widget>[]], false, null));
    var i = 0;
    var first = true;
    while (i < b.rows.length) {
      final gap = cur().items.isEmpty ? 0.0 : (first ? gap0 * gu : gu);
      var m = ((bodyBottom - y() - gap - over + .5) / b.rowH).floor();
      final left = b.rows.length - i;
      if (m < math.min(b.minRows, (left / b.columns).ceil()) && cur().items.isNotEmpty) {
        close();
        continue;
      }
      // Son sayfada sütunlar eşit boyda biter.
      if (left <= m * b.columns) m = math.min(m, (left / b.columns).ceil() + 1);
      m = math.max(1, m);
      final cols = <List<pw.Widget Function()>>[];
      var j = i;
      for (var c = 0; c < b.columns; c++) {
        final part = <pw.Widget Function()>[];
        while (j < b.rows.length && part.length < m) {
          // Grup başlığı, altında en az bir satırla birlikte durur.
          if (b.rows[j].$1 && part.length == m - 1) break;
          part.add(b.rows[j].$2);
          j++;
        }
        cols.add(part);
      }
      final tall = cols.fold(0, (a, c) => math.max(a, c.length));
      final cont = !first;
      final h = _snap(over + tall * b.rowH);
      cur().items.add(_Placed((h) => b.frame([for (final c in cols) [for (final r in c) r()]], cont, h), y() + gap, h, id: first ? b.id : null, mark: first ? b.mark : null, gap: first ? gap0 : 1, fixed: j < b.rows.length || !first));
      setY(y() + gap + h);
      i = j;
      first = false;
    }
  }

  /// Sayfada kalan yeri dağıtır: uzayabilen bloklar, not alanı, aralıklar.
  void _settle(_PageSpec p, Sec s) {
    if (p.items.isEmpty) return;
    void push(int from, double d) {
      for (var i = from; i < p.items.length; i++) {
        p.items[i].y += d;
      }
    }

    double room() => bodyBottom - p.end + .7;
    // Yer varsa ek parçalar.
    for (var i = 0; i < s.fillers.length;) {
      final b = s.fillers[i], h = _snap(_measure(b.build(null)));
      if (h + gu > room()) {
        i++;
        continue;
      }
      s.fillers.removeAt(i);
      p.items.add(_Placed(b.build, p.end + gu, h, id: b.id, mark: b.mark, grow: b.grow));
    }

    // Blokların arasındaki asıl boşluklar (başlık ile tablosunun arası değil).
    final gaps = [for (var i = 1; i < p.items.length; i++) if (!p.items[i - 1].keep && p.items[i].gap >= (k.dense == 2 ? .5 : 1)) i];
    // 0) sıkı dizgide daralan aralıklar yer varsa geri açılır
    if (k.dense == 2 && room() >= gaps.length * gu / 2) {
      for (final i in gaps) {
        push(i, gu / 2);
      }
    }
    var left = (room() / gu).floor();

    // 1) uzayabilen bloklar, sırayla birer kare
    final can = [for (final x in p.items) x.grow.round()];
    final canNote = s.prompts.isNotEmpty;
    final total = can.fold(0, (a, b) => a + b);
    // Büyük boşlukta grafikler biraz uzar, kalanı not alanına bırakılır.
    while (left > 0 && can.any((r) => r > 0)) {
      if (canNote && left > total + 7 && can.fold(0, (a, b) => a + b) <= total ~/ 2) break;
      for (var i = 0; i < p.items.length && left > 0; i++) {
        if (can[i] <= 0) continue;
        can[i]--;
        left--;
        p.items[i].h += gu;
        push(i + 1, gu);
      }
    }
    // 2) not alanı
    if (canNote && left >= 6) {
      final h = (left - 1) * gu, y = p.end + gu;
      // Geniş boşlukta iki soru yan yana.
      final n = left >= 15 && s.prompts.length > 1 ? 2 : 1;
      final q = [for (var i = 0; i < n; i++) s.prompts[s._asked++ % s.prompts.length]];
      p.items.add(_Placed((_) => n == 2 ? k.cols([for (final x in q) _notes(s, x, h)], h: h) : _notes(s, q[0], h), y, h));
      return;
    }
    // 3) aralıklar
    if (left >= gaps.length) {
      for (final i in gaps) {
        push(i, gu);
      }
    }
  }

  // ---- kâğıt ----
  void _paper(Pen p, _PageSpec s, int no) {
    p.rect(0, 0, p.w, p.h, fill: paper);
    final g = p.g;
    g
      ..setStrokeColor(gridLine)
      ..setLineWidth(.45);
    for (var x = gu; x < p.w; x += gu) {
      g
        ..moveTo(x, 0)
        ..lineTo(x, p.h);
    }
    for (var y = gu; y < p.h; y += gu) {
      g
        ..moveTo(0, p.h - y)
        ..lineTo(p.w, p.h - y);
    }
    g.strokePath();

    _tabs(p, s.sec);

    // Devam sayfasının üst satırı
    if (s.index > 0) {
      final c = s.sec.hue;
      p
        ..text(s.sec.title, bodyX, 29, size: 14, color: c.ink, script: true)
        ..text('devamı', bodyX + p.sw(s.sec.title, 14, script: true) + 5, 29, size: 9, color: faint)
        ..line(bodyX + p.sw(s.sec.title, 14, script: true) + 38, 25, bodyX + bodyW, 25, c.soft, sw: .8);
    }

    // Alt bilgi
    const y = 57.6 * gu;
    p.text('ÇAKIR · $title · $date', bodyX, y, size: 8.2, color: faint);
    final pg = 'sayfa $no / $total';
    final pw0 = p.sw(pg, 8.2);
    p.text(pg, bodyX + bodyW, y, size: 8.2, color: ink2, align: 2);
    if (pageOf.containsKey(home) && pageOf[home] != no) {
      const back = 'haritaya dön';
      final bw = p.sw(back, 8.6);
      final x = bodyX + bodyW - pw0 - 12 - bw;
      p
        ..text(back, x, y, size: 8.6, color: k.linkInk)
        ..underline(x, y + 1.8, bw, color: mix(k.linkInk, white, .45), sw: .7)
        ..link(home, x - 3, y - 10, bw + 6, 15);
    }
  }

  /// Sağ kenardaki bölüm sekmeleri; her biri kendi bölümüne götürür.
  void _tabs(Pen p, Sec active) {
    final n = secs.length;
    const top = 3 * gu, bottom = 56 * gu;
    final th = math.min(4.5 * gu, (bottom - top) / n);
    for (var i = 0; i < n; i++) {
      final s = secs[i];
      final on = identical(s, active);
      final w = on ? 21.0 : 14.5;
      final y = top + i * th, h = th - 2;
      final x = p.w - w;
      p.corners(x, y, w, h, 5, 0, 0, 5, on ? s.hue.ink : mix(s.hue.fill, white, .74));
      final c = on ? white : s.hue.ink;
      p.rotated(x + w / 2, y + h / 2, 90, () {
        final label = s.no.isEmpty ? s.tab : '${s.no}  ${s.tab}';
        final size = on ? 9.4 : 8.4;
        p.text(label, x + w / 2, y + h / 2 + size * .33, size: size, color: c, align: 1);
      });
      p.link(s.id, x - 2, y, w + 2, h);
    }
  }

  // ---- çıktı ----
  Future<Uint8List> save({void Function(double done)? onStep, void Function(int pages)? onPages}) async {
    for (final (i, s) in secs.indexed) {
      _compose(s);
      onStep?.call(.45 * (i + 1) / secs.length);
      await Future<void>.delayed(Duration.zero);
    }
    var no = cover == null ? 0 : 1;
    for (final p in _pages) {
      no++;
      if (p.index == 0) p.sec.firstPage = no;
      for (final x in p.items) {
        if (x.id != null) pageOf[x.id!] = no;
      }
    }
    k.hasDest = pageOf.containsKey;
    for (final p in _pages) {
      if (p.items.length < (p.index == 0 ? 2 : 1) || p.fill < .3) Kit.audit?.add('boş sayfa: ${p.sec.title} ${p.index + 1} (%${(p.fill * 100).round()})');
    }
    const theme = pw.PageTheme(pageFormat: PdfPageFormat(pageW, pageH), margin: pw.EdgeInsets.zero);
    if (cover != null) {
      doc.addPage(
        pw.Page(
          pageTheme: theme,
          build: (_) => pw.Outline(name: 'kapak', title: 'Kapak', child: Draw(k, cover!, w: pageW, h: pageH)),
        ),
      );
    }
    for (var i = 0; i < _pages.length; i++) {
      final p = _pages[i];
      final n = i + 1 + (cover == null ? 0 : 1);
      doc.addPage(
        pw.Page(
          pageTheme: theme,
          build: (_) {
            k.dense = p.dense;
            onStep?.call(.45 + .5 * (i + 1) / _pages.length);
            return pw.Stack(
              children: [
                Draw(k, (pen) => _paper(pen, p, n), w: pageW, h: pageH),
                for (final x in p.items)
                  pw.Positioned(
                    left: bodyX,
                    top: x.y,
                    child: _anchored(x, pw.SizedBox(width: bodyW, height: x.h, child: pw.Align(alignment: pw.Alignment.topLeft, child: x.build(x.h)))),
                  ),
              ],
            );
          },
        ),
      );
    }
    onPages?.call(total);
    await Future<void>.delayed(Duration.zero);
    final out = await doc.save(enableEventLoopBalancing: true);
    onStep?.call(1);
    return out;
  }

  pw.Widget _anchored(_Placed x, pw.Widget w) {
    if (x.id == null) return w;
    if (x.mark == null) return pw.Anchor(name: x.id!, child: w);
    return pw.Outline(name: x.id!, title: x.mark!, level: secs.any((s) => s.id == x.id) ? 0 : 1, child: w);
  }
}
