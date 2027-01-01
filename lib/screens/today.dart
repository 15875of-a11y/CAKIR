import 'daily_min.dart';
import 'school_day.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../mistakes.dart' show buildMistakes;
import '../lessons.dart' show LessonState;
import 'lessons_screen.dart' show LessonsTodayCard;
import 'sheet_screen.dart' show SheetTodayCard;

import 'auto_track_screen.dart';
import 'inbox_card.dart';

import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'day_flow.dart';
import 'mistakes_screen.dart' show MistakesPreview;
import 'growth_screen.dart' show LevelStrip;
import '../routine.dart';
import 'settings.dart';
import 'tablet_shell.dart';
import '../widgets/level.dart';
import 'level_scan.dart';
import 'must_do.dart';
import 'today_log.dart';
import 'day_hours.dart';
import 'fresh_start.dart';
import 'roadmap_screen.dart';
import 'week_screen.dart';
import 'stopwatch.dart';
import 'outlook.dart' show StarBadge;
import '../widgets/refresh_button.dart';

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
    final phone = s.deviceMode != 'tablet';

    final hour = DateTime.now().hour;
    final greet = hour < 6
        ? 'İyi geceler'
        : hour < 12
        ? 'Günaydın'
        : hour < 18
        ? 'İyi çalışmalar'
        : 'İyi akşamlar';

    final mistakesLeft = buildMistakes(s).left;
    Widget pad(Widget w, {double top = 12}) => SliverPadding(
      padding: EdgeInsets.fromLTRB(18, top, 18, 0),
      sliver: SliverToBoxAdapter(child: w),
    );
    // İkincil bölümler kapalı durur: başlığa dokununca açılır.
    Widget fold(String title, String id, Widget child, {String? summary}) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      sliver: SliverToBoxAdapter(child: FoldSection(id: id, title: title, summary: summary, child: child)),
    );

    return Stack(
      children: [
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: CustomScrollView(
                slivers: [
                  pad(
                    top: 14,
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.programDay > 0
                                    ? '${fmtDayLong(t0).toUpperCase()} • ${s.programDay}. GÜN'
                                    : fmtDayLong(t0).toUpperCase(),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.6,
                                  color: p.accent,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                s.settings.name.isEmpty ? greet : '$greet, ${s.settings.name}',
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                            ],
                          ),
                        ),
                        const AdminButton(),
                        if (phone) const RefreshButton(size: 20),
                        if (phone) const Padding(padding: EdgeInsets.only(right: 4), child: StarBadge(size: 13)),
                        if (phone)
                          IconButton(
                            tooltip: 'Kronometre',
                            onPressed: () => showStopwatchSheet(context),
                            icon: Icon(Icons.timer_rounded, color: s.swRunning ? p.success : p.text),
                          ),
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: p.card,
                            side: BorderSide(color: p.border),
                          ),
                          onPressed: () =>
                              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                          icon: Icon(Icons.tune_rounded, color: p.text),
                          tooltip: 'Ayarlar',
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: InboxCard()),
                  const SliverToBoxAdapter(child: AutoTrackCard()),
                  if (s.settings.startDate == null) pad(top: 16, const FreshStartCard()),
                  pad(top: 16, const SheetTodayCard()),
                  pad(const DailyMinCard()),
                  pad(const TodayHero()),
                  pad(const WeekCard()),
                  fold(
                    'Bugünkü planın',
                    'plan',
                    DayHoursCard(day: t0),
                    summary: s.picksOn(t0).isEmpty ? null : '${s.picksOn(t0).length} çalışma',
                  ),
                  if (s.mockExams.isNotEmpty)
                    fold('Ne çalışsam?', 'focus', s.selfPlan ? const TodayFocusCard() : const RoadmapCard()),
                  if (mustDoItems(s).isNotEmpty) fold('Yapman gerekenler', 'must', const MustDoCard(), summary: '${mustDoItems(s).length}'),
                  if (todays.isNotEmpty || !s.selfPlan)
                    fold(
                      s.selfPlan ? 'Görevler' : 'ÇAKIR\'ın önerisi',
                      'tasks',
                      todays.isEmpty
                          ? Panel(
                              child: EmptyState(
                                icon: Icons.auto_awesome_rounded,
                                title: 'Bugün için plan yok',
                                message: 'ÇAKIR seviyene göre karma bir haftalık plan çıkarsın.',
                                action: FilledButton.icon(
                                  onPressed: () {
                                    final n = s.generatePlan();
                                    toast(context, '$n görevlik plan hazır');
                                  },
                                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                                  label: const Text('Plan oluştur'),
                                ),
                              ),
                            )
                          : Column(children: [for (final t in todays) TaskTile(task: t)]),
                      summary: todays.isEmpty ? null : '$doneCount/${todays.length} • ${fmtMinutes(plannedMin)}',
                    ),
                  fold(
                    'Okul ve dershane dersleri',
                    'lessons',
                    LessonsTodayCard(day: t0),
                    summary: () {
                      final x = s.lessonsOn(t0);
                      return x.isEmpty ? null : '${x.length} ders • ${fmtMinutes(x.fold<int>(0, (a, l) => a + l.minutes))}';
                    }(),
                  ),
                  fold(
                    'Okulda yaptıkların',
                    'school-day',
                    SchoolDayCard(day: t0),
                    summary: () {
                      final x = s.logsOn(t0).where((l) => l.place == 'okul');
                      final m = x.fold<int>(0, (a, l) => a + l.minutes);
                      final q = x.fold<int>(0, (a, l) => a + l.questions);
                      return m == 0 && q == 0 ? null : '${fmtMinutes(m)} • $q soru';
                    }(),
                  ),
                  fold(
                    'Bugün yaptıkların',
                    'today-done',
                    TodayDoneCard(day: t0),
                    summary: () {
                      final x = s.totalsBetween(t0, t0);
                      return x.minutes == 0 ? null : '${fmtMinutes(x.minutes)} • ${x.questions} soru';
                    }(),
                  ),
                  if (mistakesLeft > 0) fold('Yanlışların', 'today-mistakes', const MistakesPreview(), summary: '${fmtInt(mistakesLeft)} bekliyor'),
                  fold('Günün akışı', 'today-flow', DayFlowCard(day: t0)),
                  if (phone) pad(top: 16, const MotivationCard(compact: true)),
                  const SliverToBoxAdapter(child: SizedBox(height: 90)),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 14,
          bottom: 14,
          child: FloatingActionButton(
            heroTag: 'dikte',
            tooltip: 'Bugün ne yaptın? Sesle anlat',
            onPressed: () => showDictationSheet(context),
            child: const Icon(Icons.mic_rounded),
          ),
        ),
      ],
    );
  }
}

