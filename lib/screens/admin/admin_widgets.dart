import 'package:material_ui/material_ui.dart';

import '../../cloud/admin_data.dart';
import '../../cloud/admin_source.dart';
import '../../routine.dart';
import '../../theme.dart';
import '../../util.dart';
import '../../widgets/common.dart';

const activityLabels = {
  'task_done': 'Görev bitti',
  'questions': 'Soru kaydı',
  'homework_done': 'Ödev bitti',
  'exam': 'Deneme',
};

IconData activityIcon(String kind) => switch (kind) {
      'task_done' => Icons.task_alt_rounded,
      'questions' => Icons.edit_note_rounded,
      'homework_done' => Icons.assignment_turned_in_rounded,
      'exam' => Icons.insights_rounded,
      _ => Icons.bolt_rounded,
    };

IconData commandIcon(String kind) => switch (kind) {
      'message' => Icons.campaign_rounded,
      'task' => Icons.checklist_rounded,
      'homework' => Icons.assignment_rounded,
      'goal' => Icons.flag_rounded,
      _ => Icons.send_rounded,
    };

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.profile, this.online = false, this.size = 40});
  final CloudProfile profile;
  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final hue = (profile.id.hashCode % 360).abs().toDouble();
    final c = HSLColor.fromAHSL(1, hue, 0.55, 0.55).toColor();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.22), shape: BoxShape.circle),
            child: Text(profile.initial, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: size * 0.42)),
          ),
          if (online)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: size * 0.32,
                height: size * 0.32,
                decoration: BoxDecoration(color: p.success, shape: BoxShape.circle, border: Border.all(color: p.card, width: 2)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Son günlerin sütun grafiği (dakika).
class DayBars extends StatelessWidget {
  const DayBars({super.key, required this.values, required this.now, this.color, this.height = 120});
  final List<int> values;
  final DateTime now;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = color ?? p.accent;
    final max = values.fold(1, (a, b) => b > a ? b : a);
    final total = values.fold(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Toplam ${fmtMinutes(total)} • günde ortalama ${total > 0 && total < values.length ? '<1 dk' : fmtMinutes((total / values.length).round())}', style: TextStyle(color: p.muted, fontSize: 12.5)),
        const SizedBox(height: 12),
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < values.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          values[i] == 0 ? '' : (values[i] >= 60 ? '${(values[i] / 60).toStringAsFixed(1).replaceAll('.', ',')} sa' : '${values[i]} dk'),
                          style: TextStyle(fontSize: 10.5, color: p.muted, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: ((height - 34) * values[i] / max).clamp(3, height - 34).toDouble(),
                          decoration: BoxDecoration(
                            color: i == values.length - 1 ? c : c.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          trWeekdaysShort[addDays(dayOf(now), i - values.length + 1).weekday - 1],
                          style: TextStyle(fontSize: 10.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

const trWeekdaysShort = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

class AlertRow extends StatelessWidget {
  const AlertRow({super.key, required this.icon, required this.color, required this.text, this.onTap});
  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        onTap: onTap,
        leading: Icon(icon, color: color, size: 20),
        title: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        trailing: const Icon(Icons.chevron_right_rounded, size: 18),
      );
}

class UserCard extends StatelessWidget {
  const UserCard({super.key, required this.summary, required this.now, this.onTap});
  final UserSummary summary;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = summary;
    final u = s.profile;
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(profile: u, online: s.online),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(child: Text(u.displayName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                      if (u.isAdmin) ...[const SizedBox(width: 6), Tag('Admin', color: p.accent)],
                      if (u.disabled) ...[const SizedBox(width: 6), Tag('Donduruldu', color: p.danger)],
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      s.online ? 'Çevrimiçi • bugün ${fmtMinutes(s.todayMin)}' : 'Son görülme ${fmtAgo(u.lastSeen, now)}',
                      style: TextStyle(color: s.online ? p.success : p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: [
            _mini(p, Icons.today_rounded, 'Bugün', fmtMinutes(s.todayMin)),
            _mini(p, Icons.date_range_rounded, 'Hafta', fmtMinutes(s.weekMin)),
            _mini(p, Icons.login_rounded, 'Giriş', '${s.loginsWeek}'),
            _mini(p, Icons.edit_note_rounded, 'Soru', '${s.weekQuestions}'),
          ]),
          const SizedBox(height: 8),
          Bar(
            value: s.weekTarget == 0 ? 0 : (s.weekQuestions / s.weekTarget).clamp(0, 1).toDouble(),
            color: s.behindOn(now) ? p.danger : p.success,
          ),
          const SizedBox(height: 4),
          Text(
            'Haftalık soru ${s.weekQuestions}/${s.weekTarget}'
            '${s.weekStudyMin > 0 ? ' • çalışma ${fmtMinutes(s.weekStudyMin)}' : ''}'
            '${s.openCommands > 0 ? ' • ${s.openCommands} açık görev' : ''}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _mini(Palette p, IconData i, String l, String v) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            Text(l, style: TextStyle(color: p.muted, fontSize: 11.5)),
          ],
        ),
      );
}

class UserFilter extends StatelessWidget {
  const UserFilter({super.key, required this.snap, required this.value, required this.onChanged});
  final AdminSnapshot snap;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
        initialValue: value,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.person_rounded), labelText: 'Kullanıcı'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Herkes')),
          for (final u in snap.profiles) DropdownMenuItem(value: u.id, child: Text(u.displayName)),
        ],
        onChanged: onChanged,
      );
}

class SessionRow extends StatelessWidget {
  const SessionRow({super.key, required this.session, required this.snap, this.showUser = true, this.onTap});
  final CloudSession session;
  final AdminSnapshot snap;
  final bool showUser;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = session;
    final live = snap.now.difference(s.lastPing).inSeconds <= 150;
    final u = snap.profile(s.userId);
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: u == null ? const Icon(Icons.person_off_rounded) : UserAvatar(profile: u, online: live, size: 32),
      title: Text(
        showUser ? (u?.displayName ?? 'Silinmiş') : '${fmtClockHm(s.startedAt)} – ${live ? 'şu an' : fmtClockHm(s.lastPing)}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [if (showUser) '${fmtClockHm(s.startedAt)} – ${live ? 'şu an' : fmtClockHm(s.lastPing)}', if (s.platform.isNotEmpty) s.platform].join(' • '),
        style: TextStyle(color: p.muted, fontSize: 12),
      ),
      trailing: Text(fmtMinutes(s.seconds ~/ 60), style: TextStyle(fontWeight: FontWeight.w800, color: live ? p.success : p.text)),
    );
  }
}

