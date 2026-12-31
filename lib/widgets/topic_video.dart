import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../theme.dart';
import 'common.dart';

Future<void> openTopicVideo(BuildContext context, Topic t) async {
  final v = AppScope.read(context).videoFor(t);
  final ok = await launchUrl(Uri.parse(v.url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'Bağlantı açılamadı.');
}

/// Konunun anlatım videosunu sabitleme penceresi.
Future<void> editTopicVideo(BuildContext context, Topic t) async {
  final s = AppScope.read(context);
  final p = s.progressOf(t.id);
  final url = TextEditingController(text: p.video);
  final title = TextEditingController(text: p.videoTitle);
  final mins = TextEditingController(text: p.videoMin?.toString() ?? '');
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Konu videosu'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'YouTube\'da beğendiğin anlatımı aç, linkini kopyala ve buraya yapıştır. '
              'Analiz kâğıdında bu konunun altında bu video ve süresi yazar.',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: url,
              decoration: const InputDecoration(labelText: 'Video linki', hintText: 'https://youtu.be/…'),
            ),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Ad (ör. kanal + bölüm)'),
            ),
            TextField(
              controller: mins,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Süre (dakika)'),
            ),
          ],
        ),
      ),
      actions: [
        if (p.video.isNotEmpty)
          TextButton(
            onPressed: () {
              s.setTopicVideo(t.id, '');
              Navigator.pop(c);
            },
            child: const Text('Kaldır'),
          ),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            final u = url.text.trim();
            if (u.isNotEmpty && !u.startsWith('http')) {
              toast(context, 'Link "https://" ile başlamalı.');
              return;
            }
            s.setTopicVideo(t.id, u, title: title.text, minutes: int.tryParse(mins.text.trim()));
            Navigator.pop(c);
          },
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}

/// Konu sayfasında video satırı: izle / sabitle.
class TopicVideoRow extends StatelessWidget {
  const TopicVideoRow({super.key, required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final v = s.videoFor(topic);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Icon(Icons.smart_display_rounded, color: v.pinned ? const Color(0xFFFF4E45) : p.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.pinned ? v.label : 'Konu videosu', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text(
                  v.pinned
                      ? (v.minutes == null ? 'Sabitlediğin anlatım' : '${v.minutes} dk • sabitlediğin anlatım')
                      : 'YouTube\'da ara, beğendiğini sabitle',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton(onPressed: () => openTopicVideo(context, topic), child: Text(v.pinned ? 'İzle' : 'Ara')),
          IconButton(
            tooltip: 'Video sabitle',
            onPressed: () => editTopicVideo(context, topic),
            icon: Icon(v.pinned ? Icons.edit_rounded : Icons.push_pin_outlined, size: 20),
          ),
        ],
      ),
    );
  }
}