/// Günün özeti: görev halkası, soru, süre, haftalık soru, seri ve sınava kalan gün.
class TodayHero extends StatelessWidget {
  const TodayHero({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final todays = s.tasksOn(t0);
    final done = todays.where((t) => t.done).length;
    final tt0 = s.totalsBetween(t0, t0);
    final tt = (minutes: tt0.minutes + s.liveMinutes(t0), questions: tt0.questions);
    final self = s.selfPlan;
    final h = s.hourTargets;
    final v = self ? (h.target == 0 ? 0.0 : tt.minutes / h.target) : (todays.isEmpty ? 0.0 : done / todays.length);
    final ringColor = self
        ? (tt.minutes >= h.max
              ? p.danger
              : tt.minutes >= h.target
              ? p.success
              : tt.minutes >= h.min
              ? p.accent
              : const Color(0xFFF59E0B))
        : (v >= 1 ? p.success : p.accent);
    final left = h.target - tt.minutes;
    final wq = weekQuestions(s);
    final days = daysBetween(t0, dayOf(s.settings.examDate));

    Widget stat(String value, String label, Color c) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: c),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.accent.withValues(alpha: 0.20), p.card, p.card],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Tag('YKS ${s.settings.examDate.year}', color: p.accent),
              const SizedBox(width: 6),
              Text(
                '$days gün • ${(days / 7).floor()} hafta',
                style: TextStyle(color: p.text, fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const Spacer(),
              if (s.streak > 0)
                Text(
                  '🔥 ${s.streak} gün',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ProgressRing(
                value: v,
                size: 74,
                stroke: 7,
                color: ringColor,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      self ? '${tt.minutes ~/ 60}:${(tt.minutes % 60).toString().padLeft(2, '0')}' : (todays.isEmpty ? '—' : '$done/${todays.length}'),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                    Text(
                      self ? '/ ${fmtMinutes(h.target)}' : 'görev',
                      style: TextStyle(color: p.muted, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              stat(fmtInt(tt.questions), 'bugün soru', p.info),
              const SizedBox(width: 8),
              self
                  ? stat(left > 0 ? fmtMinutes(left) : '✓', left > 0 ? 'hedefe kalan' : 'hedef tamam', left > 0 ? p.text : p.success)
                  : stat(tt.minutes == 0 ? '0 dk' : fmtMinutes(tt.minutes), 'bugün süre', p.success),
              const SizedBox(width: 8),
              stat('${fmtInt(wq.total)}/${fmtInt(wq.target)}', 'hafta soru', p.text),
            ],
          ),
          const SizedBox(height: 12),
          const LevelStrip(),
        ],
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
            : [
                BoxShadow(
                  color: const Color(0xFF1B2440).withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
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
                gradient: RadialGradient(colors: [p.accent.withValues(alpha: 0.35), p.accent.withValues(alpha: 0)]),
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
                      decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(8)),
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

/// TYT / AYT hakimiyet kartı (Koç ekranında). Dokununca seviye ölçme açılır.
class ExamMasteryCard extends StatelessWidget {
  const ExamMasteryCard({super.key, required this.exam});
  final ExamType exam;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final pr = s.examProgress(exam);
    final v = pr.mastery;
    return Panel(
      padding: const EdgeInsets.all(14),
      radius: 20,
      onTap: () => openLevelScan(context, examId: exam.id),
      child: Row(
        children: [
          ProgressRing(
            value: v,
            size: 50,
            stroke: 5.5,
            color: masteryColor(v),
            child: Text('%${(v * 100).round()}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exam.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(
                  '${pr.measured}/${pr.total} ölçüldü',
                  style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
