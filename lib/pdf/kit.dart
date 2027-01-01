// PDF defter takımı: kareli kâğıt ölçüsü, renkler, el yazısı metin motoru, kalem (çizim) ve kartlar.
// Her şey 5 mm'lik kareye (gu) göre dizilir; kart kenarları kâğıdın çizgilerine oturur.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Matrix4;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'icons.dart';

/// Kâğıt karesi: 5 mm.
const gu = 14.1732;
const pageW = 595.276, pageH = 841.89;

/// Metin alanı: soldan 3 kare, 36 kare geniş (2, 3, 4, 6, 9, 12'ye bölünür).
const bodyX = 3 * gu, bodyW = 36 * gu;

// ---------------------------------------------------------------------------
// Renkler
// ---------------------------------------------------------------------------

PdfColor hx(int v) => PdfColor.fromInt(0xFF000000 | v);

PdfColor mix(PdfColor a, PdfColor b, double t) => PdfColor(
  a.red + (b.red - a.red) * t,
  a.green + (b.green - a.green) * t,
  a.blue + (b.blue - a.blue) * t,
);

/// Kullanıcının yazdığı metindeki işaret çiftlerini (==, **, [[ ...) etkisizleştirir.
String esc(String s) => s.replaceAllMapped(RegExp(r'([=+!*~_^{\[|}\]])\1+'), (m) => m[1]!).replaceAll('{', '(').replaceAll('}', ')');

/// Bölünmez boşluk: "16 sa 40 dk" satır sonunda ayrılmaz.
String nb(String s) => s.replaceAll(' ', '\u00a0');

const white = PdfColors.white;
final paper = hx(0xFFFDF6), gridLine = hx(0xE3ECF7), hair = hx(0xD8E0EC);
final ink = hx(0x24324A), ink2 = hx(0x56637B), faint = hx(0x8C98AD);
final night = hx(0x0B1230);

/// Durum renkleri (her zaman simge ya da yazıyla birlikte). Renk körlüğünde de ayrışır:
/// yeşil maviye, kırmızı turuncuya yakındır.
final good = hx(0x1B9A85), goodInk = hx(0x0B6B5B), goodPale = hx(0xE3F6F2);
final warn = hx(0xE8A317), warnInk = hx(0x8F5600), warnPale = hx(0xFFF4DC);
final bad = hx(0xE5484D), badInk = hx(0xB3263A), badPale = hx(0xFDECEC);
final marker = hx(0xFFEC99), markerGreen = hx(0xC4F0E4), markerPink = hx(0xFFD3DC), markerBlue = hx(0xCFE4FF);

