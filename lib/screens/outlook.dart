import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../goal.dart' show fmtRank, fmtH;
import '../models.dart';
import '../projections.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'goal_screen.dart' show atlasNetsFor;

const _amber = Color(0xFFF59E0B);
const _gold = Color(0xFFFBBF24);

Color verdictColor(Palette p, int level) => switch (level) {
      3 => p.success,
      2 => const Color(0xFF84CC16),
      1 => _amber,
      _ => p.danger,
    };

String _pct(double v) => '%${(v * 100).round()}';
String _n(double v) => v.toStringAsFixed(v.abs() >= 10 ? 0 : 1).replaceAll('.', ',');

// ---------------------------------------------------------------------------
// Hız göstergesi (yarım daire)
// ---------------------------------------------------------------------------

class Gauge extends StatelessWidget {
  const Gauge({super.key, required this.value, required this.color, required this.label, this.sub, this.size = 130, this.marks = const [.5, .7, .85]});
  final double value;
  final Color color;
  final String label;
  final String? sub;
  final double size;
  final List<double> marks;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: size,
      height: size * .62,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(
          painter: _GaugePainter(v, color, p.border, p.muted, marks, [p.danger, _amber, const Color(0xFF84CC16), p.success]),
          child: Align(
            alignment: const Alignment(0, 1),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: TextStyle(fontSize: size * .17, fontWeight: FontWeight.w900, color: color, height: 1)),
              if (sub != null) Text(sub!, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.v, this.color, this.track, this.tick, this.marks, this.zones);
  final double v;
  final Color color, track, tick;
  final List<double> marks;
  final List<Color> zones;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width / 2, size.height) - 8;
    final c = Offset(size.width / 2, size.height - 4);
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = r * .16;
    // Bölgeler (soluk)
    final edges = [0.0, ...marks, 1.0];
    for (var i = 0; i < edges.length - 1 && i < zones.length; i++) {
      canvas.drawArc(
        rect,
        math.pi + math.pi * edges[i],
        math.pi * (edges[i + 1] - edges[i]),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = zones[i].withValues(alpha: .22),
      );
    }
    canvas.drawArc(
      rect,
      math.pi,
      math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    // Uçta topuz
    final a = math.pi + math.pi * v;
    final tip = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(tip, stroke * .75, Paint()..color = color);
    canvas.drawCircle(tip, stroke * .35, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _GaugePainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------------------
// Küçük çizgi grafik (oturum oturum doğru oranı)
// ---------------------------------------------------------------------------

class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.target, this.height = 70});
  final List<double> values;
  final Color color;
  final double? target;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: height,
      child: CustomPaint(size: Size.infinite, painter: _SparkPainter(values, color, target, p.border, p.faint)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color, this.target, this.grid, this.faint);
  final List<double> v;
  final Color color, grid, faint;
  final double? target;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 4, w = size.width;
    double y(double x) => 2 + h * (1 - x.clamp(0, 1));
    canvas.drawLine(Offset(0, y(0)), Offset(w, y(0)), Paint()..color = grid);
    if (target != null) {
      final dy = y(target!);
      for (var x = 0.0; x < w; x += 8) {
        canvas.drawLine(Offset(x, dy), Offset(math.min(w, x + 4), dy), Paint()
          ..color = _gold
          ..strokeWidth = 1.2);
      }
    }
    if (v.isEmpty) return;
    final step = v.length == 1 ? 0.0 : w / (v.length - 1);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final o = Offset(v.length == 1 ? w / 2 : step * i, y(v[i]));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = color);
    for (var i = 0; i < v.length; i++) {
      canvas.drawCircle(Offset(v.length == 1 ? w / 2 : step * i, y(v[i])), i == v.length - 1 ? 4 : 2.6, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------------------
// Konu kartı: son N soru + bitirirsen
// ---------------------------------------------------------------------------

/// Konu listesinde küçük renkli etiket: son 25 soruda doğru oranın.
Widget? topicAccTag(BuildContext context, String topicId) {
  final s = AppScope.of(context);
  final a = recentAccuracy(s, topicId, 25);
  if (a.questions < 5) return null;
  final (name, lv) = accVerdict(a.acc!);
  return Tag('${_pct(a.acc!)} $name', color: verdictColor(Palette.of(context), lv));
}

class TopicOutlookCard extends StatefulWidget {
  const TopicOutlookCard({super.key, required this.topic});
  final Topic topic;

  @override
  State<TopicOutlookCard> createState() => _TopicOutlookCardState();
}

class _TopicOutlookCardState extends State<TopicOutlookCard> {
  int n = 25;
  double target = .85;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t = widget.topic;
    final a = recentAccuracy(s, t.id, n);
    final acc = a.acc;
    final (vName, vLv) = acc == null ? ('Veri yok', -1) : accVerdict(acc);
    final vc = acc == null ? p.faint : verdictColor(p, vLv);
    final o = topicOutlook(s, t, targetAcc: target);
    final perExam = o.perExam;

    Widget head(String x) => Text(x, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6));

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: acc == null ? null : vc.withValues(alpha: .5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: head('BU KONUDA NE DURUMDASIN')),
          for (final k in const [10, 25, 50])
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ChoiceChip(
                label: Text('son $k'),
                selected: n == k,
                visualDensity: VisualDensity.compact,
                labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                onSelected: (_) => setState(() => n = k),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Gauge(value: acc ?? 0, color: vc, label: acc == null ? '—' : _pct(acc), sub: vName, size: 128),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                acc == null
                    ? 'Soru çözüp doğru/yanlış girdikçe dolar.'
                    : 'Son ${a.questions.round()} soru: ${a.correct.round()} D • ${a.wrong.round()} Y'
                        '${a.questions - a.correct - a.wrong >= 1 ? ' • ${(a.questions - a.correct - a.wrong).round()} B' : ''}',
                style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Sparkline(values: a.sessions, color: vc, target: .85, height: 54),
              Text('oturum oturum • sarı çizgi %85', style: TextStyle(fontSize: 10.5, color: p.faint)),
            ]),
          ),
        ]),
        const Divider(height: 22),
        Row(children: [
          Expanded(child: head('BİTİRİRSEN')),
          Text('hedef doğru ', style: TextStyle(color: p.muted, fontSize: 12)),
          Text(_pct(target), style: TextStyle(fontWeight: FontWeight.w900, color: p.accent)),
        ]),
        Slider(
          value: target,
          min: .5,
          max: 1,
          divisions: 10,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            setState(() => target = v);
          },
        ),
        // YKS'de bu konudan çıkan sorular: kutular, dolu = doğru yaparsın
        Row(children: [
          Text('YKS\'de yılda ~${_n(perExam)} soru', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(o.compiled ? '(çıkmış sorular)' : '(tahmin)', style: TextStyle(color: p.faint, fontSize: 11)),
          ),
        ]),
        const SizedBox(height: 6),
        _QuestionBoxes(total: perExam, now: o.correctNow, target: o.correctTarget),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Compare(label: 'Bu konudan net', now: _n(o.netNow), then: _n(o.netTarget), up: o.gain >= 0)),
          const SizedBox(width: 8),
          Expanded(
            child: o.rankNow == null
                ? _Compare(label: 'Sıralama', now: '—', then: 'deneme gir', up: true)
                : _Compare(label: 'Sıralama', now: fmtRank(o.rankNow!), then: fmtRank(o.rankTarget!), up: o.people > 0),
          ),
        ]),
        if (o.people > 0) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: p.success.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              Icon(Icons.trending_up_rounded, color: p.success, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Bugün girsen ~${fmtRank(o.people)} kişinin önüne geçersin',
                    style: TextStyle(color: p.success, fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Şu an: ${_pct(o.nowAcc)} ${o.nowFromOwn ? '(son 50 sorun)' : '(deneme/ders ortalamandan tahmin)'} • son denemen + bu konu. Kaba tahmin.',
          style: TextStyle(color: p.faint, fontSize: 10.5),
        ),
      ]),
    );
  }
}

