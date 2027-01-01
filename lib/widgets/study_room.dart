import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Sanal çalışma odası: seviye, seri, bitirilen konular ve rozetler odayı değiştirir.
class StudyRoom extends StatelessWidget {
  const StudyRoom({
    super.key,
    required this.level,
    required this.streak,
    required this.books,
    required this.trophies,
    required this.daysLeft,
    required this.studying,
    this.hour,
  });

  final int level, streak, books, trophies, daysLeft;
  final bool studying;
  final int? hour;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 11,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: CustomPaint(
            painter: _RoomPainter(level, streak, books, trophies, daysLeft, studying, hour ?? DateTime.now().hour),
          ),
        ),
      );
}

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.level, this.streak, this.books, this.trophies, this.daysLeft, this.studying, this.hour);
  final int level, streak, books, trophies, daysLeft, hour;
  final bool studying;

  bool has(int lv) => level >= lv;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final day = hour >= 7 && hour < 18;
    final dusk = hour >= 18 && hour < 20 || hour >= 5 && hour < 7;
    final fill = Paint();
    Rect r(double x, double y, double ww, double hh) => Rect.fromLTWH(x * w, y * h, ww * w, hh * h);
    void rrect(Rect rc, double rad, Color c) => canvas.drawRRect(RRect.fromRectAndRadius(rc, Radius.circular(rad)), fill..shader = null..color = c);
    void grad(Rect rc, List<Color> cs, {double rad = 0, Alignment b = Alignment.topCenter, Alignment e = Alignment.bottomCenter}) {
      canvas.drawRRect(RRect.fromRectAndRadius(rc, Radius.circular(rad)), Paint()..shader = LinearGradient(begin: b, end: e, colors: cs).createShader(rc));
    }

    // Duvar ve zemin
    grad(r(0, 0, 1, 0.8), day ? const [Color(0xFF22345F), Color(0xFF17264A)] : const [Color(0xFF131D3A), Color(0xFF0D1530)]);
    grad(r(0, 0.8, 1, 0.2), const [Color(0xFF3B2B23), Color(0xFF261B16)]);
    final plank = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 1;
    for (var i = 1; i < 6; i++) {
      final y = h * (0.8 + i * 0.034);
      canvas.drawLine(Offset(0, y), Offset(w, y), plank);
    }
    rrect(r(0, 0.79, 1, 0.012), 0, const Color(0xFF0A1024));

    // Pencere
    if (has(12)) {
      final win = r(0.62, 0.1, 0.29, 0.34);
      grad(
        win,
        day
            ? const [Color(0xFF6FBFFF), Color(0xFFBFE6FF)]
            : dusk
                ? const [Color(0xFF3B2A6B), Color(0xFFF08A5D)]
                : const [Color(0xFF070C24), Color(0xFF1B2656)],
        rad: 6,
      );
      if (day) {
        canvas.drawCircle(Offset(win.left + win.width * 0.75, win.top + win.height * 0.28), win.height * 0.11, Paint()..color = const Color(0xFFFFE08A));
        final cloud = Paint()..color = Colors.white.withValues(alpha: 0.85);
        final c0 = Offset(win.left + win.width * 0.32, win.top + win.height * 0.55);
        for (final o in const [Offset(0, 0), Offset(14, -6), Offset(28, 0)]) {
          canvas.drawCircle(c0 + o * (w / 400), 9 * (w / 400), cloud);
        }
      } else {
        final rnd = math.Random(7);
        final star = Paint()..color = Colors.white.withValues(alpha: 0.85);
        for (var i = 0; i < 14; i++) {
          canvas.drawCircle(Offset(win.left + rnd.nextDouble() * win.width, win.top + rnd.nextDouble() * win.height * 0.8), rnd.nextDouble() * 1.3 + 0.4, star);
        }
        final moon = Offset(win.left + win.width * 0.72, win.top + win.height * 0.3);
        canvas.drawCircle(moon, win.height * 0.1, Paint()..color = const Color(0xFFF4F1D0));
        canvas.drawCircle(moon + Offset(win.height * 0.045, -win.height * 0.03), win.height * 0.09, Paint()..color = dusk ? const Color(0xFF3B2A6B) : const Color(0xFF0B1230));
      }
      final frame = Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.008;
      canvas.drawRRect(RRect.fromRectAndRadius(win, const Radius.circular(6)), frame);
      canvas.drawLine(Offset(win.center.dx, win.top), Offset(win.center.dx, win.bottom), frame);
      canvas.drawLine(Offset(win.left, win.center.dy), Offset(win.right, win.center.dy), frame);
      rrect(Rect.fromLTWH(win.left - w * 0.01, win.bottom, win.width + w * 0.02, h * 0.02), 2, const Color(0xFFCBD5E1));
    }

    // Geri sayım panosu
    if (has(16)) {
      final b = r(0.07, 0.12, 0.2, 0.23);
      rrect(b, 8, const Color(0xFF0A1022));
      canvas.drawRRect(RRect.fromRectAndRadius(b, const Radius.circular(8)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF5B8CFF));
      _text(canvas, 'YKS', Offset(b.center.dx, b.top + b.height * 0.24), b.height * 0.14, const Color(0xFF93A0BD), FontWeight.w800);
      _text(canvas, '$daysLeft', Offset(b.center.dx, b.top + b.height * 0.55), b.height * 0.3, Colors.white, FontWeight.w900);
      _text(canvas, 'gün', Offset(b.center.dx, b.top + b.height * 0.82), b.height * 0.12, const Color(0xFF2DD4BF), FontWeight.w700);
    }

    // Zirve tablosu
    if (has(50)) {
      final f = r(0.34, 0.12, 0.2, 0.17);
      rrect(f, 4, const Color(0xFFB08D57));
      final inner = f.deflate(w * 0.008);
      grad(inner, const [Color(0xFFFFC38A), Color(0xFF8AB6FF)]);
      final m = Path()
        ..moveTo(inner.left, inner.bottom)
        ..lineTo(inner.left + inner.width * 0.38, inner.top + inner.height * 0.25)
        ..lineTo(inner.left + inner.width * 0.58, inner.top + inner.height * 0.55)
        ..lineTo(inner.left + inner.width * 0.75, inner.top + inner.height * 0.38)
        ..lineTo(inner.right, inner.bottom)
        ..close();
      canvas.drawPath(m, Paint()..color = const Color(0xFF2E3F6B));
      final snow = Path()
        ..moveTo(inner.left + inner.width * 0.30, inner.top + inner.height * 0.38)
        ..lineTo(inner.left + inner.width * 0.38, inner.top + inner.height * 0.25)
        ..lineTo(inner.left + inner.width * 0.46, inner.top + inner.height * 0.37)
        ..close();
      canvas.drawPath(snow, Paint()..color = Colors.white);
    }

    // Neon ÇAKIR
    if (has(70)) {
      final c = Offset(w * 0.44, h * 0.055);
      for (final blur in const [8.0, 3.0]) {
        _text(canvas, 'ÇAKIR', c, h * 0.06, const Color(0xFFFF6B9A), FontWeight.w900, blur: blur);
      }
      _text(canvas, 'ÇAKIR', c, h * 0.06, const Color(0xFFFFD1E0), FontWeight.w900);
    }

    // Halı
    if (has(28)) {
      canvas.drawOval(r(0.24, 0.86, 0.56, 0.11), Paint()..color = const Color(0xFF3B4C86));
      canvas.drawOval(r(0.28, 0.875, 0.48, 0.08), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF8FB3FF).withValues(alpha: 0.6));
    }

    // Kitaplık
    if (has(8)) {
      final sh = r(0.03, 0.42, 0.18, 0.38);
      rrect(sh, 4, const Color(0xFF5A3E2E));
      rrect(sh.deflate(w * 0.008), 3, const Color(0xFF3A281E));
      const colors = [Color(0xFF5B8CFF), Color(0xFF2DD4BF), Color(0xFFF59E0B), Color(0xFFF472B6), Color(0xFFA78BFA), Color(0xFF34D399), Color(0xFFF87171)];
      final n = books.clamp(2, 27);
      var placed = 0;
      for (var s = 0; s < 3; s++) {
        final shelfY = sh.top + sh.height * (0.33 * (s + 1)) - h * 0.008;
        rrect(Rect.fromLTWH(sh.left, shelfY, sh.width, h * 0.012), 1, const Color(0xFF6B4A37));
        var x = sh.left + w * 0.012;
        final rnd = math.Random(s * 31 + 3);
        while (placed < n && x < sh.right - w * 0.02) {
          final bw = w * (0.009 + rnd.nextDouble() * 0.006);
          final bh = sh.height * (0.2 + rnd.nextDouble() * 0.08);
          rrect(Rect.fromLTWH(x, shelfY - bh, bw, bh), 1.5, colors[(placed * 3 + s) % colors.length]);
          x += bw + w * 0.002;
          placed++;
        }
      }
    }

    // Kupa rafı
    if (has(35)) {
      final y = h * 0.53;
      rrect(Rect.fromLTWH(w * 0.66, y, w * 0.24, h * 0.014), 2, const Color(0xFF6B4A37));
      final n = trophies.clamp(1, 6);
      for (var i = 0; i < n; i++) {
        final cx = w * (0.69 + i * 0.038);
        final gold = i.isEven ? const Color(0xFFFFC94D) : const Color(0xFF67E8F9);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, y - h * 0.045), width: w * 0.022, height: h * 0.05), const Radius.circular(5)), Paint()..color = gold);
        canvas.drawRect(Rect.fromCenter(center: Offset(cx, y - h * 0.012), width: w * 0.008, height: h * 0.02), Paint()..color = gold);
        canvas.drawRect(Rect.fromCenter(center: Offset(cx, y - h * 0.004), width: w * 0.02, height: h * 0.008), Paint()..color = gold);
      }
    }

    // Büyük bitki
    if (has(28)) _plant(canvas, Offset(w * 0.93, h * 0.92), h * 0.26, 7, big: true);

    // Sandalye
    final chair = Paint()..color = const Color(0xFF334155);
    canvas.drawRRect(RRect.fromRectAndRadius(r(0.25, 0.5, 0.1, 0.21), Radius.circular(w * 0.015)), chair);
    canvas.drawRRect(RRect.fromRectAndRadius(r(0.23, 0.7, 0.16, 0.03), Radius.circular(w * 0.01)), Paint()..color = const Color(0xFF475569));
    canvas.drawRect(r(0.245, 0.73, 0.012, 0.16), chair);
    canvas.drawRect(r(0.365, 0.73, 0.012, 0.16), chair);

    // Masa
    rrect(r(0.36, 0.6, 0.48, 0.03), 4, const Color(0xFF8B5E3C));
    rrect(r(0.375, 0.63, 0.018, 0.27), 2, const Color(0xFF6B4530));
    rrect(r(0.805, 0.63, 0.018, 0.27), 2, const Color(0xFF6B4530));
    rrect(r(0.62, 0.63, 0.2, 0.1), 3, const Color(0xFF7A5034));
    rrect(r(0.69, 0.67, 0.06, 0.008), 2, const Color(0xFFC9A27A));

    // Masadaki bitki: seri uzadıkça yaprak
    if (has(5)) {
      rrect(r(0.385, 0.55, 0.045, 0.05), 3, const Color(0xFFB45309));
      _plant(canvas, Offset(w * 0.4075, h * 0.55), h * 0.09, 2 + math.min(streak, 14) ~/ 2);
    }

    // Bilgisayar
    if (has(22)) {
      final scr = r(0.5, 0.42, 0.17, 0.15);
      rrect(scr, 5, const Color(0xFF0F172A));
      grad(scr.deflate(w * 0.006), const [Color(0xFF1D4ED8), Color(0xFF0EA5E9)], rad: 3);
      for (var i = 0; i < 3; i++) {
        rrect(Rect.fromLTWH(scr.left + w * 0.02, scr.top + h * (0.03 + i * 0.03), w * (0.09 - i * 0.02), h * 0.012), 2, Colors.white.withValues(alpha: 0.7));
      }
      rrect(r(0.575, 0.57, 0.02, 0.03), 1, const Color(0xFF0F172A));
    }

    // Defter ve kalem
    final book = Path()
      ..moveTo(w * 0.44, h * 0.6)
      ..lineTo(w * 0.455, h * 0.575)
      ..lineTo(w * 0.51, h * 0.58)
      ..lineTo(w * 0.565, h * 0.575)
      ..lineTo(w * 0.58, h * 0.6)
      ..close();
    canvas.drawPath(book, Paint()..color = const Color(0xFFF8FAFC));
    canvas.drawLine(Offset(w * 0.51, h * 0.58), Offset(w * 0.51, h * 0.6), Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1);
    canvas.drawLine(Offset(w * 0.59, h * 0.598), Offset(w * 0.63, h * 0.585), Paint()
      ..color = const Color(0xFFF59E0B)
      ..strokeWidth = w * 0.006
      ..strokeCap = StrokeCap.round);

    // Lamba ve ışığı
    if (has(3)) {
      final base = Offset(w * 0.77, h * 0.6);
      final lightOn = studying || !day;
      if (lightOn) {
        final cone = Path()
          ..moveTo(base.dx - w * 0.055, h * 0.47)
          ..lineTo(base.dx - w * 0.2, h * 0.6)
          ..lineTo(base.dx + w * 0.02, h * 0.6)
          ..lineTo(base.dx - w * 0.015, h * 0.47)
          ..close();
        canvas.drawPath(
          cone,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [const Color(0xFFFFE08A).withValues(alpha: studying ? 0.55 : 0.35), const Color(0x00FFE08A)],
            ).createShader(cone.getBounds()),
        );
      }
      final arm = Paint()
        ..color = const Color(0xFF94A3B8)
        ..strokeWidth = w * 0.006
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(base, Offset(base.dx + w * 0.015, h * 0.5), arm);
      canvas.drawLine(Offset(base.dx + w * 0.015, h * 0.5), Offset(base.dx - w * 0.03, h * 0.455), arm);
      final shade = Path()
        ..moveTo(base.dx - w * 0.065, h * 0.475)
        ..lineTo(base.dx - w * 0.045, h * 0.435)
        ..lineTo(base.dx - w * 0.01, h * 0.44)
        ..lineTo(base.dx - w * 0.005, h * 0.475)
        ..close();
      canvas.drawPath(shade, Paint()..color = const Color(0xFF5B8CFF));
      rrect(Rect.fromCenter(center: base, width: w * 0.05, height: h * 0.012), 3, const Color(0xFF64748B));
    }

    // Çalışırken: masada küçük sıcak ışık ve buhar çıkan bardak
    if (studying) {
      final cup = r(0.66, 0.565, 0.025, 0.035);
      rrect(cup, 3, const Color(0xFFE2E8F0));
      final steam = Paint()
        ..color = Colors.white.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      final p = Path()
        ..moveTo(cup.center.dx, cup.top)
        ..quadraticBezierTo(cup.center.dx + 5, cup.top - 8, cup.center.dx, cup.top - 14)
        ..quadraticBezierTo(cup.center.dx - 5, cup.top - 20, cup.center.dx, cup.top - 26);
      canvas.drawPath(p, steam);
    }

    // Işık vinyeti
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.2, -0.2),
          radius: 1.1,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)],
        ).createShader(Offset.zero & size),
    );
  }

  void _plant(Canvas canvas, Offset base, double height, int leaves, {bool big = false}) {
    if (big) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: base + Offset(0, -height * 0.12), width: height * 0.32, height: height * 0.26), const Radius.circular(6)), Paint()..color = const Color(0xFF9A3412));
    }
    final leaf = Paint()..color = const Color(0xFF22C55E);
    final dark = Paint()..color = const Color(0xFF15803D);
    final top = base + Offset(0, big ? -height * 0.25 : 0);
    for (var i = 0; i < leaves; i++) {
      final a = -math.pi / 2 + (i - (leaves - 1) / 2) * (big ? 0.38 : 0.5);
      final len = height * (big ? 0.75 : 0.9) * (0.7 + 0.3 * ((i * 37) % 10) / 10);
      final tip = top + Offset(math.cos(a), math.sin(a)) * len;
      final path = Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(top.dx + (tip.dx - top.dx) * 0.2 - 6, top.dy + (tip.dy - top.dy) * 0.6, tip.dx, tip.dy)
        ..quadraticBezierTo(top.dx + (tip.dx - top.dx) * 0.6 + 6, top.dy + (tip.dy - top.dy) * 0.3, top.dx, top.dy);
      canvas.drawPath(path, i.isEven ? leaf : dark);
    }
  }

  void _text(Canvas canvas, String s, Offset center, double size, Color color, FontWeight weight, {double blur = 0}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'Jakarta',
          fontSize: size,
          fontWeight: weight,
          color: color,
          shadows: blur > 0 ? [Shadow(color: color, blurRadius: blur)] : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_RoomPainter o) =>
      o.level != level || o.streak != streak || o.books != books || o.trophies != trophies || o.daysLeft != daysLeft || o.studying != studying || o.hour != hour;
}
