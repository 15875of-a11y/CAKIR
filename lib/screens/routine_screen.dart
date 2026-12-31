import 'package:material_ui/material_ui.dart';

import '../fx/alarm_fx.dart';
import '../lock.dart';
import '../models.dart';
import 'lock_screen.dart' show alarmPlan, installClockAlarms;
import '../routine.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

void openRoutineScreen(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoutineScreen()));

({IconData icon, Color color}) blockStyle(Palette p, BlockKind k) => switch (k) {
  BlockKind.school => (icon: Icons.school_rounded, color: p.info),
  BlockKind.commute => (icon: Icons.directions_bus_rounded, color: p.faint),
  BlockKind.dershane => (icon: Icons.co_present_rounded, color: const Color(0xFFA78BFA)),
  BlockKind.library => (icon: Icons.local_library_rounded, color: p.success),
  BlockKind.home => (icon: Icons.home_rounded, color: p.success),
  BlockKind.coach => (icon: Icons.record_voice_over_rounded, color: p.accent),
  BlockKind.other => (icon: Icons.more_horiz_rounded, color: p.muted),
};

String fmtHours(int minutes) {
  if (minutes < 60) return '$minutes dk';
  final h = minutes / 60;
  return '${h.toStringAsFixed(h >= 10 ? 0 : 1).replaceAll('.', ',').replaceAll(',0', '')} sa';
}

class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key});

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  int day = DateTime.now().weekday;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final blocks = s.blocksOn(day);
    final week = weeklyStudyMinutes(s);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Haftalık program'),
        actions: [
          if (MediaQuery.sizeOf(context).width < 600)
            IconButton(
              tooltip: 'Bugünkü alarmları Saat uygulamasına kur',
              onPressed: () => installClockAlarms(context),
              icon: const Icon(Icons.alarm_add_rounded),
            )
          else
            TextButton.icon(
              onPressed: () => installClockAlarms(context),
              icon: const Icon(Icons.alarm_add_rounded, size: 18),
              label: const Text('Bugünkü alarmları Saat\'e kur'),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'copy') {
                final targets = [
                  for (var w = 1; w <= 5; w++)
                    if (w != day) w,
                ];
                final keep = [
                  for (final b in s.routine)
                    if (!targets.contains(b.weekday)) b,
                ];
                s.replaceRoutine([
                  ...keep,
                  for (final w in targets)
                    for (final b in blocks) b.copy()..weekday = w,
                ]);
                toast(context, '${trWeekdays[day - 1]} programı hafta içine kopyalandı');
              } else if (v == 'reset') {
                s.replaceRoutine(defaultRoutine());
                toast(context, 'Başlangıç programı geri yüklendi');
              }
            },
            itemBuilder: (_) => [
              if (day <= 5) PopupMenuItem(value: 'copy', child: Text('Bu günü diğer hafta içi günlere kopyala')),
              const PopupMenuItem(value: 'reset', child: Text('Başlangıç programına dön')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final last = blocks.isEmpty ? hm(16, 0) : blocks.last.end;
          openBlockEditor(
            context,
            RoutineBlock(weekday: day, start: last, end: (last + 60).clamp(0, 24 * 60 - 1), kind: BlockKind.library),
            isNew: true,
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Blok ekle'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 100),
            children: [
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Icon(Icons.local_library_rounded, color: p.success),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Haftada kendi çalışman: ${fmtHours(week)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Kütüphane ve ev blokları, molalar (her 50 dk\'ya 10 dk) düşülerek. '
                            'Plan bu sürelere göre kurulur.',
                            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var w = 1; w <= 7; w++) ...[
                    if (w > 1) const SizedBox(width: 6),
                    Expanded(
                      child: _DayChip(weekday: w, selected: w == day, onTap: () => setState(() => day = w)),
                    ),
                  ],
                ],
              ),
              SectionTitle(
                trWeekdays[day - 1],
                trailing: Text(
                  'Çalışma ${fmtHours(studyMinutesOn(s, day))}',
                  style: TextStyle(color: p.success, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
              if (blocks.isEmpty)
                const Panel(
                  child: EmptyState(
                    icon: Icons.event_available_rounded,
                    title: 'Bu gün boş',
                    message: 'Okul, dershane ya da kütüphane bloğu ekle.',
                  ),
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [for (final b in blocks) _BlockRow(block: b)]),
                ),
              const SizedBox(height: 14),
              Text(
                'İpucu: dershane kütüphanesinde boş hocalara soru sorabilirsin. Takıldığın soruları '
                'gün içinde işaretle, kütüphaneye gidince toplu sor.',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.weekday, required this.selected, required this.onTap});
  final int weekday;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final m = studyMinutesOn(s, weekday);
    final isToday = DateTime.now().weekday == weekday;
    return Material(
      color: selected ? p.accent : p.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? p.accent : (isToday ? p.accent.withValues(alpha: 0.5) : p.border)),
          ),
          child: Column(
            children: [
              Text(
                trWeekdaysShort[weekday - 1],
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: selected ? p.accentInk : p.text),
              ),
              const SizedBox(height: 2),
              Text(
                m == 0 ? '—' : fmtHours(m),
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: selected ? p.accentInk : p.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({required this.block});
  final RoutineBlock block;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final st = blockStyle(p, block.kind);
    return InkWell(
      onTap: () => openBlockEditor(context, block),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fmtHm(block.start), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  Text(fmtHm(block.end), style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ),
            ),
            Container(
              width: 3,
              height: 34,
              decoration: BoxDecoration(color: st.color, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 12),
            Icon(st.icon, color: st.color, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(block.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text('${blockLabels[block.kind]} • ${fmtMinutes(block.length)}', style: TextStyle(color: p.muted, fontSize: 12)),
                  if (block.alarm) ...[const SizedBox(height: 4), _AlarmNote(block: block)],
                ],
              ),
            ),
            IconButton(
              tooltip: block.alarm ? 'Alarmı kapat' : 'Alarm ekle',
              onPressed: () {
                final s = AppScope.read(context);
                block.alarm = !block.alarm;
                s.saveBlock(block);
                if (block.alarm) alarmAskNotify();
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        block.alarm
                            ? 'Çakır alarmı eklendi (${fmtHm(block.start)}). Telefonun Saat uygulamasına da kurmak için:'
                            : 'Alarm kapatıldı',
                      ),
                      action: block.alarm && block.weekday == DateTime.now().weekday
                          ? SnackBarAction(label: 'Saat\'e kur', onPressed: () => installClockAlarms(context))
                          : null,
                      duration: const Duration(seconds: 5),
                    ),
                  );
              },
              icon: Icon(block.alarm ? Icons.alarm_on_rounded : Icons.alarm_add_rounded, color: block.alarm ? p.accent : p.faint),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bloğun altında: alarm saati + o bloğun planı (alarmın açıklaması).
class _AlarmNote extends StatelessWidget {
  const _AlarmNote({required this.block});
  final RoutineBlock block;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final slot = AlarmSlot(block.start, block.name, block: block);
    final isToday = block.weekday == DateTime.now().weekday;
    final plan = isToday ? alarmPlan(s, slot) : const <(String, int)>[];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(color: p.accent.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.alarm_rounded, size: 14, color: p.accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${fmtHm(block.start)} alarm • ${slot.detail}',
                  style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (plan.isNotEmpty) ...[
            const SizedBox(height: 3),
            for (final t in plan.take(4)) Text('• ${t.$1} (~${t.$2} dk)', style: TextStyle(color: p.muted, fontSize: 11.5)),
            if (plan.length > 4) Text('+${plan.length - 4} iş daha', style: TextStyle(color: p.faint, fontSize: 11.5)),
          ] else if (isStudyBlock(block.kind))
            Text(
              isToday ? 'Bu bloğa henüz iş yerleşmedi' : 'Alarm çalınca o günün bu bloktaki işleri yazar',
              style: TextStyle(color: p.faint, fontSize: 11.5),
            ),
        ],
      ),
    );
  }
}

