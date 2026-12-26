import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

/// "Her şeye bugün başla" onayı. Onaylanırsa program bugünden kurulur.
Future<void> confirmFreshStart(BuildContext context) async {
  final s = AppScope.read(context);
  final p = Palette.of(context);
  final again = s.settings.startDate != null;
  Widget line(IconData icon, Color c, String text) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ],
    ),
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(again ? 'Bugünden yeniden başla' : 'Her şeye bugün başla'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bugün (${fmtDayLong(today())}) programının 1. günü olur.',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            line(
              Icons.check_circle_rounded,
              p.success,
              'Kalır: çalışma kayıtların, konu seviyelerin, denemelerin, okul notların, ödevlerin ve haftalık programın.',
            ),
            line(
              Icons.delete_sweep_rounded,
              p.danger,
              'Silinir: yapılmamış eski görevler ve biriken işler. Yaptıkların silinmez.',
            ),
            line(
              Icons.auto_awesome_rounded,
              p.accent,
              'ÇAKIR bugünden itibaren ${s.settings.planDays} günlük program çıkarır: her gün ne yapacağını Bugün ekranında görürsün.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Bugünden başla')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final n = s.freshStart();
  toast(context, 'Program başladı • 1. gün • $n görev');
}

/// "Biriktirdiklerimi sıfırla": denemelerden ve geçmiş günlerden biriken işler silinir, bugünden temiz başlar.
Future<void> confirmResetBacklog(BuildContext context) async {
  final s = AppScope.read(context);
  final p = Palette.of(context);
  final pv = s.backlogResetPreview();
  if (pv.missed + pv.gaps + pv.reviews == 0) {
    toast(context, 'Sıfırlanacak birikmiş iş yok. Tertemiz!');
    return;
  }
  var rebuild = false;
  Widget line(IconData icon, Color c, String text) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ],
    ),
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Biriktirdiklerimi sıfırla'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Geçmişi boş ver, bugünden temiz başla.', style: TextStyle(fontWeight: FontWeight.w700)),
              if (pv.missed > 0) line(Icons.delete_sweep_rounded, p.danger, 'Silinir: yapılmamış ${pv.missed} eski görev.'),
              if (pv.gaps > 0)
                line(Icons.delete_sweep_rounded, p.danger, 'Silinir: denemelerden günlere dağıtılan ${pv.gaps} "deneme eksiği" görevi.'),
              if (pv.reviews > 0)
                line(Icons.replay_rounded, p.info, 'Zamanı geçen ${pv.reviews} tekrar yarından itibaren günde 2\'şer yayılır (silinmez).'),
              line(
                Icons.check_circle_rounded,
                p.success,
                'Kalır: yaptıkların, çalışma kayıtların, konu yüzdelerin, denemelerin, ödevlerin ve serin.',
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: rebuild,
                onChanged: (v) => set(() => rebuild = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Programı da bugünden yeniden kur', style: TextStyle(fontSize: 14)),
                subtitle: const Text('ÇAKIR her güne ne yapacağını baştan dağıtır.', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sıfırla, bugünden başla')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final r = s.resetBacklog();
  final n = rebuild ? s.freshStart() : 0;
  toast(
    context,
    rebuild
        ? 'Sıfırlandı • program bugünden kuruldu ($n görev)'
        : 'Sıfırlandı • ${r.missed + r.gaps} görev silindi. Bugünden temiz başla!',
  );
}

/// Bugün ekranının üstünde: henüz başlangıç günü seçilmemişse gösterilir.
class FreshStartCard extends StatelessWidget {
  const FreshStartCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.settings.startDate != null) return const SizedBox.shrink();
    final p = Palette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.accent.withValues(alpha: 0.28), p.card],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.rocket_launch_rounded, color: p.accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Her şeye bugün başla', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Verilerin kalır. Biriken eski görevler silinir, bugün programın 1. günü olur ve '
            'ÇAKIR her gün ne yapacağını sana verir.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => confirmFreshStart(context),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Bugünden başla'),
          ),
        ],
      ),
    );
  }
}
