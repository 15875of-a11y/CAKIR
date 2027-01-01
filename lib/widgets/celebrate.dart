import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion.dart';

OverlayEntry? _active;

/// Kutlama: küçük (üstte kart + biraz konfeti) ya da büyük (ortada kart, iki yandan konfeti).
/// Animasyonlar azaltılmışsa yalnız kart görünür, parçacık çizilmez.
void celebrate(
  BuildContext context, {
  required String title,
  String? subtitle,
  bool big = false,
  IconData? icon,
  Color? color,
  String? chip,
  Widget? hero,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final p = Palette.of(context);
  final calm = calmMotion(context);
  _active?.remove();
  _active = null;
  late final OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => _CelebrationLayer(
      title: title,
      subtitle: subtitle,
      big: big,
      icon: icon ?? (big ? Icons.emoji_events_rounded : Icons.check_rounded),
      color: color ?? p.success,
      chip: chip,
      hero: hero,
      palette: p,
      calm: calm,
      onDone: () {
        if (_active == e) {
          e.remove();
          _active = null;
        }
      },
    ),
  );
  _active = e;
  overlay.insert(e);
  big ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
}

class _Particle {
  _Particle(this.p0, this.v, this.size, this.color, this.rot, this.spin, this.round, this.flip, this.g, this.life);
  final Offset p0, v;
  final double size, rot, spin, flip, g, life;
  final Color color;
  final bool round;
}

class _CelebrationLayer extends StatefulWidget {
  const _CelebrationLayer({
    required this.title,
    required this.subtitle,
    required this.big,
    required this.icon,
    required this.color,
    required this.chip,
    required this.hero,
    required this.palette,
    required this.calm,
    required this.onDone,
  });

  final String title;
  final String? subtitle, chip;
  final bool big, calm;
  final IconData icon;
  final Color color;
  final Widget? hero;
  final Palette palette;
  final VoidCallback onDone;

  @override
  State<_CelebrationLayer> createState() => _CelebrationLayerState();
}

class _CelebrationLayerState extends State<_CelebrationLayer> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.big ? (widget.hero != null ? 4400 : 3200) : 2000),
  )
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  List<_Particle>? parts;

  double get seconds => c.duration!.inMilliseconds / 1000;

  List<_Particle> _make(Size size, double top) {
    final r = math.Random();
    final p = widget.palette;
    final colors = [p.accent, p.success, widget.color, const Color(0xFFFFC94D), const Color(0xFFFF6B9A), const Color(0xFF38E1D6), const Color(0xFF8B9CFF)];
    _Particle one(Offset from, double angle, double speed, double g) => _Particle(
          from,
          Offset(math.cos(angle), math.sin(angle)) * speed,
          4 + r.nextDouble() * 5,
          colors[r.nextInt(colors.length)],
          r.nextDouble() * math.pi,
          (r.nextDouble() - 0.5) * 12,
          r.nextDouble() < 0.35,
          4 + r.nextDouble() * 8,
          g,
          0.7 + r.nextDouble() * 0.3,
        );
    final out = <_Particle>[];
    if (widget.big) {
      final mid = Offset(size.width / 2, size.height * 0.42);
      for (var i = 0; i < 80; i++) {
        out.add(one(mid, -math.pi * r.nextDouble(), 260 + r.nextDouble() * 620, 900));
      }
      for (var i = 0; i < 50; i++) {
        out.add(one(Offset(0, size.height), -math.pi / 3 + (r.nextDouble() - 0.5) * 0.5, 700 + r.nextDouble() * 650, 850));
        out.add(one(Offset(size.width, size.height), -math.pi * 2 / 3 + (r.nextDouble() - 0.5) * 0.5, 700 + r.nextDouble() * 650, 850));
      }
    } else {
      final from = Offset(size.width / 2, top + 36);
      for (var i = 0; i < 40; i++) {
        out.add(one(from, math.pi * (0.08 + r.nextDouble() * 0.84), 140 + r.nextDouble() * 380, 620));
      }
    }
    return out;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  void close() {
    if (c.value < 0.86) c.animateTo(1, duration: const Duration(milliseconds: 260));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final top = MediaQuery.paddingOf(context).top + 12;
    final card = AnimatedBuilder(
      animation: c,
      builder: (_, child) {
        final t = c.value;
        final inK = Curves.easeOutBack.transform((t / 0.14).clamp(0.0, 1.0));
        final outK = ((t - 0.86) / 0.14).clamp(0.0, 1.0);
        final o = ((t / 0.08).clamp(0.0, 1.0)) * (1 - outK);
        return Opacity(
          opacity: o,
          child: Transform.translate(
            offset: Offset(0, widget.big ? 0 : (1 - inK) * -28 - outK * 16),
            child: Transform.scale(scale: widget.big ? 0.7 + 0.3 * inK : 1, child: child),
          ),
        );
      },
      child: widget.big ? _bigCard(p) : _smallCard(p),
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          if (widget.big)
            Positioned.fill(
              child: GestureDetector(
                onTap: close,
                child: AnimatedBuilder(
                  animation: c,
                  builder: (_, _) {
                    final t = c.value;
                    final o = (t / 0.1).clamp(0.0, 1.0) * (1 - ((t - 0.86) / 0.14).clamp(0.0, 1.0));
                    return ColoredBox(color: Colors.black.withValues(alpha: 0.5 * o));
                  },
                ),
              ),
            ),
          if (!widget.calm)
            Positioned.fill(
              child: IgnorePointer(
                child: LayoutBuilder(builder: (_, box) {
                  parts ??= _make(box.biggest, top);
                  return CustomPaint(painter: _ConfettiPainter(parts!, c, seconds));
                }),
              ),
            ),
          if (widget.big)
            Center(child: GestureDetector(onTap: close, child: card))
          else
            Positioned(top: top, left: 16, right: 16, child: Center(child: GestureDetector(onTap: close, child: card))),
        ],
      ),
    );
  }

  Widget _chip() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFD66B), Color(0xFFFFA63D)]),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(widget.chip!, style: const TextStyle(color: Color(0xFF3A2200), fontWeight: FontWeight.w900, fontSize: 12.5)),
      );

  Widget _smallCard(Palette p) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          decoration: BoxDecoration(
            color: p.cardHi,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: widget.color.withValues(alpha: 0.55)),
            boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.25), blurRadius: 26, offset: const Offset(0, 8))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PopIcon(icon: widget.icon, color: widget.color, size: 40, controller: c),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w900, fontSize: 15)),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(widget.subtitle!, style: TextStyle(color: p.muted, fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
              if (widget.chip != null) ...[const SizedBox(width: 10), _chip()],
            ],
          ),
        ),
      );

  Widget _bigCard(Palette p) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          decoration: BoxDecoration(
            color: p.cardHi,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: widget.color.withValues(alpha: 0.6)),
            boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.35), blurRadius: 60, spreadRadius: 4)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.hero ?? _PopIcon(icon: widget.icon, color: widget.color, size: 92, controller: c, glow: true),
              const SizedBox(height: 18),
              Text(widget.title, textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w900, fontSize: 22, height: 1.2)),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 8),
                Text(widget.subtitle!, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 14, height: 1.4)),
              ],
              if (widget.chip != null) ...[const SizedBox(height: 14), _chip()],
              const SizedBox(height: 14),
              Text('Kapatmak için dokun', style: TextStyle(color: p.faint, fontSize: 11.5)),
            ],
          ),
        ),
      );
}

