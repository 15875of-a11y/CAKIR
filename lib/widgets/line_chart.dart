import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Basit, bağımlılıksız çizgi grafik (net gelişimi için).
class NetLineChart extends StatelessWidget {
  const NetLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.maxY,
    this.height = 170,
  });

  final List<double> values;
  final List<String> labels;
  final Color color;
  final double? maxY;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(
            values: values,
            labels: labels,
            color: color,
            grid: p.border,
            text: p.muted,
            bg: p.card,
            maxY: maxY,
            t: t,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.values,
    required this.labels,
    required this.color,
    required this.grid,
    required this.text,
    required this.bg,
    required this.maxY,
    required this.t,
  });

  final List<double> values;
  final List<String> labels;
  final Color color, grid, text, bg;
  final double? maxY;
  final double t;

  TextPainter _tp(String s, double size, {FontWeight w = FontWeight.w600, Color? c}) => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontFamily: 'Jakarta', fontSize: size, color: c ?? text, fontWeight: w),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const left = 30.0, bottom = 22.0, top = 18.0, right = 12.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final top0 = values.reduce((a, b) => a > b ? a : b);
    var hi = (top0 * 1.2 / 10).ceil() * 10.0;
    if (maxY != null && hi > maxY!) hi = maxY!;
    if (hi <= 0) hi = 10;
    final lo = 0.0;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + h - h * i / 3;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), gridPaint);
      final tp = _tp((lo + (hi - lo) * i / 3).round().toString(), 10);
      tp.paint(canvas, Offset(left - tp.width - 6, y - tp.height / 2));
    }

    final n = values.length;
    Offset pt(int i) {
      final x = n == 1 ? left + w / 2 : left + w * i / (n - 1);
      final y = top + h - h * ((values[i] - lo) / (hi - lo)).clamp(0, 1) * t;
      return Offset(x, y);
    }

    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      final a = pt(i - 1), b = pt(i);
      final c = (a.dx + b.dx) / 2;
      path.cubicTo(c, a.dy, c, b.dy, b.dx, b.dy);
    }

    if (n > 1) {
      final fill = Path.from(path)
        ..lineTo(pt(n - 1).dx, top + h)
        ..lineTo(pt(0).dx, top + h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0.0)],
          ).createShader(Rect.fromLTWH(0, top, size.width, h)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    final step = (n / 6).ceil().clamp(1, 1000);
    for (var i = 0; i < n; i++) {
      final o = pt(i);
      canvas.drawCircle(o, 5, Paint()..color = bg);
      canvas.drawCircle(o, 3.6, Paint()..color = color);
      if (i % step == 0 || i == n - 1) {
        final tp = _tp(labels[i], 10);
        tp.paint(canvas, Offset((o.dx - tp.width / 2).clamp(0, size.width - tp.width), top + h + 6));
      }
    }
    final last = pt(n - 1);
    final lt = _tp(values.last.toStringAsFixed(values.last % 1 == 0 ? 0 : 1).replaceAll('.', ','), 11,
        w: FontWeight.w800, c: color);
    lt.paint(canvas, Offset((last.dx - lt.width / 2).clamp(0, size.width - lt.width), last.dy - lt.height - 6));
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.t != t || o.values != values || o.color != color;
}
