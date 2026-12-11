import 'package:material_ui/material_ui.dart';

import '../../cloud/admin_data.dart';
import '../../cloud/admin_source.dart';
import '../../routine.dart';
import '../../theme.dart';
import '../../util.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';
import 'command_composer.dart';
import 'user_detail.dart';

void openAdminPanel(BuildContext context, AdminSource source) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminScreen(source: source)));

/// Admin paneli: kullanıcılar, girişler, süreler, komutlar ve etkinlik.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.source});
  final AdminSource source;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 5, vsync: this);
  AdminSnapshot? snap;
  Object? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final s = await widget.source.load();
      if (mounted) {
        setState(() {
          snap = s;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _compose({String? target}) async {
    final sent = await openCommandComposer(context, widget.source, snap!, target: target);
    if (sent == true) _load();
  }

  void _openUser(CloudProfile p) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => UserDetailScreen(source: widget.source, snap: snap!, userId: p.id, onCompose: () => _compose(target: p.id)),
    ));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin paneli'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: loading ? null : _load,
            icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Genel'),
            Tab(text: 'Kullanıcılar'),
            Tab(text: 'Komutlar'),
            Tab(text: 'Girişler'),
            Tab(text: 'Etkinlik'),
          ],
        ),
      ),
      floatingActionButton: snap == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _compose(),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Komut gönder'),
            ),
      body: Column(
        children: [
          if (widget.source.demo)
            Container(
              width: double.infinity,
              color: p.info.withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Önizleme: örnek kullanıcılar. Bulut bağlanınca gerçek veriler gelir.',
                style: TextStyle(color: p.info, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          Expanded(
            child: snap == null
                ? Center(
                    child: error != null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Text('Veriler alınamadı:\n$error', textAlign: TextAlign.center, style: TextStyle(color: p.danger)),
                              const SizedBox(height: 12),
                              OutlinedButton(onPressed: _load, child: const Text('Tekrar dene')),
                            ]),
                          )
                        : const CircularProgressIndicator(),
                  )
                : TabBarView(
                    controller: tabs,
                    children: [
                      _Overview(snap: snap!, onUser: _openUser, onRefresh: _load, onTab: tabs.animateTo),
                      _Users(snap: snap!, onUser: _openUser, onRefresh: _load),
                      _Commands(snap: snap!, source: widget.source, onRefresh: _load),
                      _Logins(snap: snap!, onUser: _openUser, onRefresh: _load),
                      _Activity(snap: snap!, onUser: _openUser, onRefresh: _load),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

Widget _page(Future<void> Function() onRefresh, List<Widget> children) => RefreshIndicator(
      onRefresh: onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: children,
          ),
        ),
      ),
    );

// ---------------------------------------------------------------------------
// Genel
// ---------------------------------------------------------------------------

class _Overview extends StatelessWidget {
  const _Overview({required this.snap, required this.onUser, required this.onRefresh, required this.onTab});
  final AdminSnapshot snap;
  final ValueChanged<int> onTab;
  final void Function(CloudProfile) onUser;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = snap.now;
    final users = [for (final u in snap.profiles) if (!u.disabled) u];
    final sums = [for (final u in users) summarize(snap, u)];
    final online = sums.where((s) => s.online).toList();
    final todayUsers = sums.where((s) => s.loginsToday > 0).length;
    final todayMin = sums.fold(0, (a, s) => a + s.todayMin);
    final weekQ = sums.fold(0, (a, s) => a + s.weekQuestions);
    final weekMin = sums.fold(0, (a, s) => a + s.weekMin);
    final daily = dailyAppMinutes(snap.sessions, now);
    final students = sums.where((s) => !s.profile.isAdmin).toList();
    final inactive = students.where((s) => s.inactive(now)).toList();
    final behind = students.where((s) => !s.inactive(now) && s.behindOn(now)).toList();
    final open = students.where((s) => s.openCommands > 0).toList();
    final top = [...students]..sort((a, b) => b.weekQuestions.compareTo(a.weekQuestions));

    return _page(onRefresh, [
      const SizedBox(height: 4),
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        final tiles = [
          StatTile(label: 'Kullanıcı', value: '${snap.profiles.length}', icon: Icons.group_rounded, sub: '${snap.profiles.where((u) => u.disabled).length} dondurulmuş'),
          StatTile(label: 'Şu an çevrimiçi', value: '${online.length}', icon: Icons.circle, color: p.success),
          StatTile(label: 'Bugün giren', value: '$todayUsers', icon: Icons.login_rounded, color: p.info, sub: 'toplam ${fmtMinutes(todayMin)}'),
          StatTile(label: 'Bu hafta soru', value: fmtInt(weekQ), icon: Icons.edit_note_rounded, sub: 'uygulamada ${fmtMinutes(weekMin)}'),
        ];
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: c.maxWidth > 640 ? (c.maxWidth - 30) / 4 : w, child: t)]);
      }),
      const SectionTitle('Şu an uygulamada'),
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: online.isEmpty
            ? Text('Şu an kimse çevrimiçi değil.', style: TextStyle(color: p.muted))
            : Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in online)
                    ActionChip(
                      avatar: UserAvatar(profile: s.profile, online: true, size: 22),
                      label: Text('${s.profile.displayName} • ${fmtMinutes(s.todayMin)}'),
                      onPressed: () => onUser(s.profile),
                    ),
                ],
              ),
      ),
      const SectionTitle('Son 7 gün • uygulamada geçen toplam süre'),
      Panel(child: DayBars(values: daily, now: now, color: p.accent)),
      if (inactive.isNotEmpty || behind.isNotEmpty || open.isNotEmpty) ...[
        const SectionTitle('Dikkat'),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final s in inactive)
              AlertRow(
                icon: Icons.bedtime_rounded,
                color: p.danger,
                text: '${s.profile.displayName} ${fmtAgo(s.profile.lastSeen, now)} girdi',
                onTap: () => onUser(s.profile),
              ),
            for (final s in behind)
              AlertRow(
                icon: Icons.trending_down_rounded,
                color: p.accent,
                text: '${s.profile.displayName} soru hedefinin gerisinde: ${s.weekQuestions}/${s.weekTarget}',
                onTap: () => onUser(s.profile),
              ),
            if (open.length <= 3)
              for (final s in open)
                AlertRow(
                  icon: Icons.assignment_late_rounded,
                  color: p.info,
                  text: '${s.profile.displayName}: ${s.openCommands} görev/ödev bitmedi',
                  onTap: () => onUser(s.profile),
                )
            else
              AlertRow(
                icon: Icons.assignment_late_rounded,
                color: p.info,
                text: '${open.length} kişinin bitmemiş görev/ödevi var: '
                    '${open.take(3).map((s) => s.profile.displayName.split(' ').first).join(', ')}…',
                onTap: () => onTab(2),
              ),
          ]),
        ),
      ],
      const SectionTitle('Bu hafta en çok soru'),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          if (top.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text('Bu hafta henüz soru girilmedi.', style: TextStyle(color: p.muted)),
            ),
          for (var i = 0; i < top.length && i < 5; i++)
            ListTile(
              dense: true,
              onTap: () => onUser(top[i].profile),
              leading: SizedBox(
                width: 26,
                child: Text('${i + 1}.', style: TextStyle(fontWeight: FontWeight.w800, color: i == 0 ? p.accent : p.muted)),
              ),
              title: Text(top[i].profile.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Bar(value: top[i].weekTarget == 0 ? 0 : (top[i].weekQuestions / top[i].weekTarget).clamp(0, 1).toDouble()),
              ),
              trailing: Text('${top[i].weekQuestions}/${top[i].weekTarget}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Kullanıcılar
// ---------------------------------------------------------------------------

class _Users extends StatefulWidget {
  const _Users({required this.snap, required this.onUser, required this.onRefresh});
  final AdminSnapshot snap;
  final void Function(CloudProfile) onUser;
  final Future<void> Function() onRefresh;

  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  String q = '';
  int sort = 0; // 0 son görülme, 1 soru, 2 süre, 3 ad

  @override
  Widget build(BuildContext context) {
    final snap = widget.snap;
    var list = [
      for (final u in snap.profiles)
        if (q.isEmpty || fold('${u.name} ${u.email}').contains(fold(q))) summarize(snap, u),
    ];
    switch (sort) {
      case 0:
        list.sort((a, b) => (b.profile.lastSeen ?? DateTime(2000)).compareTo(a.profile.lastSeen ?? DateTime(2000)));
      case 1:
        list.sort((a, b) => b.weekQuestions.compareTo(a.weekQuestions));
      case 2:
        list.sort((a, b) => b.weekMin.compareTo(a.weekMin));
      case 3:
        list.sort((a, b) => fold(a.profile.displayName).compareTo(fold(b.profile.displayName)));
    }
    return _page(widget.onRefresh, [
      const SizedBox(height: 4),
      TextField(
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'İsim ya da e-posta ara'),
        onChanged: (v) => setState(() => q = v),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        for (final (i, l) in const ['Son görülme', 'Soru', 'Süre', 'Ad'].indexed)
          ChoiceChip(label: Text(l), selected: sort == i, onSelected: (_) => setState(() => sort = i)),
      ]),
      const SizedBox(height: 10),
      for (final s in list) ...[UserCard(summary: s, now: snap.now, onTap: () => widget.onUser(s.profile)), const SizedBox(height: 10)],
      if (list.isEmpty) const EmptyState(icon: Icons.person_search_rounded, title: 'Kullanıcı yok', message: 'Kayıt olanlar burada görünür.'),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Komutlar
// ---------------------------------------------------------------------------

class _Commands extends StatelessWidget {
  const _Commands({required this.snap, required this.source, required this.onRefresh});
  final AdminSnapshot snap;
  final AdminSource source;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return _page(onRefresh, [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
        child: Text(
          'Görev kullanıcının bugünkü planına, ödev dershane ödevlerine eklenir; soru hedefi haftalık hedefini değiştirir, '
          'mesaj Bugün ekranında kart olarak çıkar. Kullanıcı uygulamayı açınca (en geç 2 dk içinde) alır.',
          style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.45),
        ),
      ),
      for (final c in snap.commands) ...[
        CommandCard(command: c, snap: snap, onTap: () => showCommandDetail(context, source, snap, c, onRefresh)),
        const SizedBox(height: 10),
      ],
      if (snap.commands.isEmpty)
        const EmptyState(icon: Icons.send_rounded, title: 'Henüz komut yok', message: 'Sağ alttaki "Komut gönder" ile herkese ya da seçtiklerine görev, ödev veya mesaj gönder.'),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Girişler
// ---------------------------------------------------------------------------

class _Logins extends StatefulWidget {
  const _Logins({required this.snap, required this.onUser, required this.onRefresh});
  final AdminSnapshot snap;
  final void Function(CloudProfile) onUser;
  final Future<void> Function() onRefresh;

  @override
  State<_Logins> createState() => _LoginsState();
}

class _LoginsState extends State<_Logins> {
  String? user;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final snap = widget.snap;
    final list = [for (final s in snap.sessions) if (user == null || s.userId == user) s]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final days = <DateTime, List<CloudSession>>{};
    for (final s in list) {
      days.putIfAbsent(dayOf(s.startedAt), () => []).add(s);
    }
    return _page(widget.onRefresh, [
      const SizedBox(height: 4),
      UserFilter(snap: snap, value: user, onChanged: (v) => setState(() => user = v)),
      for (final e in days.entries) ...[
        SectionTitle(
          '${relativeDay(e.key)} • ${fmtDateShort(e.key)}',
          trailing: Text(
            '${e.value.length} giriş • ${fmtMinutes(appSecondsOn(e.value, e.key) ~/ 60)}',
            style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final s in e.value) SessionRow(session: s, snap: snap, showUser: user == null, onTap: () => widget.onUser(snap.profile(s.userId)!)),
          ]),
        ),
      ],
      if (list.isEmpty) const EmptyState(icon: Icons.login_rounded, title: 'Giriş kaydı yok', message: 'Son 14 günün girişleri burada görünür.'),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Etkinlik
// ---------------------------------------------------------------------------

class _Activity extends StatefulWidget {
  const _Activity({required this.snap, required this.onUser, required this.onRefresh});
  final AdminSnapshot snap;
  final void Function(CloudProfile) onUser;
  final Future<void> Function() onRefresh;

  @override
  State<_Activity> createState() => _ActivityState();
}

class _ActivityState extends State<_Activity> {
  String? user;
  String? kind;

  @override
  Widget build(BuildContext context) {
    final snap = widget.snap;
    final s = AppScope.of(context);
    final list = [
      for (final a in snap.activity)
        if ((user == null || a.userId == user) && (kind == null || a.kind == kind)) a,
    ];
    return _page(widget.onRefresh, [
      const SizedBox(height: 4),
      UserFilter(snap: snap, value: user, onChanged: (v) => setState(() => user = v)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 6, children: [
        ChoiceChip(label: const Text('Hepsi'), selected: kind == null, onSelected: (_) => setState(() => kind = null)),
        for (final e in activityLabels.entries)
          ChoiceChip(label: Text(e.value), selected: kind == e.key, onSelected: (_) => setState(() => kind = e.key)),
      ]),
      const SizedBox(height: 10),
      if (list.isNotEmpty)
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final a in list.take(300))
              ActivityRow(
                activity: a,
                who: user == null ? snap.nameOf(a.userId) : null,
                subject: a.subject == null ? null : subjectName(s, a.subject),
                now: snap.now,
                onTap: () => widget.onUser(snap.profile(a.userId)!),
              ),
          ]),
        ),
      if (list.isEmpty) const EmptyState(icon: Icons.timeline_rounded, title: 'Etkinlik yok', message: 'Bitirilen görevler, soru kayıtları ve denemeler burada görünür.'),
    ]);
  }
}
