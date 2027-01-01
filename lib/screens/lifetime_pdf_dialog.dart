import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../fx/files.dart';
import '../theme.dart';
import '../widgets/common.dart' show toast;
import '../widgets/intro.dart' show CakirLogo;
import 'pdf_mark.dart' show openPdfMark;

/// PDF'i üreten iş: ilerlemeyi (0–1) ve sayfa sayısını bildirir.
typedef PdfMaker = Future<Uint8List> Function(void Function(double done) onStep, void Function(int pages) onPages);

/// "Bugüne kadarki analiz" defterini hazırlayan pencere.
/// Bilgisayarda biten dosya kendiliğinden iner; telefon ve tablette paylaşım menüsü açılır.
class LifetimePdfDialog extends StatefulWidget {
  const LifetimePdfDialog({super.key, required this.name, required this.make, this.give, this.touch});
  final String name;
  final PdfMaker make;

  /// Testler için: kaydetme işi ve cihaz türü.
  final Future<String> Function(Uint8List bytes, String name)? give;
  final bool? touch;

  @override
  State<LifetimePdfDialog> createState() => _LifetimePdfDialogState();
}

class _LifetimePdfDialogState extends State<LifetimePdfDialog> {
  double done = 0;
  int pages = 0;
  Uint8List? bytes;
  String? error;
  bool saved = false, blocked = false;
  late final bool touch = widget.touch ?? filesTouch();

  @override
  void initState() {
    super.initState();
    _make();
  }

  Future<void> _make() async {
    try {
      // Pencere ekrana gelsin, sonra iş başlasın.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final b = await widget.make(
        (v) {
          if (mounted) setState(() => done = v);
        },
        (n) => pages = n,
      );
      if (!mounted) return;
      setState(() {
        done = 1;
        bytes = b;
      });
      await _save();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _save() async {
    final r = await (widget.give ?? fileGive)(bytes!, widget.name);
    if (!mounted) return;
    if (r == 'ok' && touch) {
      // Düğmeye bu pencere kapandıktan sonra basılır: onun yerine uygulamanın kendi bağlamı kullanılır.
      final app = ScaffoldMessenger.of(context), b = bytes!, name = widget.name;
      toast(context, 'Analiz defterin hazır.', action: 'İşaretle', onAction: () => openPdfMark(app.context, bytes: b, name: name));
      Navigator.pop(context);
      return;
    }
    setState(() {
      saved = saved || r == 'ok';
      blocked = r == 'no';
    });
  }

  /// Defteri işaretleme bölümünde açar; bu pencere kapanır.
  void _mark() {
    openPdfMark(context, bytes: bytes, name: widget.name);
    Navigator.pop(context);
  }

  String get _phase => switch (done) {
    < .08 => 'Kayıtların okunuyor',
    < .30 => 'Yorumların yazılıyor',
    < .46 => 'Sayfalar diziliyor',
    < .97 => 'Grafiklerin çiziliyor',
    _ => 'Son dokunuş',
  };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ready = bytes != null;
    final text = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: error != null ? 1 : done),
                  duration: const Duration(milliseconds: 260),
                  builder: (_, v, _) => Column(
                    children: [
                      CakirLogo(size: 76, draw: (v * 1.15).clamp(0.0, 1.0), iris: ((v - .75) * 4).clamp(0.0, 1.0)),
                      const SizedBox(height: 16),
                      Text(
                        error != null ? 'Defter hazırlanamadı' : (ready ? 'Defterin hazır' : 'Defterin hazırlanıyor'),
                        textAlign: TextAlign.center,
                        style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        error ??
                            (ready
                                ? '${pages > 0 ? '$pages sayfa: ' : ''}yorumlar, grafikler, 7 günlük taslak.${touch ? '\n"Kaydet"e dokun, menüden "Dosyalara Kaydet"i seç.' : ''}'
                                : '$_phase…'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.4),
                      ),
                      if (!ready && error == null) ...[
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: v, minHeight: 7, backgroundColor: p.cardHi, color: p.accent),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
                if (ready) ...[
                  const SizedBox(height: 14),
                  if (saved || blocked)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          Icon(blocked ? Icons.info_outline_rounded : Icons.download_done_rounded, size: 18, color: blocked ? p.warn : p.success),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              blocked ? 'Tarayıcı indirmeyi engelledi. İzin verip yeniden dene.' : 'İndirilenler klasöründe: ${widget.name}',
                              style: const TextStyle(fontSize: 12.5, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: _mark,
                      icon: const Icon(Icons.border_color_rounded, size: 18),
                      label: const Text('Vurgula, altını çiz'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Kapat'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: touch || !saved ? _save : () => fileShow(bytes!, widget.name),
                          icon: Icon(touch ? Icons.ios_share_rounded : (saved ? Icons.open_in_new_rounded : Icons.download_rounded), size: 18),
                          label: Text(touch ? 'Kaydet' : (saved ? 'Aç' : 'İndir')),
                        ),
                      ),
                    ],
                  ),
                ] else if (error != null) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
