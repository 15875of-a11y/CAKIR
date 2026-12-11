import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../routine.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'routine_screen.dart';

/// Günün saat saat akışı: okul, yol, dershane ve çalışma bloklarına yerleşen işler.
class DayFlowCard extends StatelessWidget {
  const DayFlowCard({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final flow = buildDayFlow(s, day);
    final now = DateTime.now();
    final nowMin = sameDay(now, day) ? now.hour * 60 + now.minute : -1;

    if (flow.items.isEmpty) {
      return Panel(
        onTap: () => openRoutineScreen(context),
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Icon(Icons.view_week_rounded, color: p.muted),
            const SizedBox(width: 12),
            const Expanded(child: Text('Bu gün için program yok. Okul/dershane/kütüphane saatlerini ekle.')),
            Icon(Icons.chevron_right_rounded, color: p.faint),
          ],
        ),
      );
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final it in flow.items) _FlowBlock(item: it, nowMin: nowMin),
          if (flow.overflow.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.danger, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sığmayan ${flow.overflow.length} iş (${fmtMinutes(flow.overflow.fold(0, (a, t) => a + t.minutes))}): '
                      '${flow.overflow.map((t) => t.title).join(', ')}. Ajandadan başka güne kaydır ya da '
                      'eve dönünce kısa bir blok ekle.',
                      style: const TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => openRoutineScreen(context),
              icon: const Icon(Icons.edit_calendar_rounded, size: 16),
              label: const Text('Programı düzenle'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowBlock extends StatelessWidget {
  const _FlowBlock({required this.item, required this.nowMin});
  final FlowItem item;
  final int nowMin;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final b = item.block;
    final st = blockStyle(p, b.kind);
    final active = nowMin >= b.start && nowMin < b.end;
    final past = nowMin >= b.end;
    final study = isStudyBlock(b.kind);
    final free = study ? (b.length * studyEfficiency).round() - item.used : 0;

    return Opacity(
      opacity: past ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
        decoration: BoxDecoration(
          color: active ? st.color.withValues(alpha: 0.10) : null,
          borderRadius: BorderRadius.circular(12),
          border: active ? Border.all(color: st.color.withValues(alpha: 0.5)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Text(fmtHm(b.start), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
                Icon(st.icon, color: st.color, size: 17),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b.name,
                    style: TextStyle(fontWeight: study ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5),
                  ),
                ),
                if (active) Tag('şimdi', color: st.color),
                if (!active) Text(fmtHm(b.end), style: TextStyle(color: p.muted, fontSize: 12)),
              ],
            ),
            if (study) ...[
              for (final t in item.tasks)
                Padding(
                  padding: const EdgeInsets.only(left: 46, top: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text('${t.order}.', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      Icon(
                        t.done
                            ? Icons.check_circle_rounded
                            : (t.homework != null ? Icons.assignment_rounded : Icons.radio_button_unchecked_rounded),
                        size: 15,
                        color: t.done ? p.success : (t.homework != null ? p.accent : p.faint),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${t.title} • ${t.task?.running == true ? '⏱ sürüyor ${fmtMinutes(t.task!.spentSec ~/ 60)}' : t.done ? '✓ ${fmtMinutes(t.minutes)}' : '~${fmtMinutes(t.minutes)}'}',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            color: t.done ? p.muted : p.text,
                            decoration: t.done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (free >= 20)
                Padding(
                  padding: const EdgeInsets.only(left: 46, top: 5),
                  child: Text(
                    item.tasks.isEmpty
                        ? '${fmtMinutes(free)} boş • soru çöz, takıldıklarını boş hocalara sor'
                        : '+${fmtMinutes(free)} boş • soru çöz / hocaya soru sor',
                    style: TextStyle(color: p.success, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
