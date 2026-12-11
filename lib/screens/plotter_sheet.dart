import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plotter.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

/// Performans / ödev metnini Plotter Studio'ya gönderir.
Future<void> showPlotterSheet(BuildContext context, {required String name, String text = ''}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlotterSheet(name: name, text: text),
    );

class _PlotterSheet extends StatefulWidget {
  const _PlotterSheet({required this.name, required this.text});
  final String name;
  final String text;

  @override
  State<_PlotterSheet> createState() => _PlotterSheetState();
}

class _PlotterSheetState extends State<_PlotterSheet> {
  late final name = TextEditingController(text: widget.name);
  late final text = TextEditingController(text: widget.text);
  double size = 6;

  Future<void> _open() async {
    final uri = plotterUri(name: name.text.trim(), text: text.text, size: size);
    final ok = await launchUrl(uri, webOnlyWindowName: '_blank');
    if (!mounted) return;
    if (!ok) {
      await Clipboard.setData(ClipboardData(text: text.text));
      if (mounted) toast(context, 'Plotter Studio açılamadı; metin kopyalandı, orada yapıştır');
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = text.text;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.draw_rounded, color: p.accent),
                const SizedBox(width: 10),
                Expanded(child: Text('Plotter\'la yaz', style: Theme.of(context).textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Metni buraya yaz ya da yapıştır. Plotter Studio yeni bir çizimde el yazısı fontuyla açar; '
              'oradan G-code üretip makineye gönderirsin.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Çizim adı')),
            const SizedBox(height: 10),
            TextField(
              controller: text,
              minLines: 6,
              maxLines: 14,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Yazılacak metin',
                hintText: 'Başlık, giriş, gelişme, sonuç…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Yazı boyu', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                for (final v in [5.0, 6.0, 7.0]) ...[
                  ChoiceChip(label: Text('${v.round()} mm'), selected: size == v, onSelected: (_) => setState(() => size = v)),
                  const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Tag('${t.length} karakter', color: p.muted),
                if (t.trim().isNotEmpty) Tag('~${plotterPages(t)} sayfa A4', color: p.info),
                if (t.trim().isNotEmpty) Tag('~${fmtMinutes(plotterMinutes(t))} çizim', color: p.success),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                TextButton.icon(
                  onPressed: t.isEmpty
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: t));
                          toast(context, 'Metin kopyalandı');
                        },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Kopyala'),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: t.trim().isEmpty ? null : _open,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Plotter Studio\'da aç'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