double _chan(double v) => v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
double luminance(PdfColor c) => .2126 * _chan(c.red) + .7152 * _chan(c.green) + .0722 * _chan(c.blue);
double contrastOf(PdfColor a, PdfColor b) {
  final x = luminance(a), y = luminance(b);
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// Rengin, beyaz üstünde okunacak kadar koyultulmuş mürekkebi.
PdfColor inkOf(PdfColor c, {double min = 4.8}) {
  var r = c;
  for (var i = 0; i < 20 && contrastOf(r, white) < min; i++) {
    r = mix(r, hx(0x101828), .08);
  }
  return r;
}

/// Bir bölümün (ya da dersin) renk ailesi: mürekkep, dolgu, yumuşak dolgu, zemin.
class Hue {
  Hue(this.ink, this.fill) : soft = mix(fill, white, .62), pale = mix(fill, white, .90);
  factory Hue.of(PdfColor c) => Hue(inkOf(c), c);
  final PdfColor ink, fill, soft, pale;
}

// ---------------------------------------------------------------------------
// Yazı
// ---------------------------------------------------------------------------

class Face {
  Face(ByteData data, this.cap) : font = pw.Font.ttf(data);
  final pw.Font font;

  /// Büyük harf yüksekliği (em); satırın dikey ortası buna göre bulunur.
  final double cap;
  final Map<int, double> _adv = {};

  PdfFont of(pw.Context c) => font.getFont(c);

  double width(pw.Context c, String s, double size) {
    final f = of(c);
    var w = 0.0;
    for (final r in s.runes) {
      w += _adv[r] ??= f.glyphMetrics(r).advanceWidth;
    }
    return w * size;
  }
}

/// Yazı biçimi.
class Ts {
  const Ts(this.size, this.color, {this.script = false, this.bold = false, this.hl, this.under = false, this.link, this.url});
  final double size;
  final PdfColor color;

  /// Başlık yazısı (Caveat); değilse gövde yazısı (Patrick Hand).
  final bool script;
  final bool bold, under;
  final PdfColor? hl;
  final String? link, url;

  Ts copy({double? size, PdfColor? color, bool? script, bool? bold, PdfColor? hl, bool noHl = false, bool? under, String? link, String? url}) => Ts(
    size ?? this.size,
    color ?? this.color,
    script: script ?? this.script,
    bold: bold ?? this.bold,
    hl: noHl ? null : (hl ?? this.hl),
    under: under ?? this.under,
    link: link ?? this.link,
    url: url ?? this.url,
  );

  bool same(Ts o) =>
      size == o.size && color == o.color && script == o.script && bold == o.bold && hl == o.hl && under == o.under && link == o.link && url == o.url;
}

class _Frag {
  _Frag(this.text, this.st, {this.icon});
  final String text;
  final Ts st;
  final String? icon;
  double w = 0;
}

/// Bölünmeyen parça (kelime) ve önündeki boşluk.
class _Atom {
  final List<_Frag> frags = [];
  Ts? space;
  double w = 0, spaceW = 0;
}

class _Line {
  _Line(this.from, this.to, this.w);
  final int from, to;
  final double w;
}

/// Zengin metin. İşaretler: ==fosforlu==, ++yeşil++, !!kırmızı!!, **koyu**, ~~soluk~~, __altı çizili__,
/// ^^el yazısı başlık^^, [[simge]], {{hedef|bağlantı yazısı}}.
class Txt extends pw.Widget {
  Txt(this.k, String s, this.st, {this.align = 0, this.lh = 1.32, this.maxLines, this.balance = true, this.fill = false}) : _atoms = _parse(k, s, st);

  final Kit k;
  final Ts st;

  /// 0 sol, 1 orta, 2 sağ.
  final int align;
  final double lh;
  final int? maxLines;

  /// Satırlar eşit uzunluğa yakın bölünsün (son satırda tek kelime kalmasın).
  final bool balance;

  /// Kutu, satır kısa olsa da tüm genişliği kaplasın.
  final bool fill;
  final List<_Atom> _atoms;
  List<_Line> _lines = const [];
  bool _cut = false;

  /// Denetim iletisi için düz metin.
  String get text => _atoms.map((a) => a.frags.map((f) => f.text).join()).join(' ');

  /// Kısaltılan metnin son satırına sığan yarım kelime ve bittiği yer.
  String _tail = '';
  Ts? _tailSt;
  double _tailW = 0, _tailGap = 0;

  double get lineH => st.size * lh;

  static List<_Atom> _parse(Kit k, String s, Ts base) {
    final out = <_Atom>[];
    var cur = base;
    final stack = <String, Ts>{};
    var atom = _Atom();
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      atom.frags.add(_Frag(buf.toString(), cur));
      buf.clear();
    }

    void endAtom() {
      flush();
      if (atom.frags.isNotEmpty) out.add(atom);
      atom = _Atom();
    }

    void toggle(String m, Ts Function(Ts) f) {
      flush();
      if (stack.containsKey(m)) {
        cur = stack.remove(m)!;
      } else {
        stack[m] = cur;
        cur = f(cur);
      }
    }

    var i = 0;
    while (i < s.length) {
      final two = i + 1 < s.length ? s.substring(i, i + 2) : '';
      switch (two) {
        case '==':
          toggle(two, (t) => t.copy(hl: marker));
          i += 2;
          continue;
        case '++':
          toggle(two, (t) => t.copy(color: goodInk, hl: markerGreen));
          i += 2;
          continue;
        case '!!':
          toggle(two, (t) => t.copy(color: badInk));
          i += 2;
          continue;
        case '**':
          toggle(two, (t) => t.copy(bold: true));
          i += 2;
          continue;
        case '~~':
          toggle(two, (t) => t.copy(color: ink2, noHl: true));
          i += 2;
          continue;
        case '__':
          toggle(two, (t) => t.copy(under: true));
          i += 2;
          continue;
        case '^^':
          toggle(two, (t) => t.copy(script: true, size: t.size * 1.16));
          i += 2;
          continue;
        case '[[':
          final e = s.indexOf(']]', i);
          if (e > 0) {
            flush();
            atom.frags.add(_Frag('', cur, icon: s.substring(i + 2, e)));
            i = e + 2;
            continue;
          }
        case '{{':
          final e = s.indexOf('}}', i), b = s.indexOf('|', i);
          if (e > 0 && b > 0 && b < e) {
            flush();
            final prev = cur;
            cur = cur.copy(color: k.linkInk, under: true, link: s.substring(i + 2, b));
            final words = s.substring(b + 1, e).split(' ');
            for (var w = 0; w < words.length; w++) {
              if (w > 0) {
                endAtom();
                atom.space = cur;
              }
              buf.write(words[w]);
              flush();
            }
            cur = prev;
            i = e + 2;
            continue;
          }
      }
      final ch = s[i];
      if (ch == ' ' || ch == '\n') {
        endAtom();
        atom.space = cur;
        if (ch == '\n') {
          final br = _Atom()..frags.add(_Frag('\n', cur));
          out.add(br);
          atom.space = null;
        }
        i++;
        continue;
      }
      buf.write(ch);
      i++;
    }
    endAtom();
    return out;
  }

  void _measure(pw.Context c) {
    for (final a in _atoms) {
      a.w = 0;
      for (final f in a.frags) {
        f.w = f.icon != null ? f.st.size * 1.02 : (f.text == '\n' ? 0 : k.face(f.st.script).width(c, k.safe(c, f.text, f.st.script), f.st.size));
        a.w += f.w;
      }
      final sp = a.space;
      a.spaceW = sp == null ? 0 : k.face(sp.script).width(c, ' ', sp.size);
    }
  }

  static bool _isBr(_Atom a) => a.frags.length == 1 && a.frags.first.text == '\n';

  /// [from]–[to] arasını en çok [w] genişlikte satırlara böler.
  List<_Line> _wrap(int from, int to, double w, {bool? even}) {
    // En az satır sayısı: sırayla doldurarak.
    final greedy = <_Line>[];
    var s = from, x = 0.0;
    for (var i = from; i < to; i++) {
      final add = (i == s ? 0 : _atoms[i].spaceW) + _atoms[i].w;
      if (i > s && x + add > w + .01) {
        greedy.add(_Line(s, i, x));
        s = i;
        x = _atoms[i].w;
      } else {
        x += add;
      }
    }
    if (s < to) greedy.add(_Line(s, to, x));
    final n = to - from;
    if (!(even ?? balance) || greedy.length < 2 || n > 160) return greedy;
    // Aynı satır sayısıyla en düzgün sağ kenar.
    final m = greedy.length;
    final best = List.generate(n + 1, (_) => List<double>.filled(m + 1, double.infinity));
    final prev = List.generate(n + 1, (_) => List<int>.filled(m + 1, -1));
    best[0][0] = 0;
    for (var i = 0; i < n; i++) {
      for (var l = 0; l < m; l++) {
        if (best[i][l].isInfinite) continue;
        var lw = 0.0;
        for (var j = i; j < n; j++) {
          lw += (j == i ? 0 : _atoms[from + j].spaceW) + _atoms[from + j].w;
          if (lw > w + .01 && j > i) break;
          final last = j == n - 1;
          final slack = math.max(0.0, w - lw) / w;
          final cost = last ? (lw < w * .32 ? .9 : slack * slack * .25) : slack * slack;
          final v = best[i][l] + cost;
          if (v < best[j + 1][l + 1]) {
            best[j + 1][l + 1] = v;
            prev[j + 1][l + 1] = i;
          }
        }
      }
    }
    if (best[n][m].isInfinite) return greedy;
    final cuts = <int>[n];
    for (var l = m, j = n; l > 0; l--) {
      j = prev[j][l];
      cuts.add(j);
    }
    final ends = cuts.reversed.toList();
    return [
      for (var i = 0; i < m; i++)
        _Line(from + ends[i], from + ends[i + 1], () {
          var lw = 0.0;
          for (var j = ends[i]; j < ends[i + 1]; j++) {
            lw += (j == ends[i] ? 0 : _atoms[from + j].spaceW) + _atoms[from + j].w;
          }
          return lw;
        }()),
    ];
  }

  /// Son satırı "…" ile bitirir; sığıyorsa sonraki kelimenin başını da yazar.
  void _shorten(pw.Context c, double maxW) {
    final l = _lines.last;
    if (l.from >= l.to) return;
    double tw(String t, Ts f) => k.face(f.script).width(c, k.safe(c, t, f.script), f.size);
    String trim(String t) => t.replaceFirst(RegExp(r'[\s,;:.(\-–…]+$'), '');
    final next = l.to < _atoms.length && !_isBr(_atoms[l.to]) ? _atoms[l.to] : null;
    if (next != null && next.frags.first.icon == null) {
      final f = next.frags.first;
      final room = maxW - l.w - next.spaceW;
      for (var n = f.text.length - 2; n >= 3; n--) {
        final t = '${trim(f.text.substring(0, n))}…';
        final w = tw(t, f.st);
        if (w > room) continue;
        _tail = t;
        _tailSt = f.st;
        _tailW = w;
        _tailGap = next.spaceW;
        _lines.last = _Line(l.from, l.to, l.w + _tailGap + _tailW);
        return;
      }
    }
    // Kelime sığmadı: satırın sonundan kısalt; "ve" gibi kısa kelimede kesilmez, bir öncekine geçilir.
    var to = l.to, width = l.w;
    while (to > l.from) {
      final a = _atoms[to - 1], f = a.frags.last;
      if (f.icon != null) return;
      final first = to - 1 == l.from, before = width - f.w;
      if (first || f.text.length >= 3) {
        for (var n = f.text.length; n >= (first ? 1 : 3); n--) {
          final t = '${trim(f.text.substring(0, n))}…';
          final w = tw(t, f.st);
          if (before + w > maxW && !(first && n == 1)) continue;
          a.frags[a.frags.length - 1] = _Frag(t, f.st)..w = w;
          a.w += w - f.w;
          _lines.last = _Line(l.from, to, before + w);
          return;
        }
      }
      width -= a.w + a.spaceW;
      to--;
    }
  }

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    _measure(context);
    final maxW = constraints.hasBoundedWidth ? constraints.maxWidth : 1e6;
    List<_Line> all({bool? even}) {
      final lines = <_Line>[];
      var s = 0;
      for (var i = 0; i <= _atoms.length; i++) {
        if (i == _atoms.length || _isBr(_atoms[i])) {
          if (i > s) {
            lines.addAll(_wrap(s, i, maxW, even: even));
          } else if (i < _atoms.length) {
            lines.add(_Line(s, s, 0));
          }
          s = i + 1;
        }
      }
      return lines;
    }

    final lines = all();
    _cut = maxLines != null && lines.length > maxLines!;
    _tail = '';
    _tailSt = null;
    _tailW = _tailGap = 0;
    if (_cut) {
      _lines = all(even: false).sublist(0, maxLines);
      _shorten(context, maxW);
    } else {
      _lines = lines;
    }
    final w = _lines.fold(0.0, (a, l) => math.max(a, l.w));
    if (Kit.audit != null) {
      if (w > maxW + .6) Kit.audit!.add('yazı ${(w - maxW).toStringAsFixed(1)} pt geniş: $text');
      if (constraints.hasBoundedHeight && _lines.length * lineH > constraints.maxHeight + 2.5) Kit.audit!.add('yazı ${(_lines.length * lineH - constraints.maxHeight).toStringAsFixed(1)} pt yüksek: $text');
    }
    box = PdfRect.fromPoints(
      PdfPoint.zero,
      constraints.constrain(PdfPoint((fill || align != 0) && constraints.hasBoundedWidth ? maxW : w, math.max(1, _lines.length) * lineH)),
    );
  }

  @override
  void paint(pw.Context context) {
    Kit.said?.add(text);
    super.paint(context);
    final b = box!;
    final pen = Pen(k, context, b.width, b.height, ox: b.left, oy: b.bottom);
    for (var li = 0; li < _lines.length; li++) {
      final l = _lines[li];
      if (l.from == l.to) continue;
      var x = align == 1 ? (b.width - l.w) / 2 : (align == 2 ? b.width - l.w : 0.0);
      final base = li * lineH + lineH / 2 + k.face(st.script).cap * st.size / 2;
      // Aynı biçimdeki komşu kelimeler tek parça yazılır (PDF'te seçmesi ve aranması kolay olur).
      final segs = <(double, double, String, Ts, String?)>[];
      void put(double w, String t, Ts s2, String? icon) {
        if (segs.isNotEmpty && icon == null) {
          final (px, pw2, pt, ps, pi) = segs.last;
          if (pi == null && ps.same(s2)) {
            segs[segs.length - 1] = (px, pw2 + w, pt + t, ps, null);
            x += w;
            return;
          }
        }
        segs.add((x, w, t, s2, icon));
        x += w;
      }

      for (var i = l.from; i < l.to; i++) {
        final a = _atoms[i];
        if (i > l.from && a.space != null) {
          final next = a.frags.first.st, prevSt = _atoms[i - 1].frags.last.st;
          final sp = next.same(prevSt) ? next : (a.space!.copy(noHl: true));
          if (next.same(prevSt) && a.frags.first.icon == null && _atoms[i - 1].frags.last.icon == null) {
            put(a.spaceW, ' ', sp, null);
          } else {
            x += a.spaceW;
          }
        }
        for (final f in a.frags) {
          put(f.w, k.safe(context, f.text, f.st.script), f.st, f.icon);
        }
      }
      if (li == _lines.length - 1 && _tail.isNotEmpty) {
        if (segs.isNotEmpty && segs.last.$5 == null && segs.last.$4.same(_tailSt!)) {
          put(_tailGap, ' ', _tailSt!, null);
        } else {
          x += _tailGap;
        }
        put(_tailW, k.safe(context, _tail, _tailSt!.script), _tailSt!, null);
      }
      for (final (sx, sw, _, s2, _) in segs) {
        if (s2.hl != null) pen.highlight(sx, base, sw, s2.size, s2.hl!);
      }
      for (var si = 0; si < segs.length; si++) {
        final (sx, sw, t, s2, icon) = segs[si];
        if (icon != null) {
          pen.icon(icon, sx + s2.size * .04, base - s2.size * .74, s2.size * .9, color: s2.color, sw: 2.1);
          continue;
        }
        pen.str(t, sx, base, s2);
        if (s2.under) pen.underline(sx, base + s2.size * .17, sw, color: s2.link != null || s2.url != null ? mix(s2.color, white, .35) : s2.color);
        if (s2.link != null) pen.link(s2.link!, sx - 1, base - s2.size, sw + 2, s2.size * 1.35);
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Kalem: sol üstten, aşağı doğru artan koordinatla çizim
// ---------------------------------------------------------------------------

class Pen {
  Pen(this.k, this.ctx, this.w, this.h, {this.ox = 0, this.oy = 0});
  final Kit k;
  final pw.Context ctx;
  final double w, h;

  /// Kutunun sol alt köşesi (tuval koordinatında).
  final double ox, oy;

  PdfGraphics get g => ctx.canvas;
  double _x(double x) => ox + x;
  double _y(double y) => oy + h - y;

  void alpha(double a, void Function() body) {
    g
      ..saveContext()
      ..setGraphicState(PdfGraphicState(opacity: a, strokeOpacity: a));
    body();
    g.restoreContext();
  }

  void _stroke(PdfColor c, double sw, {List<num>? dash, bool round = true}) {
    g
      ..setStrokeColor(c)
      ..setLineWidth(sw)
      ..setLineCap(round ? PdfLineCap.round : PdfLineCap.butt)
      ..setLineJoin(PdfLineJoin.round)
      ..setLineDashPattern(dash ?? const []);
  }

  void line(double x1, double y1, double x2, double y2, PdfColor c, {double sw = .8, List<num>? dash, bool round = true}) {
    _stroke(c, sw, dash: dash, round: round);
    g
      ..moveTo(_x(x1), _y(y1))
      ..lineTo(_x(x2), _y(y2))
      ..strokePath();
    if (dash != null) g.setLineDashPattern();
  }

  void rect(double x, double y, double rw, double rh, {PdfColor? fill, PdfColor? stroke, double sw = .8, double r = 0, List<num>? dash}) {
    if (rw <= 0 || rh <= 0) return;
    final rr = math.min(r, math.min(rw, rh) / 2);
    void path() => rr <= 0 ? g.drawRect(_x(x), _y(y + rh), rw, rh) : g.drawRRect(_x(x), _y(y + rh), rw, rh, rr, rr);
    if (fill != null) {
      g.setFillColor(fill);
      path();
      g.fillPath();
    }
    if (stroke != null) {
      _stroke(stroke, sw, dash: dash);
      path();
      g.strokePath();
      if (dash != null) g.setLineDashPattern();
    }
  }

  /// Yalnız verilen köşeleri yuvarlak dikdörtgen (sol üst, sağ üst, sağ alt, sol alt).
  void corners(double x, double y, double rw, double rh, double tl, double tr, double br, double bl, PdfColor fill) {
    if (rw <= 0 || rh <= 0) return;
    final m = math.min(rw, rh);
    tl = math.min(tl, m);
    tr = math.min(tr, m);
    br = math.min(br, m);
    bl = math.min(bl, m);
    const q = .4477;
    final l = _x(x), t = _y(y), rr = _x(x + rw), b = _y(y + rh);
    g
      ..setFillColor(fill)
      ..moveTo(l + tl, t)
      ..lineTo(rr - tr, t)
      ..curveTo(rr - tr * q, t, rr, t - tr * q, rr, t - tr)
      ..lineTo(rr, b + br)
      ..curveTo(rr, b + br * q, rr - br * q, b, rr - br, b)
      ..lineTo(l + bl, b)
      ..curveTo(l + bl * q, b, l, b + bl * q, l, b + bl)
      ..lineTo(l, t - tl)
      ..curveTo(l, t - tl * q, l + tl * q, t, l + tl, t)
      ..closePath()
      ..fillPath();
  }

  void circle(double cx, double cy, double r, {PdfColor? fill, PdfColor? stroke, double sw = .8}) {
    if (fill != null) {
      g
        ..setFillColor(fill)
        ..drawEllipse(_x(cx), _y(cy), r, r)
        ..fillPath();
    }
    if (stroke != null) {
      _stroke(stroke, sw);
      g
        ..drawEllipse(_x(cx), _y(cy), r, r)
        ..strokePath();
    }
  }

  void _path(List<PdfPoint> p, {bool close = false, bool smooth = false}) {
    g.moveTo(_x(p.first.x), _y(p.first.y));
    if (!smooth || p.length < 3) {
      for (final q in p.skip(1)) {
        g.lineTo(_x(q.x), _y(q.y));
      }
    } else {
      // Tekdüze kübik: noktaların dışına taşmaz.
      final n = p.length;
      final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].y - p[i].y) / math.max(1e-6, p[i + 1].x - p[i].x)];
      final m = List<double>.filled(n, 0);
      m[0] = d[0];
      m[n - 1] = d[n - 2];
      for (var i = 1; i < n - 1; i++) {
        m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]);
      }
      for (var i = 0; i < n - 1; i++) {
        final hx = (p[i + 1].x - p[i].x) / 3;
        g.curveTo(_x(p[i].x + hx), _y(p[i].y + m[i] * hx), _x(p[i + 1].x - hx), _y(p[i + 1].y - m[i + 1] * hx), _x(p[i + 1].x), _y(p[i + 1].y));
      }
    }
    if (close) g.closePath();
  }

  void poly(List<PdfPoint> p, {PdfColor? fill, PdfColor? stroke, double sw = 1.2, bool close = false, bool smooth = false, List<num>? dash}) {
    if (p.length < 2) return;
    if (fill != null) {
      g.setFillColor(fill);
      _path(p, close: true, smooth: smooth);
      g.fillPath();
    }
    if (stroke != null) {
      _stroke(stroke, sw, dash: dash);
      _path(p, close: close, smooth: smooth);
      g.strokePath();
      if (dash != null) g.setLineDashPattern();
    }
  }

  /// Eğrinin altını [base] hizasına kadar doldurur.
  void area(List<PdfPoint> p, double base, PdfColor fill, {bool smooth = true}) {
    if (p.length < 2) return;
    g.setFillColor(fill);
    _path(p, smooth: smooth);
    g
      ..lineTo(_x(p.last.x), _y(base))
      ..lineTo(_x(p.first.x), _y(base))
      ..closePath()
      ..fillPath();
  }

  /// Yolu kırpıp dikey/yatay geçişle boyar.
  void gradient(void Function(Pen p) path, double x, double y, double gw, double gh, List<PdfColor> colors, {List<double>? stops, bool horizontal = false}) {
    path(this);
    pw.LinearGradient(
      colors: colors,
      stops: stops,
      begin: horizontal ? pw.Alignment.centerLeft : pw.Alignment.topCenter,
      end: horizontal ? pw.Alignment.centerRight : pw.Alignment.bottomCenter,
    ).paint(ctx, PdfRect(_x(x), _y(y + gh), gw, gh));
  }

  /// SVG yolu: [vb] birimlik kutu [size]'a ölçeklenir.
  void svg(String d, double x, double y, double size, {double vb = 24, PdfColor? fill, PdfColor? stroke, double sw = 2, bool flip = false, bool evenOdd = false}) {
    final s = size / vb;
    g
      ..saveContext()
      ..setTransform(
        Matrix4.identity()
          ..setEntry(0, 0, flip ? -s : s)
          ..setEntry(1, 1, -s)
          ..setEntry(0, 3, _x(flip ? x + size : x))
          ..setEntry(1, 3, _y(y)),
      );
    if (fill != null) {
      g
        ..setFillColor(fill)
        ..drawShape(d)
        ..fillPath(evenOdd: evenOdd);
    }
    if (stroke != null) {
      _stroke(stroke, sw);
      g
        ..drawShape(d)
        ..strokePath();
    }
    g.restoreContext();
  }

  void icon(String name, double x, double y, double size, {required PdfColor color, double sw = 2, PdfColor? fill}) =>
      svg(defterIcons[name] ?? defterIcons['circle-dot']!, x, y, size, stroke: color, sw: sw, fill: fill);

  /// Döndürülmüş çizim: (cx, cy) çevresinde, derece (saat yönü artı).
  void rotated(double cx, double cy, double deg, void Function() body) {
    final a = -deg * math.pi / 180;
    final m = Matrix4.identity()
      ..translateByDouble(_x(cx), _y(cy), 0, 1)
      ..rotateZ(a)
      ..translateByDouble(-_x(cx), -_y(cy), 0, 1);
    g
      ..saveContext()
      ..setTransform(m);
    body();
    g.restoreContext();
  }

  double sw(String s, double size, {bool script = false}) => k.face(script).width(ctx, k.safe(ctx, s, script), size);

  /// Taban çizgisi [y]'de tek satır yazı.
  void str(String s, double x, double y, Ts st) {
    if (s.isEmpty) return;
    final t = k.safe(ctx, s, st.script).replaceAll('\u00a0', ' ');
    final f = k.face(st.script).of(ctx);
    g.setFillColor(st.color);
    if (st.bold) {
      // Kalem kalınlığı ve çizim kipi sonraki yazılara taşmasın.
      g.saveContext();
      _stroke(st.color, st.size * .034);
      g
        ..drawString(f, st.size, t, _x(x), _y(y), mode: PdfTextRenderingMode.fillAndStroke)
        ..restoreContext();
    } else {
      g.drawString(f, st.size, t, _x(x), _y(y));
    }
  }

  /// Kısa yazı: [align] 0 sol, 1 orta, 2 sağ. [y] taban çizgisi.
  void text(String s, double x, double y, {double size = 8.5, PdfColor? color, bool script = false, bool bold = false, int align = 0, PdfColor? hl, PdfColor? halo}) {
    Kit.said?.add(s);
    final tw = sw(s, size, script: script);
    final x0 = align == 1 ? x - tw / 2 : (align == 2 ? x - tw : x);
    if (halo != null) rect(x0 - 1.5, y - size * .78, tw + 3, size * 1.02, fill: halo, r: 1.5);
    if (hl != null) highlight(x0, y, tw, size, hl);
    str(s, x0, y, Ts(size, color ?? ink, script: script, bold: bold));
  }

  /// Fosforlu kalem izi: yazının arkasında, kenarları hafif düzensiz.
  void highlight(double x, double base, double tw, double size, PdfColor c) {
    final r = Rnd((x * 7 + base * 13 + tw * 3).round());
    final t = base - size * .74, b = base + size * .2;
    double j(double a) => (r.next() - .5) * a;
    final l = x - size * .14, e = x + tw + size * .14;
    g
      ..setFillColor(c)
      ..moveTo(_x(l + j(1.2)), _y(t + j(1.4) + .6))
      ..curveTo(_x(l + tw * .3), _y(t + j(1.6)), _x(l + tw * .6), _y(t + j(1.6)), _x(e + j(1.2)), _y(t + j(1.2)))
      ..lineTo(_x(e + j(1.6)), _y(b + j(1.2)))
      ..curveTo(_x(l + tw * .6), _y(b + j(1.6)), _x(l + tw * .3), _y(b + j(1.6)), _x(l + j(1.4)), _y(b + j(1.4)))
      ..closePath()
      ..fillPath();
  }

  /// Elle çekilmiş altı çizgi.
  void underline(double x, double y, double uw, {required PdfColor color, double sw = .9}) {
    final r = Rnd((x * 5 + y * 11).round());
    _stroke(color, sw);
    g
      ..moveTo(_x(x), _y(y + (r.next() - .5) * .8))
      ..curveTo(_x(x + uw * .35), _y(y + (r.next() - .5) * 1.4), _x(x + uw * .7), _y(y + (r.next() - .5) * 1.4), _x(x + uw), _y(y + (r.next() - .5) * .8))
      ..strokePath();
  }

  /// Dalgalı başlık çizgisi (kalın uçlu kalem).
  void swash(double x, double y, double uw, PdfColor c, {double sw = 2.4}) {
    _stroke(c, sw);
    g
      ..moveTo(_x(x), _y(y + 1.2))
      ..curveTo(_x(x + uw * .28), _y(y - 1.8), _x(x + uw * .62), _y(y + 2.2), _x(x + uw), _y(y - .8))
      ..strokePath();
  }

  /// Elle çizilmiş ok: (x1,y1) → (x2,y2), [bend] eğrilik (artı: gidişe göre sola).
  void arrow(double x1, double y1, double x2, double y2, PdfColor c, {double bend = .25, double sw = 1.1, double head = 4.6}) {
    final dx = x2 - x1, dy = y2 - y1;
    final cx = (x1 + x2) / 2 + dy * bend, cy = (y1 + y2) / 2 - dx * bend;
    _stroke(c, sw);
    g
      ..moveTo(_x(x1), _y(y1))
      ..curveTo(_x(x1 + (cx - x1) * 2 / 3), _y(y1 + (cy - y1) * 2 / 3), _x(x2 + (cx - x2) * 2 / 3), _y(y2 + (cy - y2) * 2 / 3), _x(x2), _y(y2))
      ..strokePath();
    final a = math.atan2(y2 - cy, x2 - cx);
    for (final s in const [.48, -.48]) {
      g
        ..moveTo(_x(x2), _y(y2))
        ..lineTo(_x(x2 - head * math.cos(a + s)), _y(y2 - head * math.sin(a + s)))
        ..strokePath();
    }
  }

  void link(String dest, double x, double y, double lw, double lh) {
    if (k.hasDest?.call(dest) ?? true) pw.AnnotationLink(dest).build(ctx, PdfRect(_x(x), _y(y + lh), lw, lh));
  }

  /// Alt kalem: kutunun içinde yeni sol üst köşe.
  Pen at(double x, double y, double nw, double nh) => Pen(k, ctx, nw, nh, ox: _x(x), oy: _y(y + nh));
}

