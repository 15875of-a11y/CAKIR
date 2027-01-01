import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../fx/files.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// PDF işaretleme bölümü (web/pdf): yazıyı seç, sağ tıkla, vurgula ya da altını çiz.
/// Boş, hazır bir PDF'le ([bytes]) ya da denemeye eklenmiş dosyayla ([key]) tam ekran açılır.
void openPdfMark(BuildContext context, {Uint8List? bytes, String? name, String? key}) {
  if (!pdfMark(bytes: bytes, name: name, key: key) && context.mounted) toast(context, 'PDF işaretleme ÇAKIR\'ın internet sayfasında çalışır.');
}

/// Denemenin bu cihazdaki dosyası PDF mi? (Fotoğraf işaretlenemez.)
bool examPdfMarkable(MockExam m) => m.fileKey != null && (m.fileName ?? '.pdf').toLowerCase().endsWith('.pdf');

/// Koç sekmesindeki kart.
class PdfMarkCard extends StatelessWidget {
  const PdfMarkCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final touch = filesTouch();
    return Panel(
      onTap: () => openPdfMark(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.border_color_rounded, color: p.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('PDF İŞARETLE', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted)),
              ),
              Icon(Icons.chevron_right_rounded, color: p.faint),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      touch ? 'Yazıyı seç, renge dokun: boyansın' : 'Yazıyı seç, sağ tıkla, vurgula',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Analiz PDF\'lerini ve kitapçıklarını fosforlu kalemle çalış: altını çiz, not ekle, işaretli hâlini kaydet.',
                      style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1500),
                  curve: const Interval(.25, 1, curve: Curves.easeInOutCubic),
                  builder: (_, v, _) => CustomPaint(size: const Size(78, 88), painter: _MiniPage(p, v)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => openPdfMark(context),
              icon: const Icon(Icons.border_color_rounded, size: 18),
              label: const Text('PDF\'ini aç ve işaretle'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartın küçük resmi: bir satırı boyanan, bir satırının altı çizilen sayfa.
class _MiniPage extends CustomPainter {
  _MiniPage(this.p, this.t);
  final Palette p;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final page = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(10));
    c.drawRRect(page.shift(const Offset(0, 3)), Paint()..color = Colors.black.withValues(alpha: .22)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    c.drawRRect(page, Paint()..color = Colors.white);
    const ink = Color(0xFF9AA4BC);
    final w = s.width - 22;
    void line(double y, double f, [Color col = ink, double h = 3.6]) =>
        c.drawRRect(RRect.fromLTRBR(11, y, 11 + w * f, y + h, const Radius.circular(2)), Paint()..color = col);
    line(12, .55, const Color(0xFF1F2A44), 5);
    // Önce fosforlu kalem gelir, sonra alttaki kırmızı çizgi.
    final hl = (t / .55).clamp(0.0, 1.0), ul = ((t - .6) / .4).clamp(0.0, 1.0);
    if (hl > 0) c.drawRRect(RRect.fromLTRBR(8.5, 28.5, 8.5 + (w * .92 + 5) * hl, 39.5, const Radius.circular(3)), Paint()..color = const Color(0xFFFFEE43));
    line(32, .92, const Color(0xFF3C465E));
    line(46, .8);
    line(57, .62, const Color(0xFF3C465E));
    if (ul > 0) {
      c.drawLine(Offset(11, 65), Offset(11 + w * .62 * ul, 65), Paint()..color = const Color(0xFFDC2626)..strokeWidth = 2..strokeCap = StrokeCap.round);
    }
    line(74, .72);
  }

  @override
  bool shouldRepaint(_MiniPage o) => o.t != t || o.p != p;
}