class _QuestionBoxes extends StatelessWidget {
  const _QuestionBoxes({required this.total, required this.now, required this.target});
  final double total, now, target;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = math.max(1, total.ceil());
    final scale = n > 20 ? n / 20 : 1.0; // çok soruluysa kutu başına birden fazla soru
    final boxes = (n / scale).ceil();
    Widget box(double fillNow, double fillT) => Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: p.border)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            FractionallySizedBox(widthFactor: fillT.clamp(0, 1), child: Container(color: p.success.withValues(alpha: .35))),
            FractionallySizedBox(widthFactor: fillNow.clamp(0, 1), child: Container(color: p.success)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (var i = 0; i < boxes; i++) box(now / scale - i, target / scale - i),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Container(width: 10, height: 10, color: p.success),
        Text(' şu an ~${_n(now)} doğru   ', style: TextStyle(fontSize: 11, color: p.muted)),
        Container(width: 10, height: 10, color: p.success.withValues(alpha: .35)),
        Text(' bitirince ~${_n(target)} doğru', style: TextStyle(fontSize: 11, color: p.muted)),
        if (scale > 1) Text('  (1 kutu ≈ ${_n(scale)} soru)', style: TextStyle(fontSize: 11, color: p.faint)),
      ]),
    ]);
  }
}