/// Tekrarlanabilir rastgele sayı (aynı veriden hep aynı çizim çıkar).
class Rnd {
  Rnd(int seed) : _s = (seed * 2654435761) & 0x7fffffff;
  int _s;
  double next() {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return _s / 0x7fffffff;
  }
}

/// Çizim kutusu: boyutu verilir ya da üst kutuya uyar.
class Draw extends pw.Widget {
  Draw(this.k, this.fn, {this.w, this.h});
  final Kit k;
  final void Function(Pen p) fn;
  final double? w, h;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final ww = w ?? (constraints.hasBoundedWidth ? constraints.maxWidth : 0);
    final hh = h ?? (constraints.hasBoundedHeight ? constraints.maxHeight : 0);
    box = PdfRect.fromPoints(PdfPoint.zero, constraints.constrain(PdfPoint(ww, hh)));
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    context.canvas.saveContext();
    fn(Pen(k, context, box!.width, box!.height, ox: box!.left, oy: box!.bottom));
    context.canvas.restoreContext();
  }
}

/// Kutu zemini: düz gölge, dolgu, çerçeve, başlık şeridi, bant.
class CardDeco extends pw.BoxDecoration {
  const CardDeco(this.k, {this.fillColor, this.line, this.lw = 1, this.r = 7, this.shadow = true, this.head, this.headH = 0, this.tape, this.fold, this.dashed = false, this.under});
  final Kit k;
  final PdfColor? fillColor, line, head, tape, fold;
  final double lw, r, headH;
  final bool shadow, dashed;
  final void Function(Pen p)? under;

