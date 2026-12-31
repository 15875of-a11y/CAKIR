import 'package:material_ui/material_ui.dart';

import '../../cloud/admin_data.dart';
import '../../cloud/admin_source.dart';
import '../../cloud/app_usage.dart';
import '../../routine.dart';
import '../../theme.dart';
import '../../util.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

/// Tek kullanıcının ayrıntısı: süreler, girişler, etkinlik, komutlar ve yönetim.
class UserDetailScreen extends StatefulWidget {
  const UserDetailScreen({super.key, required this.source, required this.snap, required this.userId, required this.onCompose});
  final AdminSource source;
  final AdminSnapshot snap;
  final String userId;
  final VoidCallback onCompose;

  @override
  State<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<UserDetailScreen> {
  late AdminSnapshot snap = widget.snap;
  late Future<List<AppEvent>> _usage = widget.source.appEvents(widget.userId);

  Future<void> _reload() async {
    final s = await widget.source.load();
    if (mounted) {
      setState(() {
        snap = s;
        _usage = widget.source.appEvents(widget.userId);
      });
    }
  }

  Future<void> _act(Future<void> Function() fn) async {
    try {
      await fn();
      await _reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Olmadı: $e')));
    }
  }

  Future<String?> _prompt(String title, String initial, {int lines = 1}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: TextField(controller: c, autofocus: true, minLines: lines, maxLines: lines + 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final u = snap.profile(widget.userId);
    if (u == null) return const Scaffold(body: Center(child: Text('Kullanıcı bulunamadı')));
    final sum = summarize(snap, u);
    final now = snap.now;
    final sessions = snap.sessionsOf(u.id)..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final acts = snap.activityOf(u.id);
    final cmds = snap.commandsFor(u.id);
    final avgSession = sessions.isEmpty ? 0 : sessions.fold(0, (a, x) => a + x.seconds) ~/ sessions.length ~/ 60;
    final st = u.stats;

    return Scaffold(
      appBar: AppBar(
        title: Text(u.displayName),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'rename':
                  final n = await _prompt('İsim', u.name);
                  if (n != null) _act(() => widget.source.rename(u.id, n.trim()));
                case 'role':
                  _act(() => widget.source.setRole(u.id, u.isAdmin ? 'user' : 'admin'));
                case 'block':
                  _act(() => widget.source.setDisabled(u.id, !u.disabled));
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'rename', child: Text('İsmi düzenle')),
              PopupMenuItem(value: 'role', child: Text(u.isAdmin ? 'Adminliği kaldır' : 'Admin yap')),
              PopupMenuItem(value: 'block', child: Text(u.disabled ? 'Hesabı aç' : 'Hesabı dondur')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          widget.onCompose();
        },
        icon: const Icon(Icons.send_rounded),
        label: const Text('Komut gönder'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                Panel(
                  child: Row(children: [
                    UserAvatar(profile: u, online: sum.online, size: 54),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u.displayName, style: Theme.of(context).textTheme.titleLarge),
                        if (u.email.isNotEmpty) Text(u.email, style: TextStyle(color: p.muted, fontSize: 12.5)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          if (sum.online) Tag('Çevrimiçi', color: p.success, icon: Icons.circle) else Tag('Son görülme ${fmtAgo(u.lastSeen, now)}'),
                          if (u.isAdmin) Tag('Admin', color: p.accent),
                          if (u.disabled) Tag('Donduruldu', color: p.danger),
                          Tag('Kayıt ${fmtDateShort(u.createdAt)}'),
                          if (st['fd'] != null) Tag('${st['fd']}'),
                        ]),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                LayoutBuilder(builder: (context, c) {
                  final w = c.maxWidth > 640 ? (c.maxWidth - 30) / 4 : (c.maxWidth - 10) / 2;
                  final tiles = [
                    StatTile(label: 'Bugün uygulamada', value: fmtMinutes(sum.todayMin), icon: Icons.today_rounded, sub: '${sum.loginsToday} giriş'),
                    StatTile(label: 'Bu hafta uygulamada', value: fmtMinutes(sum.weekMin), icon: Icons.date_range_rounded, color: p.info, sub: '${sum.loginsWeek} giriş • ort. ${fmtMinutes(avgSession)}'),
                    StatTile(label: 'Haftalık soru', value: '${sum.weekQuestions}/${sum.weekTarget}', icon: Icons.edit_note_rounded, color: sum.behindOn(now) ? p.danger : p.success),
                    StatTile(label: 'Bu hafta çalışma', value: fmtMinutes(sum.weekStudyMin), icon: Icons.timer_rounded, sub: u.stat('dm') > 0 ? 'bugün ${fmtMinutes(u.stat('dm'))}' : null),
                    if (st['tt'] != null) StatTile(label: 'Bugünkü plan', value: '${u.stat('td')}/${u.stat('tt')}', icon: Icons.checklist_rounded, sub: 'görev bitti'),
                    if (st['tp'] != null) StatTile(label: 'Biten konu', value: '${u.stat('tp')}/${u.stat('tpa')}', icon: Icons.account_tree_rounded),
                    if (st['ln'] != null) StatTile(label: 'Son deneme', value: '${fmtNet(u.statD('ln')!)} net', icon: Icons.insights_rounded, sub: '${st['lk'] ?? ''} ${st['ld'] ?? ''}'),
                    if (st['hw'] != null) StatTile(label: 'Açık ödev', value: '${u.stat('hw')}', icon: Icons.assignment_rounded, sub: '${sum.openCommands} senden'),
                  ];
                  return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
                }),
                if (u.statsAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text('Özet güncelleme: ${fmtAgo(u.statsAt, now)}', style: TextStyle(color: p.muted, fontSize: 11.5)),
                  ),
                const SectionTitle('Son 7 gün • uygulamada'),
                Panel(child: DayBars(values: dailyAppMinutes(sessions, now), now: now, color: p.info)),
                FutureBuilder<List<AppEvent>>(
                  future: _usage,
                  builder: (context, f) {
                    final evs = f.data ?? const <AppEvent>[];
                    final spans = buildSpans(evs, now);
                    final d = usageOn(spans, dayOf(now));
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SectionTitle('$trackedApp • otomatik takip'),
                      Panel(
                        child: evs.isEmpty
                            ? Text(
                                f.connectionState == ConnectionState.waiting ? 'Yükleniyor…' : 'Kayıt yok. Kullanıcı Kısayollar otomasyonunu kurmamış.',
                                style: TextStyle(color: p.muted),
                              )
                            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(
                                  d.sessions == 0
                                      ? 'Bugün çalışma yok'
                                      : 'Bugün ${fmtMinutes(d.minutes)} • ${d.sessions} oturum • ${fmtClockHm(d.first!)}–${spans.any((x) => x.live) ? 'şu an' : fmtClockHm(d.last!)}'
                                          '${d.breaks.isEmpty ? '' : ' • ${d.breaks.length} ara (${fmtMinutes(d.breaks.fold(0, (a, b) => a + b))})'}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 12),
                                DayBars(values: dailyUsageMinutes(spans, now), now: now, color: p.success),
                              ]),
                      ),
                    ]);
                  },
                ),
                SectionTitle('Admin notu', trailing: TextButton(
                  onPressed: () async {
                    final n = await _prompt('Admin notu (sadece sen görürsün)', u.adminNote, lines: 3);
                    if (n != null) _act(() => widget.source.setNote(u.id, n.trim()));
                  },
                  child: const Text('Düzenle'),
                )),
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Text(u.adminNote.isEmpty ? 'Not yok. Koçluk görüşmesi, hedefler, dikkat edilecekler…' : u.adminNote, style: TextStyle(color: u.adminNote.isEmpty ? p.muted : p.text, height: 1.4)),
                ),
                SectionTitle('Komutlar (${cmds.length})'),
                if (cmds.isEmpty) Text('Bu kullanıcıya komut gönderilmedi.', style: TextStyle(color: p.muted)),
                for (final c in cmds.take(20))
                  Builder(builder: (_) {
                    final r = snap.receipt(c.id, u.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        onTap: () => showCommandDetail(context, widget.source, snap, c, _reload),
                        child: Row(children: [
                          Icon(commandIcon(c.kind), color: p.accent, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                '${commandKindLabels[c.kind]} • ${c.target == null ? 'herkese' : 'kişiye özel'} • ${fmtDateShort(c.createdAt)}',
                                style: TextStyle(color: p.muted, fontSize: 12),
                              ),
                            ]),
                          ),
                          Tag(
                            r == null ? 'Görmedi' : (r.done ? (c.kind == 'message' ? 'Okudu' : 'Yaptı') : 'Gördü'),
                            color: r?.done == true ? p.success : (r == null ? p.danger : p.muted),
                          ),
                        ]),
                      ),
                    );
                  }),
                SectionTitle('Girişler (${sessions.length})'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: sessions.isEmpty
                      ? Padding(padding: const EdgeInsets.all(14), child: Text('Son 14 günde giriş yok.', style: TextStyle(color: p.muted)))
                      : Column(children: [
                          for (final x in sessions.take(40))
                            ListTile(
                              dense: true,
                              leading: Icon(Icons.login_rounded, color: now.difference(x.lastPing).inSeconds <= 150 ? p.success : p.muted, size: 20),
                              title: Text(
                                '${relativeDay(dayOf(x.startedAt))} ${fmtClockHm(x.startedAt)} – ${now.difference(x.lastPing).inSeconds <= 150 ? 'şu an' : fmtClockHm(x.lastPing)}',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(x.platform, style: TextStyle(color: p.muted, fontSize: 12)),
                              trailing: Text(fmtMinutes(x.seconds ~/ 60), style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                        ]),
                ),
                SectionTitle('Etkinlik (${acts.length})'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: acts.isEmpty
                      ? Padding(padding: const EdgeInsets.all(14), child: Text('Etkinlik yok.', style: TextStyle(color: p.muted)))
                      : Column(children: [
                          for (final a in acts.take(60)) ActivityRow(activity: a, now: now, subject: a.subject == null ? null : subjectName(s, a.subject)),
                        ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
