import 'package:material_ui/material_ui.dart';

import '../cloud/cloud.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'admin/admin_screen.dart';

/// Bugün ekranının üstünde: admin ise panel düğmesi.
class AdminButton extends StatelessWidget {
  const AdminButton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        if (!cloud.isAdmin) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton.filledTonal(
            style: IconButton.styleFrom(backgroundColor: p.card, side: BorderSide(color: p.border)),
            onPressed: () => openAdminPanel(context, cloud.adminSource()),
            icon: Icon(Icons.admin_panel_settings_rounded, color: p.accent),
            tooltip: 'Admin paneli',
          ),
        );
      },
    );
  }
}

/// Yöneticiden gelen mesajlar.
class InboxCard extends StatelessWidget {
  const InboxCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        if (cloud.inbox.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
          child: Column(
            children: [
              for (final m in cloud.inbox)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    borderColor: (m.important ? p.danger : p.accent).withValues(alpha: 0.55),
                    padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(Icons.campaign_rounded, color: m.important ? p.danger : p.accent, size: 20),
                          const SizedBox(width: 8),
                          Text('Yöneticiden', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                          const Spacer(),
                          Text(fmtDateShort(m.createdAt), style: TextStyle(color: p.muted, fontSize: 11.5)),
                          const SizedBox(width: 6),
                        ]),
                        const SizedBox(height: 6),
                        Text(m.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        if (m.body.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(m.body, style: const TextStyle(height: 1.4)),
                        ],
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => cloud.dismiss(m),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Tamam'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