  @override
  void paint(pw.Context context, PdfRect box, [pw.PaintPhase phase = pw.PaintPhase.all]) {
    if (phase == pw.PaintPhase.foreground) return;
    final p = Pen(k, context, box.width, box.height, ox: box.left, oy: box.bottom);
    if (shadow) p.alpha(.09, () => p.rect(1.3, 2.1, p.w, p.h, fill: hx(0x1E3357), r: r));
    if (fold == null) {
      if (fillColor?.alpha != 0) p.rect(0, 0, p.w, p.h, fill: fillColor ?? white, r: r);
    } else {
      // Yapışkan not: sağ alt köşesi kıvrık.
      const c = 13.0;
      p
        ..poly([PdfPoint(0, 0), PdfPoint(p.w, 0), PdfPoint(p.w, p.h - c), PdfPoint(p.w - c, p.h), PdfPoint(0, p.h)], fill: fillColor)
        ..poly([PdfPoint(p.w, p.h - c), PdfPoint(p.w - c, p.h - c), PdfPoint(p.w - c, p.h)], fill: fold);
    }
    under?.call(p);
    if (head != null) p.corners(0, 0, p.w, headH, r, r, 0, 0, head!);
    if (line != null) p.rect(0, 0, p.w, p.h, stroke: line, sw: lw, r: r, dash: dashed ? const [3, 2.6] : null);
    if (tape != null) {
      p.rotated(p.w / 2, 0, -2.2, () => p.alpha(.62, () => p.rect(p.w / 2 - 23, -6, 46, 12.5, fill: tape)));
    }
  }
}