class _Compare extends StatelessWidget {
  const _Compare({required this.label, required this.now, required this.then, required this.up});
  final String label, now, then;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(children: [
            Text(now, style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 15)),
            Icon(Icons.arrow_forward_rounded, size: 16, color: up ? p.success : p.danger),
            Text(then, style: TextStyle(color: up ? p.success : p.danger, fontWeight: FontWeight.w900, fontSize: 17)),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Günlük saat → hedef sıralaman (çizgi grafik)
// ---------------------------------------------------------------------------

class HoursOutlookPanel extends StatelessWidget {
  const HoursOutlookPanel({super.key, required this.minutes, this.compact = false});
  final int minutes;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = s.settings.goal;
    if (g == null) return const SizedBox.shrink();
    final o = hoursOutlook(s, atlasNets: atlasNetsFor(g));
    if (o == null) return const SizedBox.shrink();
    final h = minutes / 60;
    final ok = h >= o.needH - 0.01;
    final c = ok ? p.success : (h >= o.needH * .75 ? _amber : p.danger);
    final at = o.at(h);
    final atNeed = o.at(o.needH);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: .45))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.flag_rounded, color: p.accent, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text('${g.program} • ilk ${fmtRank(g.rank)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Gauge(
            value: (h / (o.needH * 1.5)).clamp(0, 1),
            color: c,
            label: fmtH(h),
            sub: ok ? 'yeterli' : '${fmtH(o.needH - h)} eksik',
            size: 120,
            marks: const [.5, .6667, .8],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hedefin için günde ${fmtH(o.needH)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              if (o.fullNeedH > o.needH + .05)
                Text('(şimdilik; son düzlükte ${fmtH(o.fullNeedH)})', style: TextStyle(color: p.faint, fontSize: 11)),
              const SizedBox(height: 4),
              if (at != null) ...[
                Text('Bu saatle sınavda:', style: TextStyle(color: p.muted, fontSize: 12)),
                Text('~${fmtRank(at.$1)}. sıra', style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 18)),
                Text('TYT ${at.$2.round()} • AYT ${at.$3.round()} net', style: TextStyle(color: p.muted, fontSize: 12)),
              ] else
                Text('Deneme girince saatine göre tahmini sıralaman çıkar.', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
        ]),
        if (o.hasRank && !compact) ...[
          const SizedBox(height: 8),
          SizedBox(height: 96, child: CustomPaint(size: Size.infinite, painter: _HoursPainter(o, h, c, p.border, p.muted, p.accent))),
          const SizedBox(height: 2),
          Text(
            'Yatay: günlük saat • dikey: tahmini sıra (yukarısı daha iyi). Mor kesik çizgi hedef sıran. '
            '${atNeed == null ? '' : 'Günde ${fmtH(o.needH)} → ~${fmtRank(atNeed.$1)}. '}Kaba tahmin.',
            style: TextStyle(color: p.faint, fontSize: 10.5),
          ),
        ],
      ]),
    );
  }
}

