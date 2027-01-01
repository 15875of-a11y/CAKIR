import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'celebrate.dart';
import 'common.dart';

/// Oturumun XP'si: dakika başı 1 (en çok 240), 25 dk +10, 50 dk +20, 90 dk +35.
int sessionXp(int seconds) {
  final m = math.min(seconds ~/ 60, 240);
  final bonus = m >= 90 ? 35 : (m >= 50 ? 20 : (m >= 25 ? 10 : 0));
  return m + bonus;
}

/// Sıradaki eşik: (önceki eşik, sıradaki eşik dk, bonus).
(int, int, int) _nextStep(int m) {
  if (m < 25) return (0, 25, 10);
  if (m < 50) return (25, 50, 20);
  if (m < 90) return (50, 90, 35);
  return (90, 240, 0);
}

/// Süre doldukça dolan enerji küresi ve canlı XP. Kronometre çalışırken dalgalanır.
class SessionXp extends StatefulWidget {
  const SessionXp({super.key, this.dark = false, this.compact = false});

  /// Tam ekran saatte (siyah zemin) kullanılır.
  final bool dark;
  final bool compact;

  @override
  State<SessionXp> createState() => _SessionXpState();
}

class _SessionXpState extends State<SessionXp> with SingleTickerProviderStateMixin {
  late final AnimationController wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  Timer? t;
  int lastBonusMin = -1;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    t?.cancel();
    wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final run = s.swRunning;
    final calm = calmMotion(context);
    if (run && !calm && !wave.isAnimating) {
      wave.repeat();
    } else if ((!run || calm) && wave.isAnimating) {
      wave.stop();
    }
    final sec = s.swSeconds;
    final m = sec ~/ 60;
    final xp = sessionXp(sec);
    final (from, to, bonus) = _nextStep(m);
    final frac = ((sec / 60 - from) / (to - from)).clamp(0.0, 1.0);
    // Eşik geçildiği an küçük kutlama.
    for (final th in const [25, 50, 90]) {
      if (run && m == th && lastBonusMin != th && sec % 60 < 3) {
        lastBonusMin = th;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            celebrate(context, title: '$th dakika!', subtitle: 'Oturum bonusu kazandın', icon: Icons.bolt_rounded, color: const Color(0xFFF59E0B), chip: '+${th == 25 ? 10 : th == 50 ? 20 : 35} XP');
          }
        });
      }
    }
    final fg = widget.dark ? Colors.white : p.text;
    final muted = widget.dark ? Colors.white60 : p.muted;
    final size = widget.compact ? 38.0 : 58.0;
    final orb = SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: wave,
        builder: (_, _) => CustomPaint(painter: _OrbPainter(frac, wave.value, p.accent, p.accent2, widget.dark ? const Color(0x33FFFFFF) : p.border)),
      ),
    );
    final next = to == 240 ? (m >= 240 ? 'Kayıt başına 4 saat sayılır; mola ver' : 'Bonuslar tamam • en çok 240 dk sayılır') : '$to dk\'da +$bonus bonus (${to - m} dk kaldı)';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      orb,
      const SizedBox(width: 10),
      Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        AnimatedCount(
          value: xp,
          format: (v) => '+$v XP',
          style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: widget.compact ? 15 : 18, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        Text(next, style: TextStyle(color: muted, fontSize: widget.compact ? 11 : 12, fontWeight: FontWeight.w600)),
      ])),
    ]);
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.frac, this.phase, this.a, this.b, this.track);
  final double frac, phase;
  final Color a, b, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final circle = Path()..addOval(Rect.fromCircle(center: c, radius: r - 2));
    canvas.drawCircle(c, r - 1, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = track);
    canvas.save();
    canvas.clipPath(circle);
    canvas.drawCircle(c, r, Paint()..color = a.withValues(alpha: 0.08));
    final level = size.height * (1 - frac);
    for (var k = 0; k < 2; k++) {
      final amp = size.height * (k == 0 ? 0.05 : 0.035);
      final shift = phase * 2 * math.pi + k * 1.7;
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width; x += 2) {
        path.lineTo(x, level + math.sin(x / size.width * 2 * math.pi + shift) * amp);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: k == 0 ? [b.withValues(alpha: 0.9), a] : [a.withValues(alpha: 0.55), b.withValues(alpha: 0.55)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.restore();
    // Parıltı
    canvas.drawCircle(c + Offset(-r * 0.35, -r * 0.4), r * 0.14, Paint()..color = Colors.white.withValues(alpha: 0.35));
    final bolt = TextPainter(
      text: TextSpan(text: String.fromCharCode(Icons.bolt_rounded.codePoint), style: TextStyle(fontFamily: Icons.bolt_rounded.fontFamily, package: Icons.bolt_rounded.fontPackage, fontSize: r * 0.9, color: Colors.white.withValues(alpha: 0.92))),
      textDirection: TextDirection.ltr,
    )..layout();
    bolt.paint(canvas, c - Offset(bolt.width / 2, bolt.height / 2));
  }

  @override
  bool shouldRepaint(_OrbPainter o) => o.frac != frac || o.phase != phase || o.a != a || o.b != b;
}