class ActivityRow extends StatelessWidget {
  const ActivityRow({super.key, required this.activity, required this.now, this.who, this.subject, this.onTap});
  final CloudActivity activity;
  final DateTime now;
  final String? who;
  final String? subject;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final a = activity;
    final parts = <String>[
      if (a.questions > 0) '${a.questions} soru${a.correct + a.wrong > 0 ? ' (${a.correct}D ${a.wrong}Y)' : ''}',
      if (a.minutes > 0) fmtMinutes(a.minutes),
      if (a.meta['net'] != null) '${fmtNet((a.meta['net'] as num).toDouble())} net',
      ?subject,
    ];
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Icon(activityIcon(a.kind), color: p.accent, size: 22),
      title: Text(
        '${who == null ? '' : '$who • '}${a.title.isEmpty ? (activityLabels[a.kind] ?? a.kind) : a.title}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: parts.isEmpty ? null : Text(parts.join(' • '), style: TextStyle(color: p.muted, fontSize: 12)),
      trailing: Text(
        sameDay(a.at, now) ? fmtClockHm(a.at) : '${fmtDateShort(a.at)}\n${fmtClockHm(a.at)}',
        textAlign: TextAlign.right,
        style: TextStyle(color: p.muted, fontSize: 11.5),
      ),
    );
  }
}

