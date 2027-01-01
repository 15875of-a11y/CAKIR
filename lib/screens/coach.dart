import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../routine.dart';
import 'dershane_screen.dart';
import 'routine_screen.dart';

import '../coach.dart';
import '../school.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'school_screen.dart';
import 'topics.dart';
import 'today.dart' show ExamMasteryCard;
import 'goal_screen.dart' show GoalCard;
import 'insights.dart';
import 'lifetime_screen.dart' show LifetimeCard;
import 'pdf_mark.dart' show PdfMarkCard;
import 'mistakes_screen.dart' show MistakesCard;
import 'growth_screen.dart' show GrowthCard;

/// Koç sekmesi: durum raporu, okulda bu hafta, editörün önerileri, kaynak yol haritası.
class CoachScreen extends StatelessWidget {
  const CoachScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final report = buildReport(s);
    final advice = buildAdvice(s);

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
            children: [
              Text('KOÇ',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 5, color: p.accent)),
              const SizedBox(height: 4),
              Text('Durumun ve önerilerin', style: Theme.of(context).textTheme.headlineSmall),
              Text('Verilerine bakıp ne yapman gerektiğini söyler.',
                  style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 18),
              ReportCard(report: report),
              const SizedBox(height: 12),
              const GoalCard(),
              const SizedBox(height: 12),
              const GrowthCard(),
              const SizedBox(height: 12),
              const LifetimeCard(),
              const SizedBox(height: 12),
              const PdfMarkCard(),
              const SizedBox(height: 12),
              const MistakesCard(),
              const SectionTitle('Konu hakimiyetin'),
              Row(
                children: [
                  for (final e in s.curriculum.exams)
                    if (!(s.settings.field == 'DİL' && e.id == 'ayt')) ...[
                      if (e != s.curriculum.exams.first) const SizedBox(width: 12),
                      Expanded(child: ExamMasteryCard(exam: e)),
                    ],
                ],
              ),
              const SizedBox(height: 12),
              const MasteryMap(),
              const SectionTitle('Emek isteyen konular'),
              const WeakTopicsCard(),
              const SectionTitle('Bu hafta'),
              const WeekSummaryCard(),
              const SizedBox(height: 12),
              WeekQuestionsCard(week: weekQuestions(s)),
              SectionTitle(
                'Dershane',
                trailing: TextButton(onPressed: () => openDershaneScreen(context), child: const Text('Aç')),
              ),
              const _DershanePeek(),
              SectionTitle(
                'Okulda bu hafta',
                trailing: TextButton.icon(
                  onPressed: () => showSchoolPicker(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Konu seç'),
                ),
              ),
              const SchoolSection(),
              SectionTitle(
                'Okul sınavları ve notlar',
                trailing: TextButton(onPressed: () => openSchoolScreen(context), child: const Text('Tümü')),
              ),
              const _SchoolGradesPeek(),
              SectionTitle(
                'Editörün önerileri',
                trailing: advice.isEmpty
                    ? null
                    : Text('${advice.length}',
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
              if (advice.isEmpty)
                const Panel(
                  child: EmptyState(
                    icon: Icons.verified_rounded,
                    title: 'Şu an her şey yolunda',
                    message: 'Tekrarı geçen, yarım kalan ya da zayıf konu yok. '
                        'Konu bitirdikçe ve deneme girdikçe öneriler burada çıkar.',
                  ),
                )
              else
                for (final a in advice) ...[
                  AdviceCard(advice: a),
                  const SizedBox(height: 10),
                ],
              const SectionTitle('Kaynak yol haritası'),
              const ResourceRoadmap(),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Durum raporu kartı
// ---------------------------------------------------------------------------

Color verdictColor(Palette p, Verdict v) => switch (v) {
      Verdict.good => p.success,
      Verdict.warn => p.accent,
      Verdict.bad => p.danger,
      Verdict.none => p.info,
    };

String verdictLabel(Verdict v) => switch (v) {
      Verdict.good => 'Yolundasın',
      Verdict.warn => 'Hızlanmalısın',
      Verdict.bad => 'Geride',
      Verdict.none => 'Veri bekleniyor',
    };

String _dec(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

class ReportCard extends StatelessWidget {
  const ReportCard({super.key, required this.report});
  final StatusReport report;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = report;
    final c = verdictColor(p, r.verdict);
    return Panel(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReportScreen())),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.withValues(alpha: 0.16), p.card],
      ),
      borderColor: c.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('ŞU ANKİ DURUM',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted)),
              const Spacer(),
              Tag(verdictLabel(r.verdict), color: c, icon: Icons.circle),
            ],
          ),
          const SizedBox(height: 10),
          Text(r.headline, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.3)),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('${r.done}/${r.total} konu',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const Spacer(),
              Text('Hedef: ${fmtDateShort(r.finishBy)}',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 6),
          Bar(value: r.total == 0 ? 0 : r.done / r.total, color: c),
          const SizedBox(height: 14),
          Row(
            children: [
              _Metric(label: 'Hızın', value: '${_dec(r.pacePerWeek)}/hf', color: c),
              _Metric(label: 'Gereken', value: '${_dec(r.neededPerWeek)}/hf'),
              _Metric(
                label: 'Son 7 gün',
                value: '%${(r.minutes7 / math.max(1, r.targetMinutes7) * 100).round()}',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('Ayrıntılı rapor', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 13)),
              Icon(Icons.chevron_right_rounded, color: p.accent, size: 18),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ayrıntılı rapor sayfası
// ---------------------------------------------------------------------------

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildReport(s);
    final c = verdictColor(p, r.verdict);
    final subjects = [...r.subjects]
      ..sort((a, b) => (a.done / math.max(1, a.total)).compareTo(b.done / math.max(1, b.total)));
    final weeks = r.weeksToFinish;

    return Scaffold(
      appBar: AppBar(title: const Text('Durum raporu')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              Panel(
                borderColor: c.withValues(alpha: 0.35),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag(verdictLabel(r.verdict), color: c, icon: Icons.circle),
                    const SizedBox(height: 10),
                    Text('Böyle gidersek…', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(r.headline, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.3)),
                    if (r.lines.isNotEmpty) const SizedBox(height: 12),
                    for (final l in r.lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Icon(Icons.circle, size: 6, color: c),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(l, style: const TextStyle(height: 1.45))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width > 560 ? 3 : 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 118,
                ),
                children: [
                  StatTile(label: 'Sınava kalan', value: '${r.daysLeft} gün', icon: Icons.flag_rounded, color: p.accent),
                  StatTile(
                    label: 'Konu bitirme hedefi',
                    value: fmtDateShort(r.finishBy),
                    icon: Icons.event_available_rounded,
                    color: p.info,
                  ),
                  StatTile(
                    label: 'Son 7 gün süre',
                    value: fmtMinutes(r.minutes7),
                    icon: Icons.schedule_rounded,
                    color: p.success,
                  ),
                  StatTile(
                    label: 'Son 7 gün soru',
                    value: fmtInt(r.questions7),
                    icon: Icons.edit_note_rounded,
                    color: p.info,
                  ),
                  StatTile(
                    label: 'Plan uyumu (7 gün)',
                    value: r.planTotal7 == 0 ? '—' : '%${(r.planDone7 / r.planTotal7 * 100).round()}',
                    icon: Icons.task_alt_rounded,
                    color: p.success,
                  ),
                  StatTile(
                    label: 'Geciken tekrar',
                    value: '${r.overdueReviews}',
                    icon: Icons.replay_rounded,
                    color: r.overdueReviews > 0 ? p.danger : p.success,
                  ),
                  if (r.netTrend != null)
                    StatTile(
                      label: 'Son 3 ${r.netTrend!.kind} ort.',
                      value: fmtNet(r.netTrend!.last),
                      icon: Icons.insights_rounded,
                      color: p.accent,
                    ),
                  if (r.netTrend?.diff != null)
                    StatTile(
                      label: 'Önceki 3\'e göre',
                      value: '${r.netTrend!.diff! >= 0 ? '+' : ''}${fmtNet(r.netTrend!.diff!)}',
                      icon: r.netTrend!.diff! >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      color: r.netTrend!.diff! >= 0 ? p.success : p.danger,
                    ),
                ],
              ),
              const SectionTitle('Ders ders'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final sp in subjects)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(sp.subject.fullName,
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                                Text('${sp.done}/${sp.total}',
                                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Bar(value: sp.done / math.max(1, sp.total), color: sp.subject.color, height: 5),
                            const SizedBox(height: 5),
                            Text(
                              sp.remaining == 0
                                  ? 'Bitti — tekrar ve deneme'
                                  : 'Haftada ${_dec(sp.remaining / weeks)} konu gerekir'
                                      '${sp.recent > 0 ? ' • son 4 haftada ${sp.recent} konu' : ''}',
                              style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Nasıl hesaplanıyor? Son 4 haftada bitirdiğin konu sayısından haftalık hızın bulunur. '
                'Sınavdan önceki son $reserveDays gün deneme ve genel tekrar için ayrılır; '
                'konuların o tarihe kadar bitmesi hedeflenir. Hız ≥ gereken ise "yolundasın", '
                '%70\'ine kadar "hızlanmalısın", daha azı "geride" sayılır.',
                style: TextStyle(color: p.faint, fontSize: 12, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Okulda bu hafta
// ---------------------------------------------------------------------------

class SchoolSection extends StatelessWidget {
  const SchoolSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final entries = [
      for (final e in s.school.entries)
        if (s.curriculum.topicById[e.value.topicId] != null) (e.key, e.value, s.curriculum.topicById[e.value.topicId]!),
    ];
    if (entries.isEmpty) {
      return Panel(
        onTap: () => showSchoolPicker(context),
        child: Row(
          children: [
            Icon(Icons.school_rounded, color: p.accent, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Hocanın bu hafta işlediği konuyu seç. Dersten önce bilmen gerekenleri, '
                'derste neye dikkat edeceğini ve hocaya sorabileceğin soruları göstereyim.',
                style: TextStyle(color: p.muted, height: 1.45, fontSize: 13.5),
              ),
            ),
          ],
        ),
      );
    }
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final (sid, mark, t) in entries)
            InkWell(
              onTap: () => showTopicSheet(context, t),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                child: Row(
                  children: [
                    SubjectBadge(label: t.subject.short, color: t.subject.color, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                          const SizedBox(height: 2),
                          Text(
                            '${t.subject.fullName} • ${t.code} • ${_since(mark.since)}',
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          _GuideHint(topic: t),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kaldır',
                      icon: Icon(Icons.close_rounded, color: p.faint, size: 20),
                      onPressed: () => s.setSchoolTopic(sid, null),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _since(DateTime d) {
    final n = daysBetween(dayOf(d), today());
    return n == 0 ? 'bugün seçildi' : '$n gündür';
  }
}

class _GuideHint extends StatelessWidget {
  const _GuideHint({required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = s.guideOf(topic.id);
    final cp = s.checklistProgress(topic.id);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        if (g != null && g.prereqs.isNotEmpty) Tag('${g.prereqs.length} ön bilgi', color: p.info),
        if (g != null && g.ask.isNotEmpty) Tag('${g.ask.length} soru', color: p.accent),
        Tag('${cp.done}/${cp.total} madde', color: cp.done == cp.total ? p.success : p.muted),
      ],
    );
  }
}

/// Okulda işlenen konuyu seçme: önce ders, sonra 11. sınıf konuları.
Future<void> showSchoolPicker(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _SchoolPicker(),
    );

class _SchoolPicker extends StatefulWidget {
  const _SchoolPicker();

  @override
  State<_SchoolPicker> createState() => _SchoolPickerState();
}

class _SchoolPickerState extends State<_SchoolPicker> {
  Subject? subject;
  int grade = 11;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subjects = <Subject>[
      for (final e in s.curriculum.exams)
        for (final sub in s.visibleSubjects(e))
          if (sub.units.any((u) => u.grade > 0)) sub,
    ];
    // 11. sınıf konusu olan dersler başta.
    subjects.sort((a, b) {
      final ah = a.units.any((u) => u.grade == 11) ? 0 : 1;
      final bh = b.units.any((u) => u.grade == 11) ? 0 : 1;
      return ah.compareTo(bh);
    });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, controller) {
        if (subject == null) {
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text('Hangi ders?', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Okulda hoca bu hafta hangi derste hangi konuda?', style: TextStyle(color: p.muted)),
              const SizedBox(height: 14),
              for (final sub in subjects)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SubjectBadge(label: sub.short, color: sub.color, size: 38),
                  title: Text(sub.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: s.school[sub.id] == null
                      ? null
                      : Text('Şu an: ${s.curriculum.topicById[s.school[sub.id]!.topicId]?.name ?? '—'}',
                          style: TextStyle(color: p.accent, fontSize: 12.5)),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.faint),
                  onTap: () => setState(() {
                    subject = sub;
                    final grades = {for (final u in sub.units) if (u.grade > 0) u.grade};
                    grade = grades.contains(11) ? 11 : (grades.toList()..sort()).last;
                  }),
                ),
            ],
          );
        }
        final sub = subject!;
        final grades = ({for (final u in sub.units) if (u.grade > 0) u.grade}.toList()..sort());
        final current = s.school[sub.id]?.topicId;
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(12, 0, 20, 24),
          children: [
            Row(
              children: [
                IconButton(onPressed: () => setState(() => subject = null), icon: const Icon(Icons.arrow_back_rounded)),
                Expanded(child: Text(sub.fullName, style: Theme.of(context).textTheme.titleLarge)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 0, 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final g in grades)
                    ChoiceChip(
                      label: Text('$g. Sınıf'),
                      selected: grade == g,
                      onSelected: (_) => setState(() => grade = g),
                    ),
                ],
              ),
            ),
            for (final u in sub.units.where((u) => u.grade == grade)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 0, 4),
                child: Text(u.name.toUpperCase(),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: p.muted)),
              ),
              for (final t in u.topics)
                ListTile(
                  dense: true,
                  leading: Text(t.code,
                      style: TextStyle(color: sub.color, fontWeight: FontWeight.w800, fontSize: 12.5)),
                  title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  trailing: current == t.id
                      ? Icon(Icons.check_circle_rounded, color: p.success)
                      : (s.guideOf(t.id) != null ? Icon(Icons.menu_book_rounded, color: p.faint, size: 18) : null),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    s.setSchoolTopic(sub.id, t.id);
                    Navigator.of(context).pop();
                    toast(context, 'Okulda bu hafta: ${t.name}');
                  },
                ),
            ],
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Öneri kartı
// ---------------------------------------------------------------------------

({IconData icon, Color color}) _adviceLook(Palette p, AdviceKind k) => switch (k) {
      AdviceKind.review => (icon: Icons.replay_rounded, color: p.danger),
      AdviceKind.school => (icon: Icons.school_rounded, color: p.accent),
      AdviceKind.schoolExam => (icon: Icons.assignment_rounded, color: p.info),
      AdviceKind.weak => (icon: Icons.healing_rounded, color: p.danger),
      AdviceKind.thin => (icon: Icons.edit_note_rounded, color: p.info),
      AdviceKind.stalled => (icon: Icons.hourglass_bottom_rounded, color: p.accent),
      AdviceKind.next => (icon: Icons.flag_rounded, color: p.success),
      AdviceKind.exam => (icon: Icons.timer_rounded, color: p.info),
      AdviceKind.section => (icon: Icons.insights_rounded, color: p.accent),
      AdviceKind.homework => (icon: Icons.assignment_late_rounded, color: p.accent),
      AdviceKind.questions => (icon: Icons.edit_note_rounded, color: p.danger),
    };

class AdviceCard extends StatelessWidget {
  const AdviceCard({super.key, required this.advice});
  final Advice advice;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final a = advice;
    final look = _adviceLook(p, a.kind);
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: look.color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(look.icon, color: look.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(a.body, style: TextStyle(color: p.muted, fontSize: 13, height: 1.45)),
                  ],
                ),
              ),
            ],
          ),
          if (a.topics.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in a.topics.take(6))
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(t.name, style: const TextStyle(fontSize: 12)),
                    onPressed: () => showTopicSheet(context, t),
                  ),
                if (a.topics.length > 6) Tag('+${a.topics.length - 6}'),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (a.topics.length == 1)
                TextButton(
                  onPressed: () => showTopicSheet(context, a.topics.first),
                  child: const Text('Konuyu aç'),
                ),
              if (a.task != null)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    s.addTask(a.task!);
                    toast(context, 'Bugünün planına eklendi');
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Bugüne ekle'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kaynak yol haritası
// ---------------------------------------------------------------------------

class ResourceRoadmap extends StatelessWidget {
  const ResourceRoadmap({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Her konuda aynı sırayı izle. Bir basamağı geçmeden üstüne çıkma; '
            'konu sayfasında hangi basamakta olduğun yazar.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < resourceStages.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Text('${i + 1}',
                          style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                    if (i < resourceStages.length - 1) Container(width: 2, height: 44, color: p.border),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3, bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(resourceStages[i].name, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(resourceStages[i].what, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
                        Text('Ne zaman: ${resourceStages[i].when}',
                            style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Konu sayfasında gösterilen kaynak aşaması göstergesi.
class StageIndicator extends StatelessWidget {
  const StageIndicator({super.key, required this.state, required this.topic});
  final AppState state;
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final stage = resourceStageOf(state, topic);
    final st = resourceStages[stage];
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < resourceStages.length; i++) ...[
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: i <= stage ? p.accent : p.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (i < resourceStages.length - 1) const SizedBox(width: 4),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text('${stage + 1}. basamak: ${st.name}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(st.what, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
        ],
      ),
    );
  }
}

class _SchoolGradesPeek extends StatelessWidget {
  const _SchoolGradesPeek();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final term = currentTerm();
    final avg = termAverage(s, term);
    final upcoming = upcomingSchoolExams(s, days: 21);
    if (s.schoolExams.isEmpty) {
      return Panel(
        onTap: () => openSchoolScreen(context),
        child: Row(
          children: [
            Icon(Icons.assignment_rounded, color: p.info, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Yazılı ve performans notlarını, sınav tarihlerini ve konularını ekle. '
                'Ortalamanı ve sınava kaç gün kaldığını takip edip hazırlık öneririm.',
                style: TextStyle(color: p.muted, height: 1.45, fontSize: 13.5),
              ),
            ),
          ],
        ),
      );
    }
    return Panel(
      onTap: () => openSchoolScreen(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('$term. dönem ortalaması', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(avg == null ? '—' : avg.toStringAsFixed(2).replaceAll('.', ','),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: scoreColor(p, avg))),
            ],
          ),
          if (upcoming.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final x in upcoming.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.event_rounded, size: 16, color: p.info),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${x.course} ${x.label}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    ),
                    Text(
                      daysBetween(today(), dayOf(x.date)) == 0 ? 'bugün' : '${daysBetween(today(), dayOf(x.date))} gün',
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DershanePeek extends StatelessWidget {
  const _DershanePeek();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = weekQuestions(s);
    final pending = s.homework.where((h) => !h.done).length;
    final coach = [for (final b in s.routine) if (b.kind == BlockKind.coach) b];
    return Panel(
      onTap: () => openDershaneScreen(context),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${w.total}', style: TextStyle(color: w.behind(today()) ? p.danger : p.info)),
                    TextSpan(text: ' / ${w.target} soru', style: TextStyle(color: p.muted, fontSize: 14)),
                  ]),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
                ),
              ),
              Tag(pending == 0 ? 'ödev yok' : '$pending ödev', color: pending == 0 ? p.success : p.accent),
              Icon(Icons.chevron_right_rounded, color: p.faint),
            ],
          ),
          const SizedBox(height: 8),
          Bar(value: w.ratio, color: p.info),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.local_library_rounded, size: 16, color: p.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Haftada ${fmtHours(weeklyStudyMinutes(s))} kendi çalışma'
                  '${coach.isEmpty ? '' : ' • koçluk ${trWeekdays[coach.first.weekday - 1]} ${fmtHm(coach.first.start)}'}',
                  style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(onPressed: () => openRoutineScreen(context), child: const Text('Program')),
            ],
          ),
        ],
      ),
    );
  }
}