class _HoursPainter extends CustomPainter {
  _HoursPainter(this.o, this.h, this.c, this.grid, this.text, this.accent);
  final HoursOutlook o;
  final double h;
  final Color c, grid, text, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = o.curve;
    final x0 = pts.first.$1, x1 = pts.last.$1;
    final ranks = [for (final e in pts) math.log(e.$2.toDouble()), math.log(o.goalRank.toDouble())];
    final lo = ranks.reduce(math.min), hi = ranks.reduce(math.max);
    const left = 4.0, bottom = 14.0;
    final w = size.width - left, hgt = size.height - bottom;
    double px(double x) => left + w * (x - x0) / (x1 - x0);
    double py(int r) => hi == lo ? hgt / 2 : 4 + (hgt - 8) * (math.log(r.toDouble()) - lo) / (hi - lo);
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var x = 1; x <= x1; x++) {
      canvas.drawLine(Offset(px(x.toDouble()), hgt), Offset(px(x.toDouble()), hgt + 3), Paint()..color = grid);
      if (x.isOdd || x == 8) {
        tp.text = TextSpan(text: '${x}s', style: TextStyle(color: text, fontSize: 9.5));
        tp.layout();
        tp.paint(canvas, Offset(px(x.toDouble()) - tp.width / 2, hgt + 2));
      }
    }
    canvas.drawLine(Offset(left, hgt), Offset(size.width, hgt), Paint()..color = grid);
    // Hedef sıra çizgisi
    final gy = py(o.goalRank);
    for (var x = left; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, gy), Offset(math.min(size.width, x + 4), gy), Paint()
        ..color = accent
        ..strokeWidth = 1.3);
    }
    tp.text = TextSpan(text: 'hedef ${fmtRank(o.goalRank)}', style: TextStyle(color: accent, fontSize: 9.5, fontWeight: FontWeight.w700));
    tp.layout();
    tp.paint(canvas, Offset(size.width - tp.width - 2, gy - tp.height - 1));
    // Gereken saat
    final nx = px(o.needH);
    canvas.drawLine(Offset(nx, 0), Offset(nx, hgt), Paint()
      ..color = accent.withValues(alpha: .35)
      ..strokeWidth = 1);
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o2 = Offset(px(pts[i].$1), py(pts[i].$2));
      i == 0 ? path.moveTo(o2.dx, o2.dy) : path.lineTo(o2.dx, o2.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = text);
    final at = o.at(h);
    if (at != null) {
      final m = Offset(px(h.clamp(x0, x1)), py(at.$1));
      canvas.drawCircle(m, 7, Paint()..color = c.withValues(alpha: .3));
      canvas.drawCircle(m, 4.5, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(covariant _HoursPainter o2) => o2.h != h || o2.c != c;
}

// ---------------------------------------------------------------------------
// Yıldızlar (sağ üst köşe)
// ---------------------------------------------------------------------------

class StarBadge extends StatelessWidget {
  const StarBadge({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = weekStars(s);
    final n = r.stars;
    return Tooltip(
      message: 'Haftalık yıldızların',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showStarsSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: n == 6 ? p.danger.withValues(alpha: .18) : p.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: n == 6 ? p.danger : p.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 1; i <= 6; i++)
              Icon(
                i <= n ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: i <= n ? (n == 6 ? p.danger : _gold) : p.muted,
              ),
          ]),
        ),
      ),
    );
  }
}

Future<void> showStarsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: const _StarsSheet()),
    );

class _StarsSheet extends StatelessWidget {
  const _StarsSheet();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = weekStars(s);
    final n = r.stars;
    const tags = ['', 'Polis seni fark etti', 'Arıyorlar', 'Peşindeler', 'Helikopter havada', 'GTA V sınırı: ordu', 'GTA VI: ÖLÜM'];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (_, ctl) => ListView(
        controller: ctl,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Center(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 1; i <= 6; i++)
                Icon(i <= n ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 40, color: i <= n ? (n == 6 ? p.danger : _gold) : p.faint.withValues(alpha: .5)),
            ]),
          ),
          const SizedBox(height: 6),
          Text(
            n == 0 ? 'Henüz yıldız yok' : '$n yıldız • ${tags[n]}',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: n == 6 ? p.danger : p.text),
          ),
          Text(
            'Son 7 gün (${r.from.day}.${r.from.month} – ${r.to.day}.${r.to.month}). Her yıldız bir öncekini ister; 6. yıldız ölüm seviyesi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          for (final l in r.levels) _LevelTile(level: l, earned: l.star <= n, isNext: l.star == n + 1),
        ],
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({required this.level, required this.earned, required this.isNext});
  final StarLevel level;
  final bool earned, isNext;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final death = level.star == 6;
    final c = earned ? (death ? p.danger : _gold) : (isNext ? p.accent : p.faint);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isNext || earned ? c.withValues(alpha: .6) : p.border, width: isNext ? 1.6 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var i = 0; i < level.star; i++) Icon(earned ? Icons.star_rounded : Icons.star_outline_rounded, size: 16, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(level.name, style: TextStyle(fontWeight: FontWeight.w900, color: death ? p.danger : p.text)),
          ),
          if (earned) Icon(Icons.check_circle_rounded, color: p.success, size: 20) else if (isNext) Tag('sıradaki', color: p.accent),
        ]),
        const SizedBox(height: 6),
        for (final ch in level.checks)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(children: [
              Icon(ch.ok ? Icons.check_rounded : Icons.close_rounded, size: 16, color: ch.ok ? p.success : p.faint),
              const SizedBox(width: 6),
              SizedBox(
                width: 84,
                child: Text('${ch.valueText}/${ch.targetText}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: ch.ok ? p.success : p.text)),
              ),
              Expanded(child: Text(ch.label, style: TextStyle(fontSize: 12.5, color: p.muted))),
              SizedBox(width: 54, child: Bar(value: ch.ratio, color: ch.ok ? p.success : c, height: 5)),
            ]),
          ),
      ]),
    );
  }
}