Future<void> openBlockEditor(BuildContext context, RoutineBlock block, {bool isNew = false}) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _BlockEditor(block: block, isNew: isNew),
);

class _BlockEditor extends StatefulWidget {
  const _BlockEditor({required this.block, required this.isNew});
  final RoutineBlock block;
  final bool isNew;

  @override
  State<_BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<_BlockEditor> {
  late final b = widget.block.copy();
  late final title = TextEditingController(text: widget.block.title);

  Future<void> _pick(bool start) async {
    final v = start ? b.start : b.end;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: v ~/ 60, minute: v % 60),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    setState(() {
      final m = hm(t.hour, t.minute);
      if (start) {
        final len = b.length;
        b.start = m;
        if (b.end <= m) b.end = (m + (len > 0 ? len : 60)).clamp(0, 24 * 60 - 1);
      } else {
        b.end = m;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = Palette.of(context);
    final valid = b.end > b.start;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${trWeekdays[b.weekday - 1]} • ${widget.isNew ? 'yeni blok' : 'bloğu düzenle'}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in BlockKind.values)
                ChoiceChip(
                  avatar: Icon(blockStyle(p, k).icon, size: 16),
                  label: Text(blockLabels[k]!),
                  selected: b.kind == k,
                  onSelected: (_) => setState(() => b.kind = k),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TimeBox(label: 'Başlangıç', value: b.start, onTap: () => _pick(true)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TimeBox(label: 'Bitiş', value: b.end, onTap: () => _pick(false)),
              ),
            ],
          ),
          if (!valid)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Bitiş başlangıçtan sonra olmalı', style: TextStyle(color: p.danger, fontSize: 12.5)),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: title,
            decoration: InputDecoration(labelText: 'Açıklama (isteğe bağlı)', hintText: blockLabels[b.kind]),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(b.alarm ? Icons.alarm_on_rounded : Icons.alarm_add_rounded, color: b.alarm ? p.accent : p.muted),
            title: const Text('Bu saatte alarm çal'),
            subtitle: Text(
              b.alarm
                  ? '${fmtHm(b.start)} • ${blockLabels[b.kind]} • ${fmtMinutes(b.length)} — açıklamaya o bloğun planı yazılır'
                  : 'Alarm çalar, "${isStudyBlock(b.kind) ? 'oturuyorum' : 'hazırım'}" yazana kadar susmaz',
            ),
            value: b.alarm,
            onChanged: (v) => setState(() => b.alarm = v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!widget.isNew)
                TextButton.icon(
                  onPressed: () {
                    s.removeBlock(widget.block);
                    Navigator.pop(context);
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                  label: Text('Sil', style: TextStyle(color: p.danger)),
                ),
              const Spacer(),
              FilledButton(
                onPressed: !valid
                    ? null
                    : () {
                        final o = widget.block
                          ..start = b.start
                          ..end = b.end
                          ..kind = b.kind
                          ..title = title.text.trim()
                          ..alarm = b.alarm;
                        if (b.alarm) alarmAskNotify();
                        s.saveBlock(o);
                        Navigator.pop(context);
                      },
                child: const Text('Kaydet'),
              ),
            ],
          ),
        ],
      )),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({required this.label, required this.value, required this.onTap});
  final String label;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      radius: 14,
      color: p.cardHi,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 18, color: p.muted),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: p.muted, fontSize: 11.5)),
              Text(fmtHm(value), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ],
          ),
        ],
      ),
    );
  }
}