// ---------------------------------------------------------------------------
// Takım
// ---------------------------------------------------------------------------

/// Üstten dizilen sütun. Hazır sütun bileşeni, boy bir tüy kadar yetmeyince sondaki satırı sessizce atıyor;
/// bu hiçbir şeyi atmaz, taşmayı [Kit.audit]'e yazar.
class VCol extends pw.MultiChildWidget {
  VCol(this.k, List<pw.Widget> children, {this.fill = false}) : super(children: children);
  final Kit k;
  final bool fill;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final w = constraints.maxWidth;
    var used = 0.0, flex = 0;
    for (final c in children) {
      if (c is pw.Flexible && c.flex > 0) {
        flex += c.flex;
      } else {
        c.layout(context, pw.BoxConstraints(minWidth: w, maxWidth: w), parentUsesSize: true);
        used += c.box!.height;
      }
    }
    final bound = constraints.hasBoundedHeight;
    final free = bound ? math.max(0.0, constraints.maxHeight - used) : 0.0;
    if (flex > 0) {
      for (final c in children) {
        if (c is! pw.Flexible || c.flex <= 0) continue;
        final h = free * c.flex / flex;
        c.layout(context, pw.BoxConstraints(minWidth: w, maxWidth: w, minHeight: h, maxHeight: h), parentUsesSize: true);
      }
    }
    final total = used + (flex > 0 ? free : 0);
    if (bound && used > constraints.maxHeight + .6) Kit.audit?.add('sütun ${(used - constraints.maxHeight).toStringAsFixed(1)} pt taştı');
    final h = constraints.constrainHeight(fill && bound ? constraints.maxHeight : total);
    var y = h;
    for (final c in children) {
      y -= c.box!.height;
      c.box = PdfRect.fromPoints(PdfPoint(0, y), c.box!.size);
    }
    box = PdfRect.fromPoints(PdfPoint.zero, PdfPoint(w, h));
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final m = Matrix4.identity()..translateByDouble(box!.left, box!.bottom, 0, 1);
    context.canvas
      ..saveContext()
      ..setTransform(m);
    for (final c in children) {
      c.paint(context);
    }
    context.canvas.restoreContext();
  }
}

