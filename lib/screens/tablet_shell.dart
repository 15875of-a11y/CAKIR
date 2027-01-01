import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


import '../backlog.dart';
import '../models.dart';
import '../state.dart';
import '../motivation.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'week_screen.dart';
import 'stopwatch.dart';
import 'goal_screen.dart' show GoalCard;
import 'fresh_start.dart' show confirmResetBacklog;
import 'sheet_screen.dart' show SheetTodayCard;
import 'outlook.dart' show StarBadge;
import 'pdf_mark.dart' show openPdfMark;
import '../widgets/refresh_button.dart';

/// Alt menü / yan menü sekmeleri.
class ShellTab {
  const ShellTab(this.icon, this.selectedIcon, this.label, [this.short]);
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Telefonun dar alt menüsünde gösterilen ad.
  final String? short;
  String get phoneLabel => short ?? label;
}

const _warn = Color(0xFFF59E0B);

const shellTabs = [
  ShellTab(Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, 'Bugün'),
  ShellTab(Icons.account_tree_outlined, Icons.account_tree_rounded, 'Konular'),
  ShellTab(Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Ajanda'),
  ShellTab(Icons.insights_outlined, Icons.insights_rounded, 'Denemeler', 'Deneme'),
  ShellTab(Icons.fitness_center_outlined, Icons.fitness_center_rounded, 'Spor'),
  ShellTab(Icons.psychology_outlined, Icons.psychology_rounded, 'Koç'),
];

// ---------------------------------------------------------------------------
// Giriş: tablet mi telefon mu?
// ---------------------------------------------------------------------------

class DeviceModeScreen extends StatelessWidget {
  const DeviceModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final size = MediaQuery.sizeOf(context);
    final guess = size.shortestSide >= 600 ? 'tablet' : 'phone';

    Widget card(String mode, IconData icon, String title, String body) {
      final rec = mode == guess;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: rec ? p.accent.withValues(alpha: 0.12) : p.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: rec ? p.accent : p.border, width: rec ? 2 : 1),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                HapticFeedback.mediumImpact();
                s.setDeviceMode(mode);
              },
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 64, color: rec ? p.accent : p.muted),
                    const SizedBox(height: 14),
                    Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(body, textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.35)),
                    if (rec) ...[
                      const SizedBox(height: 10),
                      Tag('Bu cihaz için önerilen', color: p.accent),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('ÇAKIR',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 6, color: p.accent)),
                  const SizedBox(height: 10),
                  Text('Nerede kullanıyorsun?', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text('İstediğin zaman Ayarlar\'dan değiştirebilirsin.', style: TextStyle(color: p.muted)),
                  const SizedBox(height: 18),
                  Flex(
                    direction: size.width >= 560 ? Axis.horizontal : Axis.vertical,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      card('tablet', Icons.tablet_mac_rounded, 'Tablet',
                          'Yatay, kocaman ekran. Yanlarda bugün yapman gerekenler, biriktirdiklerin ve motivasyon.'),
                      card('phone', Icons.phone_iphone_rounded, 'Telefon',
                          'Dikey tutunca alttan menü, tek sütun. Yan çevirince menü sola geçer, ekran genişler.'),
                    ].map((w) => size.width >= 560 ? w : (w as Expanded).child).toList(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Telefon yatay düzeni
// ---------------------------------------------------------------------------

/// Telefon modunda ekran yan çevrilmiş mi (ve yatay düzen açık mı)? Yükseklik kısa, genişlik fazla.
bool phoneLandscape(BuildContext context, AppState s) {
  if (s.deviceMode == 'tablet' || !s.landscapeLayout) return false;
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < 600;
}

/// Yatay telefonda soldaki dar menü: en üstte kronometre, altında sekmeler. Kısa ekranda sığmazsa kayar.
class PhoneRail extends StatelessWidget {
  const PhoneRail({super.key, required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  static const width = 88.0;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget item(int i, double h) => SizedBox(
          height: h,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Material(
              color: i == index ? p.accent.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelect(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(i == index ? shellTabs[i].selectedIcon : shellTabs[i].icon, color: i == index ? p.accent : p.muted, size: 23),
                    if (h >= 46) ...[
                      const SizedBox(height: 2),
                      Text(
                        shellTabs[i].phoneLabel,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: TextStyle(fontSize: 10.5, fontWeight: i == index ? FontWeight.w800 : FontWeight.w600, color: i == index ? p.text : p.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
    return SizedBox(
      width: width,
      child: Column(
        children: [
          const Padding(padding: EdgeInsets.only(top: 6), child: StopwatchNav(extended: false)),
          // Sekmeler kalan yüksekliğe yayılır; çok kısa ekranda kayar.
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final n = shellTabs.length;
                final h = (c.maxHeight / n).clamp(42.0, 60.0);
                final col = Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < n; i++) item(i, h)]);
                return h * n <= c.maxHeight ? col : SingleChildScrollView(child: col);
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tablet düzeni
// ---------------------------------------------------------------------------

class TabletShell extends StatefulWidget {
  const TabletShell({super.key, required this.index, required this.onSelect, required this.children});
  final int index;
  final ValueChanged<int> onSelect;
  final List<Widget> children;

  @override
  State<TabletShell> createState() => _TabletShellState();
}

class _TabletShellState extends State<TabletShell> {
  // Her sekmenin kendi gezinme yığını: açılan sayfalar orta alanda kalır, yan paneller görünür.
  late final _keys = [for (final _ in widget.children) GlobalKey<NavigatorState>()];

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    // Bölünmüş ekranda pencere dikey görünür; uyarıyı yalnız tam ekran dikeyde göster.
    final portrait = mq.size.height > w && w >= 740;
    final wideLeft = w >= 1150; // sol menü yazılı
    final h = mq.size.height - mq.padding.vertical;
    final motivLeft = wideLeft && h >= 900; // motivasyon sol altta; kısa ekranda (dizüstü) oraya sığmaz, ortaya geçer
    final showRight = w >= 920; // sağ panel
    final content = IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Navigator(
            key: _keys[i],
            onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => widget.children[i]),
          ),
      ],
    );

    final body = Row(
      children: [
        _SideNav(
          index: widget.index,
          onSelect: (i) {
            // Aynı sekmeye tekrar dokununca sekmenin başına dön.
            if (i == widget.index) _keys[i].currentState?.popUntil((r) => r.isFirst);
            widget.onSelect(i);
          },
          extended: wideLeft,
          height: h,
          motivation: motivLeft,
        ),
        VerticalDivider(width: 1, color: p.border),
        Expanded(
          child: Column(
            children: [
              if (portrait) const _RotateHint(),
              Expanded(child: content),
              // Tek motivasyon kartı: sol menüde yer varsa onun altında, yoksa burada (sol alt).
              if (!motivLeft)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: MotivationCard(compact: true, period: const Duration(seconds: 45)),
                ),
            ],
          ),
        ),
        if (showRight) ...[
          VerticalDivider(width: 1, color: p.border),
          SizedBox(width: w >= 1300 ? 380 : 330, child: SidePanel(onToday: widget.index == 0)),
        ],
      ],
    );

    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * 1.08)),
      child: Scaffold(
        body: SafeArea(child: body),
        endDrawer: showRight ? null : Drawer(width: 360, child: SafeArea(child: SidePanel(onToday: widget.index == 0))),
        floatingActionButton: showRight ? null : const _PanelButton(),
        floatingActionButtonLocation: FloatingActionButtonLocation.endTop,
      ),
    );
  }
}

class _PanelButton extends StatelessWidget {
  const _PanelButton();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final b = backlogOf(s);
    return FloatingActionButton.extended(
      onPressed: () => Scaffold.of(context).openEndDrawer(),
      icon: const Icon(Icons.view_sidebar_rounded),
      label: Text(b.isEmpty ? 'Bugün' : 'Biriken ${b.count}'),
    );
  }
}

class _RotateHint extends StatelessWidget {
  const _RotateHint();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: double.infinity,
      color: p.info.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.screen_rotation_rounded, color: p.info, size: 18),
          const SizedBox(width: 8),
          const Expanded(child: Text('Tablet modu yatay ekran için tasarlandı: tableti çevir.')),
          TextButton(
            onPressed: () => AppScope.read(context).setDeviceMode('phone'),
            child: const Text('Telefon moduna geç'),
          ),
        ],
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({required this.index, required this.onSelect, required this.extended, required this.height, required this.motivation});
  final int index;
  final ValueChanged<int> onSelect;
  final bool extended, motivation;

  /// Ekran yüksekliği: kısa ekranda (dizüstü) satırlar sıkışır, yine sığmazsa menü kayar.
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final pad = height >= 760 ? 13.0 : height >= 640 ? 8.0 : 6.0;
    Widget item(IconData icon, String label, bool on, VoidCallback tap) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Material(
            color: on ? p.accent.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                tap();
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: extended ? 14 : 0, vertical: pad),
                child: extended
                    ? Row(
                        children: [
                          Icon(icon, color: on ? p.accent : p.muted, size: 26),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                                  color: on ? p.text : p.muted,
                                )),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Icon(icon, color: on ? p.accent : p.muted, size: 26),
                          const SizedBox(height: 3),
                          Text(label, style: TextStyle(fontSize: 11, color: on ? p.text : p.muted)),
                        ],
                      ),
              ),
            ),
          ),
        );
    return SizedBox(
      width: extended ? 250 : 88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(extended ? 22 : 0, 20, 0, 18),
            child: Text(
              extended ? 'ÇAKIR' : 'Ç',
              textAlign: extended ? TextAlign.start : TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 6, color: p.accent),
            ),
          ),
          StopwatchNav(extended: extended),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < shellTabs.length; i++)
                    item(i == index ? shellTabs[i].selectedIcon : shellTabs[i].icon, shellTabs[i].label, i == index, () => onSelect(i)),
                  item(Icons.border_color_outlined, extended ? 'PDF işaretle' : 'PDF', false, () => openPdfMark(context)),
                ],
              ),
            ),
          ),
          if (motivation)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              child: MotivationCard(compact: height < 1000, period: const Duration(seconds: 50)),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sağ panel: bugün + biriktirdiklerin
