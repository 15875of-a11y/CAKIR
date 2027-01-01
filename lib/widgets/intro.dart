import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// ÇAKIR işareti: lacivert kare içinde keskin bir göz ("çakır göz"), mavi-turkuaz iris ve bir kıvılcım.
/// [draw]: göz çizgisi (0–1), [iris]: iris büyümesi (0–1). Açılıştaki HTML işaretiyle birebir aynıdır.
class CakirLogo extends StatelessWidget {
  const CakirLogo({super.key, this.size = 96, this.draw = 1, this.iris = 1, this.tile = true});
  final double size, draw, iris;
  final bool tile;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter(draw, iris, tile)),
      );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.draw, this.iris, this.tile);
  final double draw, iris;
  final bool tile;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 120;
    canvas.scale(k);
    if (tile) {
      final rr = RRect.fromRectAndRadius(const Rect.fromLTWH(4, 4, 112, 112), const Radius.circular(32));
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF172650), Color(0xFF0A1022)],
          ).createShader(rr.outerRect),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF30447A),
      );
    }
    final eye = Path()
      ..moveTo(20, 60)
      ..quadraticBezierTo(60, 22, 100, 60)
      ..quadraticBezierTo(60, 98, 20, 60)
      ..close();
    if (draw > 0) {
      final m = eye.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * draw.clamp(0.0, 1.0)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..shader = const LinearGradient(colors: [Color(0xFF8FB3FF), Color(0xFF5EEAD4)]).createShader(const Rect.fromLTWH(20, 30, 80, 60)),
      );
    }
    if (iris > 0) {
      final r = 17 * iris;
      canvas.drawCircle(
        const Offset(60, 60),
        r,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xFF67E8F9), Color(0xFF3B6BFF)])
              .createShader(Rect.fromCircle(center: const Offset(60, 60), radius: math.max(r, 0.1))),
      );
      canvas.drawCircle(const Offset(60, 60), 7 * iris, Paint()..color = const Color(0xFF050A16));
      canvas.drawCircle(Offset(60 + 5 * iris, 60 - 6 * iris), 3 * iris, Paint()..color = const Color(0xF2FFFFFF));
      final spark = Path()
        ..moveTo(93, 21)
        ..lineTo(95, 27)
        ..lineTo(101, 29)
        ..lineTo(95, 31)
        ..lineTo(93, 37)
        ..lineTo(91, 31)
        ..lineTo(85, 29)
        ..lineTo(91, 27)
        ..close();
      canvas.drawPath(spark, Paint()..color = Colors.white.withValues(alpha: 0.85 * iris));
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.draw != draw || old.iris != iris || old.tile != tile;
}

const _introBg = Color(0xFF060A16);
bool _introPlayed = false;

/// Açılış: HTML açılış ekranındaki işaret Flutter'da aynı yerde devam eder, nabız gibi parlar,
/// sonra büyüyerek kaybolur ve ana ekran belirir. İlk açılışta biraz daha uzun (slogan görünür).
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child});
  final Widget child;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> with SingleTickerProviderStateMixin {
  AnimationController? c;
  bool done = _introPlayed;
  bool first = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (done || c != null) return;
    final s = AppScope.of(context);
    if (!s.ready) return;
    first = !s.introSeen;
    final calm = calmMotion(context);
    c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: calm ? 280 : (first ? 1900 : 900)),
    )
      ..addStatusListener((st) {
        if (st == AnimationStatus.completed && mounted) {
          _introPlayed = true;
          setState(() => done = true);
        }
      })
      ..forward();
    s.markIntroSeen();
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (done) return widget.child;
    // Durum yüklenene kadar işaret sabit durur (HTML ekranıyla aynı görüntü).
    AppScope.of(context);
    final ctl = c;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        Positioned.fill(
          child: ctl == null
              ? const _IntroFace(t: 0, first: false)
              : AnimatedBuilder(animation: ctl, builder: (_, _) => _IntroFace(t: ctl.value, first: first)),
        ),
      ],
    );
  }
}

class _IntroFace extends StatelessWidget {
  const _IntroFace({required this.t, required this.first});
  final double t;
  final bool first;

  @override
  Widget build(BuildContext context) {
    // Son %40: büyüyerek kaybol.
    final out = Curves.easeInCubic.transform(((t - 0.6) / 0.4).clamp(0.0, 1.0));
    final pulse = Curves.easeOut.transform((t / 0.55).clamp(0.0, 1.0));
    final tag = first ? Curves.easeOut.transform(((t - 0.12) / 0.3).clamp(0.0, 1.0)) : 0.0;
    return IgnorePointer(
      ignoring: t > 0.6,
      child: Opacity(
        opacity: 1 - out,
        child: ColoredBox(
          color: _introBg,
          child: Center(
            child: Transform.scale(
              scale: 1 + 0.18 * out,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 96,
                    height: 96,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (pulse > 0 && pulse < 1)
                          Container(
                            width: 96 + 90 * pulse,
                            height: 96 + 90 * pulse,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF5B8CFF).withValues(alpha: 0.5 * (1 - pulse)), width: 2),
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(color: const Color(0xFF3B6BFF).withValues(alpha: 0.35 + 0.25 * math.sin(pulse * math.pi)), blurRadius: 40 + 20 * pulse),
                            ],
                          ),
                          child: const CakirLogo(size: 96),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'ÇAKIR',
                    style: TextStyle(fontFamily: 'Jakarta', color: Color(0xFFF1F4FC), fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 9, decoration: TextDecoration.none),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: 120,
                    height: 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Stack(children: [
                        const Positioned.fill(child: ColoredBox(color: Color(0xFF1A2440))),
                        FractionallySizedBox(
                          widthFactor: Curves.easeInOut.transform((t / 0.6).clamp(0.0, 1.0)),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF5B8CFF), Color(0xFF2DD4BF)])),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  SizedBox(
                    height: 34,
                    child: Opacity(
                      opacity: tag,
                      child: Padding(
                        padding: EdgeInsets.only(top: 14 - 6 * tag),
                        child: const Text(
                          'YKS çalışma merkezin',
                          style: TextStyle(fontFamily: 'Jakarta', color: Color(0xFF93A0BD), fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.5, decoration: TextDecoration.none),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