class Kit {
  /// Dizgi denetimi: testte açılır; taşan ya da sığmayan parçaları toplar.
  static List<String>? audit;

  /// Testler için: sayfalara yazılan bütün metinler (null iken kayıt tutulmaz).
  static List<String>? said;

  /// [hand] verilirse gövde ve başlık el yazısı olur; yoksa düz yazı tipine döner.
  Kit({required ByteData body, required ByteData script, bool hand = true}) : _body = Face(body, hand ? .661 : .70), _script = Face(script, hand ? .60 : .70);
  final Face _body, _script;

  Face face(bool script) => script ? _script : _body;

  /// Bağlantının hedefi bu defterde var mı (olmayan bölüme bağlantı konmaz).
  bool Function(String dest)? hasDest;
  final PdfColor linkInk = hx(0x1B5FC1);

  final Map<String, String> _safe = {};

  /// Yazı tipinde olmayan karakterleri en yakınına çevirir, yoksa atar (emoji, ok...).
  String safe(pw.Context c, String s, bool script) {
    final key = script ? 's$s' : 'b$s';
    final hit = _safe[key];
    if (hit != null) return hit;
    final f = face(script).of(c);
    const swap = {
      '→': '>', '←': '<', '⇒': '>', '✓': '+', '✔': '+', '•': '·', '−': '–', '‑': '-', '\u2009': ' ', '\u202f': ' ', '\u2007': ' ', '′': "'", '″': '"',
      'ʼ': '’', '❯': '>', '×': 'x', '₺': 'TL',
    };
    final b = StringBuffer();
    for (final r in s.runes) {
      if (f.isRuneSupported(r)) {
        b.writeCharCode(r);
      } else {
        final ch = String.fromCharCode(r);
        b.write(swap[ch] ?? '');
      }
    }
    return _safe[key] = b.toString();
  }