// ---------------------------------------------------------------------------

class SidePanel extends StatelessWidget {
  const SidePanel({super.key, this.onToday = false});

  /// Bugün sekmesindeyken plan ortada zaten var; tekrar gösterme.
  final bool onToday;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
            children: [
              const Row(mainAxisAlignment: MainAxisAlignment.end, children: [RefreshButton(), SizedBox(width: 6), StarBadge()]),
              const SizedBox(height: 10),
              const GoalCard(),
              if (!onToday) ...[const SizedBox(height: 14), const SheetTodayCard(), const SizedBox(height: 14), const WeekCard()],
              if (!AppScope.of(context).selfPlan) ...[
                if (!onToday) ...[const SizedBox(height: 14), const TodayMustDo()],
                const SizedBox(height: 14),
                const BacklogCard(),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// "Bugün bunları yapman lazım" kutusu.
class TodayMustDo extends StatelessWidget {
  const TodayMustDo({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final all = s.tasksOn(t0);
    final left = [for (final t in all) if (!t.done) t];
    final done = all.length - left.length;
    final hw = [for (final h in s.homework) if (!h.done && sameDay(h.due, addDays(t0, 1))) h];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.today_rounded, color: p.accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                  child: Text('Bugün yapman gerekenler', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              if (all.isNotEmpty) Text('$done/${all.length}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
            ],
          ),
          if (all.isNotEmpty) ...[
            const SizedBox(height: 8),
            Bar(value: all.isEmpty ? 0 : done / all.length, color: p.success, height: 5),
          ],
          const SizedBox(height: 8),
          if (all.isEmpty)
            Text('Bugün için plan yok. Ajanda\'dan plan oluşturabilirsin.', style: TextStyle(color: p.muted))
          else if (left.isEmpty)
            Text('Hepsi bitti! Bugünü kazandın. 🎉', style: TextStyle(color: p.success, fontWeight: FontWeight.w700))
          else ...[
            for (final t in left.take(6)) _TaskLine(task: t),
            if (left.length > 6) Text('+${left.length - 6} görev daha', style: TextStyle(color: p.faint, fontSize: 12)),
            const SizedBox(height: 4),
            Text('Kalan: ${fmtMinutes(left.fold(0, (a, t) => a + t.minutes))}',
                style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ],
          for (final h in hw)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(Icons.assignment_late_rounded, size: 16, color: _warn),
                  const SizedBox(width: 6),
                  Expanded(child: Text('Yarın teslim: ${h.title}', style: const TextStyle(fontSize: 13))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TaskLine extends StatelessWidget {
  const _TaskLine({required this.task, this.showDate = false});
  final PlanTask task;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final sub = task.subjectId == null ? null : s.curriculum.subjectById[task.subjectId];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 30,
            decoration: BoxDecoration(color: sub?.color ?? p.muted, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                Text(
                  [
                    if (showDate) relativeDay(task.date),
                    if (task.minutes > 0) '${task.minutes} dk',
                    if (task.questions > 0) '${task.questions} soru',
                  ].join(' • '),
                  style: TextStyle(color: p.faint, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Biriken işler: görerek, bölerek, cesaretlendirerek.
class BacklogCard extends StatefulWidget {
  const BacklogCard({super.key, this.compact = false});
  final bool compact;

  @override
  State<BacklogCard> createState() => _BacklogCardState();
}

class _BacklogCardState extends State<BacklogCard> {
  int? days;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = backlogOf(s);

    if (b.isEmpty) {
      return Panel(
        color: p.success.withValues(alpha: 0.08),
        borderColor: p.success.withValues(alpha: 0.3),
        child: Row(
          children: [
            Icon(Icons.verified_rounded, color: p.success),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Birikmiş işin yok. Tertemiz! Bu düzeni korursan sınav günü rahat edeceksin.',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (s.tasks.any(s.isGapTask))
              TextButton(onPressed: () => confirmResetBacklog(context), child: const Text('Deneme görevlerini sıfırla')),
          ],
        ),
      );
    }

    final d = days ?? b.suggestedDays();
    final plan = b.missed.isEmpty ? const <(DateTime, List<PlanTask>)>[] : splitPlan(s, b.missed, d);
    final perDay = b.missed.isEmpty ? 0 : (b.missedMinutes / d).round();
    final subjects = b.bySubject();

    return Panel(
      color: _warn.withValues(alpha: 0.07),
      borderColor: _warn.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.inventory_2_rounded, color: _warn, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                  child: Text('Biriktirdiklerin', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              Tag('${b.count}', color: _warn),
            ],
          ),
          const SizedBox(height: 8),
          if (b.missed.isNotEmpty) ...[
            Text(
              '${b.missed.length} görev kaldı (≈${fmtMinutes(b.missedMinutes)}). Korkutucu görünüyor ama bölünce küçülüyor:',
              style: const TextStyle(height: 1.35),
            ),
            const SizedBox(height: 8),
            // Ders bazında görsel dağılım
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(
                children: [
                  for (final (sid, m, _) in subjects)
                    Expanded(
                      flex: m == 0 ? 1 : m,
                      child: Container(height: 10, color: s.curriculum.subjectById[sid]?.color ?? p.muted),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                for (final (sid, m, n) in subjects.take(5))
                  Text('${s.curriculum.subjectById[sid]?.short ?? 'Diğer'} $n • ${m}dk',
                      style: TextStyle(color: s.curriculum.subjectById[sid]?.color ?? p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Böl:', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                for (final n in {1, 2, 3, 5, b.suggestedDays()}.toList()..sort())
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(n == 1 ? 'Bugün' : '$n gün'),
                    selected: d == n,
                    onSelected: (_) => setState(() => days = n),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              d == 1
                  ? 'Hepsini bugün bitirirsen ek ${fmtMinutes(b.missedMinutes)}. Enerjin varsa tek hamlede temizle!'
                  : '$d güne bölersen günde sadece ~$perDay dk ek. Çok rahat.',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
            if (!widget.compact) ...[
              const SizedBox(height: 6),
              for (final (day, list) in plan)
                if (list.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${relativeDay(day)} • ${fmtMinutes(list.fold(0, (a, t) => a + t.minutes))}',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: p.accent),
                        ),
                        for (final t in list.take(4)) _TaskLine(task: t, showDate: true),
                        if (list.length > 4)
                          Text('+${list.length - 4} görev', style: TextStyle(color: p.faint, fontSize: 12)),
                      ],
                    ),
                  ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  final n = s.applySplit(plan);
                  toast(context, d == 1 ? '$n görev bugüne alındı. Hadi!' : '$n görev $d güne bölündü. Plan hazır!');
                },
                icon: const Icon(Icons.call_split_rounded, size: 18),
                label: Text(d == 1 ? 'Hepsini bugüne al' : '$d güne böl ve planla'),
              ),
            ),
          ],
          if (b.reviews.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.replay_rounded, size: 18, color: p.info),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${b.reviews.length} konunun tekrar zamanı geldi',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${b.reviews.take(3).map((t) => t.name).join(', ')}${b.reviews.length > 3 ? '…' : ''}',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
            Text('Her birine 15 dk özet + 10 soru yeter; unutma eğrisini sıfırlarsın.',
                style: TextStyle(color: p.faint, fontSize: 12)),
          ],
          if (b.lateHomework.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final h in b.lateHomework)
              Row(
                children: [
                  Icon(Icons.assignment_late_rounded, size: 18, color: p.danger),
                  const SizedBox(width: 6),
                  Expanded(child: Text('Geciken ödev: ${h.title}', style: const TextStyle(fontSize: 13))),
                ],
              ),
          ],
          if (b.missed.isNotEmpty || b.reviews.isNotEmpty || s.tasks.any(s.isGapTask)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => confirmResetBacklog(context),
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Hepsini sıfırla, bugünden başla'),
                style: TextButton.styleFrom(foregroundColor: p.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Motivasyon kartı: sürekli değişir, hiç tekrar etmez.
// ---------------------------------------------------------------------------

class MotivationCard extends StatefulWidget {
  const MotivationCard({super.key, this.period = const Duration(seconds: 45), this.compact = false, this.accent = false});
  final Duration period;
  final bool compact;
  final bool accent;

  @override
  State<MotivationCard> createState() => _MotivationCardState();
}

class _MotivationCardState extends State<MotivationCard> {
  Timer? _timer;
  String? _text;
  Motivator? _m;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_m == null) {
      _m = Motivator(AppScope.read(context));
      _text = _m!.next();
      _timer = Timer.periodic(widget.period, (_) {
        if (mounted) setState(() => _text = _m!.next());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = widget.accent ? p.accent : const Color(0xFFF59E0B);
    return GestureDetector(
      onTap: () => setState(() => _text = _m!.next()),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(widget.compact ? 10 : 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.withValues(alpha: 0.20), c.withValues(alpha: 0.05)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.bolt_rounded, color: c, size: widget.compact ? 18 : 22),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(a),
                    child: child,
                  ),
                ),
                child: Text(
                  _text ?? '',
                  key: ValueKey(_text),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: widget.compact ? 13 : 14.5,
                    height: 1.35,
                    color: p.text,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