class CommandCard extends StatelessWidget {
  const CommandCard({super.key, required this.command, required this.snap, this.onTap});
  final CloudCommand command;
  final AdminSnapshot snap;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = command;
    final pr = snap.progressOf(c);
    final doneLabel = c.kind == 'message' ? 'Okudu' : 'Yaptı';
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: c.important && c.active ? p.accent.withValues(alpha: 0.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Tag(commandKindLabels[c.kind] ?? c.kind, icon: commandIcon(c.kind), color: p.accent),
            const SizedBox(width: 6),
            Tag(snap.nameOf(c.target), icon: c.target == null ? Icons.groups_rounded : Icons.person_rounded),
            if (c.important) ...[const SizedBox(width: 6), Tag('Önemli', color: p.danger)],
            if (!c.active) ...[const SizedBox(width: 6), Tag('Durduruldu', color: p.muted)],
            const Spacer(),
            Text(fmtAgo(c.createdAt, snap.now), style: TextStyle(color: p.muted, fontSize: 11.5)),
          ]),
          const SizedBox(height: 8),
          Text(c.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          if (c.body.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(c.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
          ],
          const SizedBox(height: 6),
          Text(
            [
              if (c.questions > 0) c.kind == 'goal' ? 'haftalık ${c.questions} soru' : '${c.questions} soru',
              if (c.minutes > 0) fmtMinutes(c.minutes),
              if (c.due != null) '${c.kind == 'homework' ? 'teslim' : 'tarih'} ${fmtDateShort(c.due!)}',
            ].join(' • '),
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Bar(value: pr.targets == 0 ? 0 : pr.done / pr.targets, color: p.success),
          const SizedBox(height: 4),
          Text('Gördü ${pr.seen}/${pr.targets} • $doneLabel ${pr.done}/${pr.targets}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Komut ayrıntısı: kim gördü, kim yaptı; durdur / sil.
Future<void> showCommandDetail(BuildContext context, AdminSource source, AdminSnapshot snap, CloudCommand c, Future<void> Function() onRefresh) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final p = Palette.of(ctx);
      final targets = snap.targetsOf(c);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
          children: [
            Text(c.title, style: Theme.of(ctx).textTheme.titleLarge),
            if (c.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.body, style: TextStyle(color: p.muted))),
            const SizedBox(height: 6),
            Text('${commandKindLabels[c.kind]} • ${snap.nameOf(c.target)} • ${fmtDateShort(c.createdAt)} ${fmtClockHm(c.createdAt)}', style: TextStyle(color: p.muted, fontSize: 12.5)),
            const SectionTitle('Kişiler'),
            for (final u in targets)
              Builder(builder: (_) {
                final r = snap.receipt(c.id, u.id);
                final status = r == null
                    ? 'Henüz görmedi'
                    : r.done
                        ? '${c.kind == 'message' ? 'Okudu' : 'Yaptı'} ${fmtAgo(r.doneAt ?? r.seenAt, snap.now)}'
                            '${r.questions > 0 ? ' • ${r.questions} soru' : ''}${r.minutes > 0 ? ' • ${fmtMinutes(r.minutes)}' : ''}'
                            '${r.reply.isNotEmpty ? ' • "${r.reply}"' : ''}'
                        : 'Gördü ${fmtAgo(r.seenAt, snap.now)}';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(profile: u, online: u.onlineAt(snap.now), size: 34),
                  title: Text(u.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(status, style: TextStyle(fontSize: 12.5, color: r?.done == true ? p.success : p.muted)),
                  trailing: Icon(
                    r == null ? Icons.radio_button_unchecked_rounded : (r.done ? Icons.check_circle_rounded : Icons.visibility_rounded),
                    color: r?.done == true ? p.success : p.muted,
                  ),
                );
              }),
            if (targets.isEmpty) Text('Hedef kullanıcı yok.', style: TextStyle(color: p.muted)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await source.setCommandActive(c.id, !c.active);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await onRefresh();
                  },
                  icon: Icon(c.active ? Icons.pause_circle_rounded : Icons.play_circle_rounded),
                  label: Text(c.active ? 'Durdur' : 'Yeniden aç'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: ctx,
                      builder: (d) => AlertDialog(
                        title: const Text('Komut silinsin mi?'),
                        content: const Text('Kayıtları da silinir. Kullanıcıların planına eklenmiş görevler onlarda kalır.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
                          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await source.deleteCommand(c.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await onRefresh();
                  },
                  icon: const Icon(Icons.delete_rounded),
                  label: const Text('Sil'),
                ),
              ),
            ]),
          ],
        ),
      );
    },
  );
}

/// Ders seçimi için kısa liste.
List<(String, String)> subjectChoices(BuildContext context) {
  final s = AppScope.of(context);
  return [
    for (final e in s.curriculum.exams)
      for (final sub in e.subjects) (sub.id, subjectName(s, sub.id)),
  ];
}