  // ---- metin ----
  Txt t(String s, {double size = 10.8, PdfColor? c, bool bold = false, int align = 0, double lh = 1.32, int? max, bool balance = true, bool fill = false}) =>
      Txt(this, s, Ts(size, c ?? ink, bold: bold), align: align, lh: lh, maxLines: max, balance: balance, fill: fill);

  Txt h(String s, {double size = 20, PdfColor? c, int align = 0, double lh = 1.06, int? max}) =>
      Txt(this, s, Ts(size, c ?? ink, script: true), align: align, lh: lh, maxLines: max);

  pw.Widget ico(String name, {double size = 13, PdfColor? c, double sw = 2, PdfColor? fill}) =>
      Draw(this, (p) => p.icon(name, 0, 0, size, color: c ?? ink, sw: sw, fill: fill), w: size, h: size);

  /// Yuvarlak zeminde simge.
  pw.Widget dotIcon(String name, {double d = 20, required PdfColor bg, PdfColor c = white, double sw = 2.2}) => Draw(
    this,
    (p) => p
      ..circle(d / 2, d / 2, d / 2, fill: bg)
      ..icon(name, d * .22, d * .22, d * .56, color: c, sw: sw),
    w: d,
    h: d,
  );

  pw.Widget pill(String s, {required PdfColor bg, PdfColor? c, String? icon, double size = 9.2, PdfColor? line}) => pw.Container(
    padding: pw.EdgeInsets.fromLTRB(icon == null ? 6.5 : 5, 1.4, 6.5, 1.4),
    decoration: CardDeco(this, fillColor: bg, line: line, lw: .8, r: 20, shadow: false),
    child: pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        if (icon != null) ...[ico(icon, size: size * 1.02, c: c, sw: 2.3), pw.SizedBox(width: 3)],
        t(s, size: size, c: c, lh: 1.3),
      ],
    ),
  );

  /// Kart. [h] verilirse o yükseklikte; içerik üstten dizilir.
  pw.Widget card(
    pw.Widget child, {
    double? h,
    PdfColor? fill,
    PdfColor? line,
    double lw = 1,
    double r = 7,
    bool shadow = true,
    bool dashed = false,
    pw.EdgeInsets pad = const pw.EdgeInsets.fromLTRB(11, 9, 11, 9),
    PdfColor? tape,
    PdfColor? fold,
  }) => pw.Container(
    height: h,
    padding: pad,
    decoration: CardDeco(this, fillColor: fill, line: line ?? hair, lw: lw, r: r, shadow: shadow, tape: tape, fold: fold, dashed: dashed),
    child: child,
  );

  /// Renkli başlık şeritli kart.
  pw.Widget headCard(
    String title,
    pw.Widget child, {
    required PdfColor color,
    String? sub,
    String? icon,
    double? h,
    double headH = 22,
    PdfColor? fill,
    pw.EdgeInsets pad = const pw.EdgeInsets.fromLTRB(11, 8, 11, 9),
  }) => pw.Container(
    height: h,
    decoration: CardDeco(this, fillColor: fill, line: color, lw: 1, r: 7, head: color, headH: headH),
    child: VCol(
      this,
      fill: h != null,
      [
        pw.SizedBox(
          height: headH,
          child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10),
            child: pw.Row(
              children: [
                if (icon != null) ...[ico(icon, size: 12.5, c: white, sw: 2.2), pw.SizedBox(width: 6)],
                this.h(title, size: 15.5, c: white, lh: 1),
                pw.SizedBox(width: 8),
                pw.Expanded(child: sub == null ? pw.SizedBox() : t(sub, size: 9.2, c: mix(color, white, .82), max: 1)),
              ],
            ),
          ),
        ),
        if (h == null) pw.Padding(padding: pad, child: child) else pw.Expanded(child: pw.Padding(padding: pad, child: child)),
      ],
    ),
  );

  /// Blok başlığı: simge, el yazısı başlık, sağda açıklama.
  pw.Widget title(String s, {required PdfColor c, String? icon, String? right, double size = 19}) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      if (icon != null) ...[ico(icon, size: size * .78, c: c, sw: 2.2), pw.SizedBox(width: 6)],
      h(s, size: size, c: c, lh: 1.08),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: right == null ? Draw(this, (p) => p.line(0, p.h / 2 + 1, p.w, p.h / 2 + 1, mix(c, white, .72), sw: .7), h: size) : t(right, size: 9.4, c: ink2, align: 2, max: 1),
      ),
    ],
  );

  /// Madde: simge/nokta + yazı.
  pw.Widget bullet(String s, {PdfColor? dot, String? icon, double size = 10.8, PdfColor? c, double gap = 4.5, double lh = 1.3}) => pw.Padding(
    padding: pw.EdgeInsets.only(bottom: gap),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Padding(
          padding: pw.EdgeInsets.only(top: size * (icon == null ? .46 : .17)),
          child: icon == null
              ? Draw(this, (p) => p.circle(2.2, 2.2, 2.2, fill: dot ?? ink2), w: 4.4, h: 4.4)
              : ico(icon, size: size * 1.0, c: dot ?? ink2, sw: 2.4),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(child: t(s, size: size, c: c, lh: lh)),
      ],
    ),
  );

  /// İşaretlenecek kutucuk.
  pw.Widget box({double s = 9.5, PdfColor? c}) => Draw(this, (p) => p.rect(.5, .5, s - 1, s - 1, fill: white, stroke: c ?? faint, sw: .9, r: 2), w: s, h: s);

  pw.Widget todo(String s, {PdfColor? c, double size = 10.8, double gap = 5}) => pw.Padding(
    padding: pw.EdgeInsets.only(bottom: gap),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Padding(padding: pw.EdgeInsets.only(top: size * .2), child: box(s: size * .92, c: c)),
        pw.SizedBox(width: 6),
        pw.Expanded(child: t(s, size: size, lh: 1.3)),
      ],
    ),
  );

  /// Oran çubuğu: [ratio] 0–1, [mark] hedef işareti.
  pw.Widget meter(double ratio, PdfColor c, {double h = 7, double? mark, PdfColor? track}) => Draw(this, (p) {
    p.rect(0, 0, p.w, p.h, fill: track ?? mix(c, white, .80), r: p.h / 2);
    final v = ratio.clamp(0.0, 1.0);
    if (v > 0) p.rect(0, 0, math.max(p.h, p.w * v), p.h, fill: c, r: p.h / 2);
    if (mark != null) p.line(p.w * mark.clamp(0.0, 1.0), -2.2, p.w * mark.clamp(0.0, 1.0), p.h + 2.2, ink, sw: 1.3);
  }, h: h);

  /// Sütunlar arası eşit boşlukla yan yana kartlar; [h] verilirse hepsi o yükseklikte.
  pw.Widget cols(List<pw.Widget> children, {double gap = gu, List<int>? flex, double? h}) {
    final row = pw.Row(
      crossAxisAlignment: h == null ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) pw.SizedBox(width: gap),
          pw.Expanded(flex: flex?[i] ?? 1, child: children[i]),
        ],
      ],
    );
    return h == null ? row : pw.SizedBox(height: h, child: row);
  }

  /// Tek satırlık büyük yazı: dar yerde küçülür, alta kaymaz.
  pw.Widget big(String s, {required double size, PdfColor? c, double lh = 1.02, String? icon}) => Draw(this, (p) {
    final x = icon == null ? 0.0 : size * .55 + 5;
    final fs = math.min(size, size * (p.w - x) / math.max(1, p.sw(s, size, script: true)));
    if (icon != null) p.icon(icon, 0, (p.h - size * .55) / 2, size * .55, color: c ?? ink, sw: 2);
    p.text(s, x, (p.h + size * .6) / 2, size: fs, color: c ?? ink, script: true);
  }, h: size * lh);

  /// Üstten dizilen kolon; [h] verilirse o yüksekliği doldurur.
  pw.Widget col(List<pw.Widget> children, {double? h}) {
    final c = VCol(this, children, fill: h != null);
    return h == null ? c : pw.SizedBox(height: h, child: c);
  }

  /// Dizgi sıklığı: 0 rahat, 1–2 sıkı (bölüm bir sayfa az tutsun diye).
  int dense = 0;

  /// Tablo satırı: rahat dizgide 1,5 kare, sıkıda 1,25.
  double get rowH => (dense == 0 ? 1.5 : 1.25) * gu;

  /// Boyu bloğa göre uzayan parça: ölçerken [base], yerleşince kalan boşluk.
  pw.Widget grow(double? h, double base, pw.Widget child) => h == null ? pw.SizedBox(height: base * const [1, .88, .76][dense], child: child) : pw.Expanded(child: child);

  pw.Widget gap(double v) => pw.SizedBox(height: v);
}
