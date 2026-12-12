import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'auto_track_screen.dart';
import 'inbox_card.dart';

import '../main.dart';
import '../coach.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'coach.dart';
import 'day_flow.dart';
import 'dershane_screen.dart';
import '../routine.dart';
import 'settings.dart';
import 'tablet_shell.dart';
import 'goal_screen.dart' show GoalCard;
import 'lock_screen.dart' show LockBanner;
import 'today_log.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final todays = s.tasksOn(t0);
    final doneCount = todays.where((t) => t.done).length;
    final plannedMin = todays.fold<int>(0, (a, t) => a + t.minutes);
    final todayT = s.totalsBetween(t0, t0);
    final todayQ = todayT.questions;
    final tyt = s.curriculum.exam('tyt');
    final ayt = s.curriculum.exam('ayt');
    final lastTyt = s.examsOf('TYT').lastOrNull;
    final missed = s.missedCount;

    final hour = DateTime.now().hour;
    final greet = hour < 6
        ? 'İyi geceler'
        : hour < 12
            ? 'Günaydın'
            : hour < 18
                ? 'İyi çalışmalar'
                : 'İyi akşamlar';

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ÇAKIR',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 5,
                                color: p.accent,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.settings.name.isEmpty ? greet : '$greet, ${s.settings.name}',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            Text(fmtDayLong(t0), style: TextStyle(color: p.muted, fontSize: 13)),
                          ],
                        ),
                      ),
                      const AdminButton(),
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: p.card,
                          side: BorderSide(color: p.border),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SettingsScreen()),
                        ),
                        icon: Icon(Icons.tune_rounded, color: p.text),
                        tooltip: 'Ayarlar',
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: InboxCard()),
              const SliverToBoxAdapter(child: AutoTrackCard()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                sliver: SliverToBoxAdapter(child: CountdownCard(target: s.settings.examDate)),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      if (tyt != null)
                        Expanded(child: _ExamProgressCard(exam: tyt, color: p.info)),
                      if (tyt != null && ayt != null && s.settings.field != 'DİL')
                        const SizedBox(width: 12),
                      if (ayt != null && s.settings.field != 'DİL')
                        Expanded(child: _ExamProgressCard(exam: ayt, color: const Color(0xFFA78BFA))),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Bugün soru',
                          value: fmtInt(todayQ),
                          icon: Icons.edit_note_rounded,
                          color: p.info,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Bugün süre',
                          value: todayT.minutes == 0 ? '0 dk' : fmtMinutes(todayT.minutes),
                          icon: Icons.schedule_rounded,
                          color: p.success,
                        ),
                      ),

                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Son TYT net',
                          value: lastTyt == null ? '—' : fmtNet(lastTyt.net),
                          icon: Icons.insights_rounded,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(child: WeekQuestionsCard(week: weekQuestions(s))),
              ),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(child: _CoachPeek()),
              ),
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverToBoxAdapter(child: SectionTitle('Günün akışı')),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverToBoxAdapter(child: DayFlowCard(day: t0)),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverToBoxAdapter(
                  child: SectionTitle(
                    'Bugünün planı',
                    trailing: todays.isEmpty
                        ? null
                        : Text(
                            '$doneCount/${todays.length} • ${fmtMinutes(plannedMin)}',
                            style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                  ),
                ),
              ),
              if (todays.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: Bar(
                      value: todays.isEmpty ? 0 : doneCount / todays.length,
                      color: p.success,
                    ),
                  ),
                ),
              if (s.settings.lockOn)
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(child: LockBanner()),
                ),
              if (s.deviceMode != 'tablet') ...[
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(child: MotivationCard(compact: true)),
                ),
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(child: GoalCard()),
                ),
                if (missed > 0 || s.dueReviews(t0).isNotEmpty)
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(18, 0, 18, 12),
                    sliver: SliverToBoxAdapter(child: BacklogCard(compact: true)),
                  ),
              ],
              if (todays.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverToBoxAdapter(
                    child: Panel(
                      child: EmptyState(
                        icon: Icons.auto_awesome_rounded,
                        title: 'Bugün için plan yok',
                        message:
                            'ÇAKIR, konu ağacından karma bir haftalık plan çıkarsın: her gün farklı dersler, '
                            'sırayla konular, araya karma çalışmalar ve tekrarlar.',
                        action: FilledButton.icon(
                          onPressed: () {
                            final n = s.generatePlan();
                            toast(context, '$n görevlik plan hazır');
                          },
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: const Text('Plan oluştur'),
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverList.list(
                    children: [for (final t in todays) TaskTile(task: t)],
                  ),
                ),
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverToBoxAdapter(child: SectionTitle('Bugün yaptıkların')),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                sliver: SliverToBoxAdapter(child: TodayDoneCard(day: t0)),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => HomeShell.goTo(context, 2),
                          icon: const Icon(Icons.calendar_month_rounded, size: 18),
                          label: const Text('Ajandaya git'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => HomeShell.goTo(context, 3),
                          icon: const Icon(Icons.add_chart_rounded, size: 18),
                          label: const Text('Deneme gir'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (s.streak > 0)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: Text(
                        '🔥 ${s.streak} gündür aralıksız çalışıyorsun',
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }
}

/// YKS geri sayım kartı — her dakika güncellenir.
class CountdownCard extends StatefulWidget {
  const CountdownCard({super.key, required this.target});
  final DateTime target;

  @override
  State<CountdownCard> createState() => _CountdownCardState();
}

class _CountdownCardState extends State<CountdownCard> {
  late Timer timer;
  DateTime now = DateTime.now();

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final diff = widget.target.difference(now);
    final past = diff.isNegative;
    final days = past ? 0 : daysBetween(dayOf(now), widget.target);
    final hours = past ? 0 : diff.inHours;
    final weeks = days ~/ 7;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF1E2640), Color(0xFF141A2C), Color(0xFF0E1320)]
              : const [Color(0xFF1B2440), Color(0xFF242F52), Color(0xFF2E3A63)],
        ),
        border: Border.all(color: dark ? p.border : Colors.transparent),
        boxShadow: dark
            ? null
            : [BoxShadow(color: const Color(0xFF1B2440).withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [p.accent.withValues(alpha: 0.35), p.accent.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'YKS ${widget.target.year}',
                        style: TextStyle(
                          color: p.accentInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      fmtDate(widget.target),
                      style: const TextStyle(color: Color(0xFFB7C0D6), fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$days',
                      style: const TextStyle(
                        fontSize: 64,
                        height: 0.95,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -3,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        past ? 'sınav günü geldi!' : 'gün kaldı',
                        style: const TextStyle(color: Color(0xFFD5DBEA), fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Chip(text: '$weeks hafta'),
                    const SizedBox(width: 8),
                    _Chip(text: '${fmtInt(hours)} saat'),
                    const SizedBox(width: 8),
                    _Chip(text: '${(days / 30.44).toStringAsFixed(1).replaceAll('.', ',')} ay'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Color(0xFFDDE3F0), fontSize: 12, fontWeight: FontWeight.w700),
        ),
      );
}

class _ExamProgressCard extends StatelessWidget {
  const _ExamProgressCard({required this.exam, required this.color});
  final ExamType exam;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final pr = s.examProgress(exam);
    final v = pr.total == 0 ? 0.0 : pr.done / pr.total;
    return Panel(
      padding: const EdgeInsets.all(14),
      radius: 20,
      onTap: () => HomeShell.goTo(context, 1),
      child: Row(
        children: [
          ProgressRing(
            value: v,
            size: 50,
            stroke: 5.5,
            color: color,
            child: Text('%${(v * 100).round()}',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exam.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${pr.done}/${pr.total} konu',
                    style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Koç sekmesinden kısa özet: durum + en önemli öneri.
class _CoachPeek extends StatelessWidget {
  const _CoachPeek();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildReport(s);
    final advice = buildAdvice(s);
    final c = verdictColor(p, r.verdict);
    final top = advice.isEmpty ? null : advice.first;
    return Panel(
      onTap: () => HomeShell.goTo(context, 4),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.psychology_rounded, color: c, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Koç', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    const SizedBox(width: 8),
                    Tag(verdictLabel(r.verdict), color: c),
                    if (advice.length > 1) ...[
                      const SizedBox(width: 6),
                      Tag('${advice.length} öneri'),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  top?.title ?? r.headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.3),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ],
      ),
    );
  }
}