/// Yaylanarak büyüyen simge; içindeki tik çizilerek belirir.
class _PopIcon extends StatelessWidget {
  const _PopIcon({required this.icon, required this.color, required this.size, required this.controller, this.glow = false});
  final IconData icon;
  final Color color;
  final double size;
  final AnimationController controller;
  final bool glow;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (_, _) {
          final t = controller.value;
          final k = Curves.elasticOut.transform((t / 0.3).clamp(0.0, 1.0));
          final ring = Curves.easeOut.transform((t / 0.45).clamp(0.0, 1.0));
          return SizedBox(
            width: size * 1.3,
            height: size * 1.3,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (glow)
                  Container(
                    width: size * (1 + 0.3 * ring),
                    height: size * (1 + 0.3 * ring),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.25 * (1 - ring))),
                  ),
                Transform.scale(
                  scale: 0.4 + 0.6 * k,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color.lerp(color, Colors.white, 0.25)!, color],
                      ),
                      boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: size * 0.35)],
                    ),
                    child: icon == Icons.check_rounded
                        ? CustomPaint(painter: _CheckPainter(((t - 0.06) / 0.22).clamp(0.0, 1.0)))
                        : Icon(icon, color: Colors.white, size: size * 0.55),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final path = Path()
      ..moveTo(w * 0.28, w * 0.53)
      ..lineTo(w * 0.44, w * 0.68)
      ..lineTo(w * 0.73, w * 0.36);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * Curves.easeOut.transform(t)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.parts, this.anim, this.seconds) : super(repaint: anim);
  final List<_Particle> parts;
  final Animation<double> anim;
  final double seconds;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value * seconds;
    final paint = Paint();
    for (final q in parts) {
      final life = q.life * seconds;
      if (t > life) continue;
      final fade = (1 - ((t / life) - 0.7) / 0.3).clamp(0.0, 1.0);
      // Hava direnci: hız zamanla azalır, yerçekimi çeker.
      final drag = (1 - math.exp(-2.2 * t)) / 2.2;
      final pos = q.p0 + q.v * drag + Offset(0, 0.5 * q.g * t * t * 0.55);
      paint.color = q.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(q.rot + q.spin * t);
      if (q.round) {
        canvas.drawCircle(Offset.zero, q.size * 0.45, paint);
      } else {
        final sy = math.cos(t * q.flip).abs() * 0.8 + 0.2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: q.size * 0.6, height: q.size * 1.5 * sy), const Radius.circular(1.5)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
