import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Sayfa zemini: koyu lacivert üstüne yumuşak ışık lekeleri ve çok hafif nokta ızgarası.
/// Bir kez çizilir (hareket etmez), pili yormaz.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _AmbientPainter(p, dark)),
          ),
        ),
        child,
      ],
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.p, this.dark);
  final Palette p;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final top = Color.lerp(p.bg, p.accent, dark ? 0.05 : 0.025)!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, p.bg, p.bg],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
    final w = size.width, h = size.height;
    final r = math.max(w, 420.0);
    void glow(Offset c, double radius, Color color, double alpha) {
      final g = Rect.fromCircle(center: c, radius: radius);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: alpha), color.withValues(alpha: alpha * 0.35), color.withValues(alpha: 0)],
            stops: const [0, 0.45, 1],
          ).createShader(g),
      );
    }

    final k = dark ? 1.0 : 0.55;
    glow(Offset(w * 0.08, -h * 0.02), r * 0.85, p.accent, 0.20 * k);
    glow(Offset(w * 0.98, h * 0.10), r * 0.6, p.accent2, 0.12 * k);
    glow(Offset(w * 0.5, h * 1.05), r * 0.75, p.accent, 0.07 * k);

    // Nokta ızgarası: üstte belirgin, aşağı doğru kaybolur.
    if (dark) {
      const gap = 26.0;
      final dot = Paint();
      final rows = (h * 0.5 / gap).ceil();
      for (var y = 0; y < rows; y++) {
        final fade = 1 - y / rows;
        dot.color = p.text.withValues(alpha: 0.045 * fade);
        for (var x = gap / 2; x < w; x += gap) {
          canvas.drawCircle(Offset(x, gap / 2 + y * gap), 0.9, dot);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.dark != dark || old.p.bg != p.bg || old.p.accent != p.accent || old.p.accent2 != p.accent2 || old.p.text != p.text;
}
