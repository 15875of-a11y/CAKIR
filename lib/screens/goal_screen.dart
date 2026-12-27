import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../goal.dart';
import '../models.dart';
import '../programs.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'day_hours.dart' show showHourTargetsSheet;
import 'outlook.dart' show GoalTodayPanel;

void openGoalScreen(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GoalScreen()));

const _warn = Color(0xFFF59E0B);

Color _vColor(Palette p, int? v) => switch (v) {
  1 => p.success,
  0 => _warn,
  -1 => p.danger,
  _ => p.faint,
};

/// YÖK Atlas verisi yüklüyse hedefin programına ait gerçek netler.
NetTarget? atlasNetsFor(Goal g) {
  final pr = ProgramDb.cached?.byCode(g.code);
  if (pr == null || pr.nets.isEmpty) return null;
  return netsFromAtlas(pr.type, pr.nets, pr.score ?? netsForRank(pr.type, pr.rank ?? g.rank).score);
}

class GoalScreen extends StatefulWidget {
  const GoalScreen({super.key});

  @override
  State<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends State<GoalScreen> {
  @override
  void initState() {
    super.initState();
    ProgramDb.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.settings.goal;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hedefim'),
        actions: [
          if (g != null)
            TextButton.icon(
              onPressed: () => showGoalPicker(context),
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('Değiştir'),
            ),
        ],
      ),
      body: g == null ? _NoGoal(onPick: () => showGoalPicker(context)) : _GoalBody(plan: buildGoalPlan(s, g, atlasNets: atlasNetsFor(g))),
    );
  }
}

class _NoGoal extends StatelessWidget {
  const _NoGoal({required this.onPick});
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag_rounded, size: 64, color: p.accent),
              const SizedBox(height: 16),
              const Text(
                'Hedefini koy, yolu çıkaralım',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Bölümünü ve hedef sıralamanı seç. Kaç net yapman, kaç konu bitirmen, günde kaç saat çalışman, '
                'oyuna ve telefona ne kadar ayırabileceğin ve şu an ileride mi geride mi olduğun burada görünecek.',
                style: TextStyle(color: p.muted, height: 1.45),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              FilledButton.icon(onPressed: onPick, icon: const Icon(Icons.flag_rounded), label: const Text('Hedef seç')),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalBody extends StatelessWidget {
  const _GoalBody({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final left = <Widget>[
      _Header(plan: plan),
      const SizedBox(height: 14),
      _Status(plan: plan),
      const SectionTitle('Yapman gereken netler'),
      _Nets(plan: plan),
      const SectionTitle('Bilmen gereken konular'),
      _Topics(plan: plan),
    ];
    final right = <Widget>[
      GoalTodayPanel(needH: plan.tier.avgDailyH, qPerDay: plan.tier.qPerDay),
      const SectionTitle('Günlük düzenin'),
      _Routine(plan: plan),
      const SectionTitle('Yaşam dengesi'),
      _Life(plan: plan),
      const SizedBox(height: 14),
      _SourceNote(plan: plan),
    ];
    if (wide) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 5,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right),
            ),
          ],
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [...left, const SizedBox(height: 26), ...right]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final g = plan.goal;
    final pr = ProgramDb.cached?.byCode(g.code);
    return Panel(
      gradient: LinearGradient(colors: [p.accent.withValues(alpha: .22), p.card], begin: Alignment.topLeft, end: Alignment.bottomRight),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(18)),
            child: Icon(Icons.flag_rounded, color: p.accentInk, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.program, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.15)),
                if (g.university.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    g.university,
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Tag(g.type, color: p.accent, filled: true),
                    Tag('Hedef: ilk ${fmtRank(g.rank)}', color: p.accent, icon: Icons.emoji_events_rounded),
                    Tag(plan.fullTier.name, color: p.info),
                    Tag('~${plan.nets.score.round()} puan', color: p.muted),
                    if (pr?.rank != null) Tag('Taban sıra ${fmtRank(pr!.rank!)} (${pr.year ?? ''})', color: p.success),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              Text(
                '${plan.daysLeft}',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: p.accent),
              ),
              Text(
                'gün',
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final v = plan.overall;
    final c = _vColor(p, v);
    final (title, body, icon) = switch (v) {
      1 => ('Hedefin önündesin', 'Bu tempoyu koru; fazladan zamanı zayıf derslerine ve denemeye ver.', Icons.rocket_launch_rounded),
      0 => ('Tam tempodasın', 'Çizgidesin. Küçük bir artış seni güvenli bölgeye taşır.', Icons.directions_run_rounded),
      -1 => ('Hedefin gerisindesin', 'Kırmızı satırlara odaklan; aşağıda ne kadar artırman gerektiği yazıyor.', Icons.trending_up_rounded),
      _ => (
        'Henüz veri yok',
        'Çalışma kaydı ve deneme girdikçe ileride mi geride mi olduğunu göstereceğim.',
        Icons.hourglass_empty_rounded,
      ),
    };
    return Panel(
      borderColor: c.withValues(alpha: .5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: c, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c),
                    ),
                    Text(body, style: TextStyle(color: p.muted, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final it in plan.pace) _PaceRow(item: it),
        ],
      ),
    );
  }
}

class _PaceRow extends StatelessWidget {
  const _PaceRow({required this.item});
  final PaceItem item;

  String _f(double v) => item.unit == 'saat' ? fmtH(v) : (v >= 10 ? v.round().toString() : v.toStringAsFixed(1));

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = _vColor(p, item.verdict);
    final a = item.actual;
    final label = switch (item.verdict) {
      1 => 'İleride',
      0 => 'Tempoda',
      -1 => 'Geride',
      _ => 'Veri yok',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Text(
                a == null
                    ? 'hedef ${_f(item.target)} ${item.unit == 'saat' ? '' : item.unit}'
                    : '${_f(a)} / ${_f(item.target)} ${item.unit == 'saat' ? '' : item.unit}',
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(width: 8),
              Tag(label, color: c),
            ],
          ),
          const SizedBox(height: 6),
          Bar(value: item.ratio ?? 0, color: c, height: 7),
          if (item.hint.isNotEmpty || (item.verdict == -1 && a != null)) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (item.verdict == -1 && a != null) 'Fark: ${_f(item.target - a)} ${item.unit == 'saat' ? '' : item.unit}'.trim(),
                if (item.hint.isNotEmpty) item.hint,
              ].join(' • '),
              style: TextStyle(color: p.faint, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _Nets extends StatelessWidget {
  const _Nets({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    double? mine(String exam, String key) {
      final kind = exam == 'TYT' ? 'TYT' : 'AYT';
      final m = [
        for (final x in s.mockExams)
          if (x.kind == kind && x.scores[key] != null) x,
      ]..sort((a, b) => a.date.compareTo(b.date));
      if (m.isEmpty) return null;
      final last = m.reversed.take(2).toList();
      return last.fold(0.0, (a, x) => a + x.scores[key]!.net) / last.length;
    }

    Widget group(String title, double total, double? myTotal, Iterable<SectionNeed> secs) {
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const Spacer(),
                Text(
                  '${total.toStringAsFixed(1)} net',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.accent),
                ),
              ],
            ),
            if (myTotal != null)
              Text(
                'Son denemelerin: ${myTotal.toStringAsFixed(1)} net  •  ${myTotal >= total ? 'hedefi geçiyorsun' : '${(total - myTotal).toStringAsFixed(1)} net eksik'}',
                style: TextStyle(color: myTotal >= total ? p.success : p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 10),
            for (final sec in secs) _NetRow(sec: sec, mine: mine(sec.exam, sec.key)),
          ],
        ),
      );
    }

    final tyt = plan.nets.sections.where((x) => x.exam == 'TYT');
    final ayt = plan.nets.sections.where((x) => x.exam != 'TYT');
    return Column(
      children: [
        group('TYT', plan.nets.tyt, plan.lastTyt, tyt),
        const SizedBox(height: 12),
        group(plan.goal.type == 'DİL' ? 'YDT' : 'AYT (${plan.goal.type})', plan.nets.ayt, plan.lastAyt, ayt),
      ],
    );
  }
}

class _NetRow extends StatelessWidget {
  const _NetRow({required this.sec, required this.mine});
  final SectionNeed sec;
  final double? mine;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = mine;
    final c = m == null ? p.accent : (m >= sec.net ? p.success : (m >= sec.net * .85 ? _warn : p.danger));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: Text(sec.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Bar(value: (m ?? 0) / sec.count, color: c, height: 10),
                Align(
                  alignment: Alignment((sec.net / sec.count) * 2 - 1, 0),
                  child: Container(
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              m == null ? '${_n(sec.net)} / ${sec.count}' : '${_n(m)} → ${_n(sec.net)}',
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w800, color: m == null ? p.text : c, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  String _n(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
}

class _Topics extends StatelessWidget {
  const _Topics({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final need = plan.topicsNeeded, done = plan.topicsDone;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProgressRing(
                value: need == 0 ? 0 : done / need,
                size: 64,
                child: Text('${need == 0 ? 0 : (done * 100 / need).round()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$done / $need konu hazır', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      'Kalan ${plan.topicsLeft} konu → haftada ${plan.topicsPerWeek.toStringAsFixed(1)} konu. '
                      'Son 10 hafta tekrar ve denemeye kalsın.',
                      style: TextStyle(color: p.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final x in plan.subjects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SubjectBadge(label: x.subject.short, color: x.subject.color, size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${x.subject.id.startsWith('tyt') ? 'TYT' : 'AYT'} ${x.subject.name}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        const SizedBox(height: 4),
                        Bar(value: x.needed == 0 ? 1 : x.done / x.needed, color: x.subject.color),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 96,
                    child: Text(
                      x.left == 0 ? 'tamam ✓' : '${x.done}/${x.needed} • ${x.left} kaldı',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: x.left == 0 ? p.success : p.muted),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Text('12. sınıf konuları eklenince bu sayılar büyüyecek.', style: TextStyle(color: p.faint, fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _Routine extends StatelessWidget {
  const _Routine({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = plan.tier;
    Widget cell(IconData i, String v, String l, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(i, color: c, size: 20),
            const SizedBox(height: 6),
            Text(
              v,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: c),
            ),
            Text(
              l,
              style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
    final f = plan.fullTier;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [Tag(plan.phase, color: p.accent, icon: Icons.timeline_rounded)],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              cell(Icons.school_rounded, fmtH(t.weekdayH), 'Hafta içi ders\n(okul dışı)', p.accent),
              const SizedBox(width: 8),
              cell(Icons.weekend_rounded, fmtH(t.weekendH), 'Hafta sonu\nders', p.info),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              cell(Icons.edit_note_rounded, '${t.qPerDay}', 'Günlük soru', p.success),
              const SizedBox(width: 8),
              cell(
                Icons.assignment_rounded,
                t.mocksPerWeek >= 1 ? '${t.mocksPerWeek.toStringAsFixed(t.mocksPerWeek % 1 == 0 ? 0 : 1)}/hafta' : '2 haftada 1',
                'Deneme',
                _warn,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${identical(t, f) ? 'Bu tempo' : 'Şimdilik bu kadar yeter; son düzlükte hafta içi ${fmtH(f.weekdayH)}, hafta sonu ${fmtH(f.weekendH)} ve günde ${f.qPerDay} soruya çıkacaksın.'} '
            'Sınava kadar toplam yaklaşık ${(((t.avgDailyH + f.avgDailyH) / 2) * plan.daysLeft).round()} saat ve '
            '${(((t.qPerDay + f.qPerDay) / 2) * plan.daysLeft / 1000).toStringAsFixed(0)} bin soru seni bu hedefe taşır.',
            style: TextStyle(color: p.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _Life extends StatelessWidget {
  const _Life({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final filled = s.settings.life.filled;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  filled ? 'Senin ortalaman ↔ hedefin için önerilen' : 'Önerilen günlük düzen',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton.icon(
                onPressed: () => showLifeSheet(context),
                icon: Icon(filled ? Icons.edit_rounded : Icons.add_rounded, size: 18),
                label: Text(filled ? 'Güncelle' : 'Ortalamamı gir'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final it in plan.life) _LifeRow(item: it),
          if (!filled)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Uyku, oyun, telefon ve arkadaş sürelerini girersen hangisinin hedefe uyduğunu renkle gösteririm. '
                'Telefon süresini Ayarlar → Ekran Süresi\'nden bakabilirsin.',
                style: TextStyle(color: p.faint, fontSize: 12, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

class _LifeRow extends StatelessWidget {
  const _LifeRow({required this.item});
  final LifeItem item;

  static const _icons = {
    'sleep': Icons.bedtime_rounded,
    'study': Icons.menu_book_rounded,
    'game': Icons.sports_esports_rounded,
    'phone': Icons.smartphone_rounded,
    'food': Icons.restaurant_rounded,
    'friends': Icons.groups_rounded,
    'sport': Icons.directions_run_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final v = item.verdict;
    final c = _vColor(p, v);
    final target = item.min != null
        ? '${fmtH(item.min!)}–${fmtH(item.target)}'
        : '${item.lowerIsBetter ? 'en fazla' : 'en az'} ${fmtH(item.target)}';
    final per = item.unit.endsWith('hafta') ? '/hafta' : '/gün';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
            child: Icon(_icons[item.key], size: 18, color: v == null ? p.muted : c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    if (item.actual != null)
                      Text(
                        '${fmtH(item.actual!)}$per',
                        style: TextStyle(fontWeight: FontWeight.w800, color: c),
                      ),
                  ],
                ),
                Text('Hedef: $target$per', style: TextStyle(color: p.muted, fontSize: 12.5)),
                if (item.note.isNotEmpty) Text(item.note, style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceNote extends StatelessWidget {
  const _SourceNote({required this.plan});
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final db = ProgramDb.cached;
    return Text(
      plan.nets.fromAtlas
          ? 'Netler: YÖK Atlas, bu programa ${db?.year ?? ''} yılında yerleşenlerin net ortalamaları. '
                'Çalışma ve yaşam önerileri hedef seviyene göre rehber değerlerdir.'
          : 'Netler, YÖK Atlas 2024–2025\'te bu sıraya yerleşen son adayların gerçek medyan netleridir; '
                'soru zorluğu yıldan yıla değişir. Çalışma ve yaşam önerileri hedef seviyene göre rehber değerlerdir.',
      style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
    );
  }
}

// ---------------------------------------------------------------------------
// Hedef seçici
// ---------------------------------------------------------------------------

Future<void> showGoalPicker(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _GoalPicker());

class _GoalPicker extends StatefulWidget {
  const _GoalPicker();

  @override
  State<_GoalPicker> createState() => _GoalPickerState();
}

class _GoalPickerState extends State<_GoalPicker> {
  final _q = TextEditingController();
  final _uni = TextEditingController();
  final _rankCtl = TextEditingController();
  String? _type;
  String? _program;
  Program? _picked;
  int _rank = 10000;

  @override
  void initState() {
    super.initState();
    ProgramDb.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final g = AppScope.of(context).settings.goal;
    if (g != null && _program == null) {
      _program = g.program;
      _type = g.type;
      _rank = g.rank;
      _uni.text = g.university;
      _picked = ProgramDb.cached?.byCode(g.code);
    }
    _type ??= AppScope.of(context).settings.field;
  }

  @override
  void dispose() {
    _q.dispose();
    _uni.dispose();
    _rankCtl.dispose();
    super.dispose();
  }

  String _norm(String v) => v
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .replaceAll('â', 'a');

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final db = ProgramDb.cached;
    final q = _norm(_q.text.trim());
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    bool hit(String hay) {
      final h = _norm(hay);
      return words.every(h.contains);
    }

    final results = <Widget>[];
    if (db != null && words.isNotEmpty) {
      final list = [
        for (final pr in db.programs)
          if (hit('${pr.name} ${pr.university} ${pr.city}')) pr,
      ]..sort((a, b) => (a.rank ?? 1 << 30).compareTo(b.rank ?? 1 << 30));
      for (final pr in list.take(60)) {
        results.add(
          ListTile(
            dense: true,
            selected: _picked?.code == pr.code,
            title: Text('${pr.name} • ${pr.university}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              [
                pr.city,
                pr.type,
                pr.kind,
                if (pr.rank != null) 'taban sıra ${fmtRank(pr.rank!)}',
                if (pr.quota != null) 'kontenjan ${pr.quota}',
              ].join(' • '),
            ),
            onTap: () => setState(() {
              _picked = pr;
              _program = pr.name;
              _type = pr.type;
              _uni.text = pr.university;
              if (pr.rank != null) _rank = pr.rank!;
            }),
          ),
        );
      }
    } else {
      final list = [
        for (final d in departments)
          if (words.isEmpty ? d.type == _type : hit(d.name)) d,
      ];
      for (final d in list.take(80)) {
        results.add(
          ListTile(
            dense: true,
            selected: _program == d.name,
            leading: Tag(d.type, color: p.accent),
            title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: d.group.isEmpty ? null : Text(d.group),
            onTap: () => setState(() {
              _picked = null;
              _program = d.name;
              _type = d.type;
            }),
          ),
        );
      }
      if (words.isNotEmpty && list.isEmpty) {
        results.add(
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: Text('"${_q.text.trim()}" olarak kaydet'),
            onTap: () => setState(() {
              _picked = null;
              _program = _q.text.trim();
            }),
          ),
        );
      }
    }

    final preview = netsForRank(_type ?? 'SAY', _rank);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Hedefini seç', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _q,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: db == null ? 'Bölüm ara (ör. uçak mühendisliği)' : 'Bölüm, üniversite ya da şehir ara',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'SAY', label: Text('SAY')),
                  ButtonSegment(value: 'EA', label: Text('EA')),
                  ButtonSegment(value: 'SÖZ', label: Text('SÖZ')),
                  ButtonSegment(value: 'DİL', label: Text('DİL')),
                ],
                selected: {_type ?? 'SAY'},
                onSelectionChanged: (v) => setState(() => _type = v.first),
              ),
            ),
            Expanded(child: ListView(children: results)),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Hedef sıralama',
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Text(
                        'ilk ${fmtRank(_rank)}',
                        style: TextStyle(fontWeight: FontWeight.w900, color: p.accent, fontSize: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final r in rankPresets)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(label: Text(fmtRank(r)), selected: _rank == r, onSelected: (_) => setState(() => _rank = r)),
                          ),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _rankCtl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: const InputDecoration(isDense: true, hintText: 'Başka…'),
                            onChanged: (v) {
                              final n = int.tryParse(v);
                              if (n != null && n > 0) setState(() => _rank = n);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bu sıraya yerleşenler (gerçek medyan): TYT ${preview.tyt.round()} + ${_type == 'DİL' ? 'YDT' : 'AYT'} ${preview.ayt.round()} net (~${preview.score.round()} puan)',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                  if (db == null) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _uni,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Üniversite (isteğe bağlı)',
                        prefixIcon: Icon(Icons.account_balance_rounded),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _program == null
                      ? null
                      : () {
                          final s = AppScope.of(context);
                          final old = s.settings.goal;
                          s.updateSettings(
                            (x) => x.goal = Goal(
                              program: _program!,
                              university: _uni.text.trim(),
                              type: _type ?? 'SAY',
                              rank: _rank,
                              code: _picked?.code,
                              createdAt: old?.createdAt,
                            ),
                          );
                          Navigator.pop(context);
                        },
                  icon: const Icon(Icons.flag_rounded),
                  label: Text(_program == null ? 'Bölüm seç' : '$_program • ilk ${fmtRank(_rank)}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Yaşam ortalamaları
// ---------------------------------------------------------------------------

Future<void> showLifeSheet(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _LifeSheet());

class _LifeSheet extends StatefulWidget {
  const _LifeSheet();

  @override
  State<_LifeSheet> createState() => _LifeSheetState();
}

class _LifeSheetState extends State<_LifeSheet> {
  late LifeHabits h;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final o = AppScope.of(context).settings.life;
    h = LifeHabits.fromJson(o.toJson());
    if (!o.filled) {
      h
        ..sleep = 7.5
        ..game = 1
        ..food = 1
        ..phone = 2
        ..friends = 5
        ..sport = 1;
    }
  }

  Widget _row(String label, String per, double v, double max, double step, ValueChanged<double> on) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Text(
                '${fmtH(v)}$per',
                style: TextStyle(fontWeight: FontWeight.w800, color: p.accent),
              ),
            ],
          ),
          Slider(value: v.clamp(0, max), min: 0, max: max, divisions: (max / step).round(), onChanged: (x) => setState(() => on(x))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Günlük ortalaman', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Son bir iki haftanı düşün; dürüst ol, kimse görmüyor.', style: TextStyle(color: Palette.of(context).muted)),
          const SizedBox(height: 12),
          _row('Uyku', '/gün', h.sleep, 12, .25, (v) => h.sleep = v),
          _row('Oyun', '/gün', h.game, 8, .25, (v) => h.game = v),
          _row('Telefon / sosyal medya', '/gün', h.phone, 10, .25, (v) => h.phone = v),
          _row('Yemek', '/gün', h.food, 4, .25, (v) => h.food = v),
          _row('Arkadaşlarla (yüz yüze)', '/hafta', h.friends, 30, .5, (v) => h.friends = v),
          _row('Spor / yürüyüş', '/hafta', h.sport, 15, .5, (v) => h.sport = v),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                h.updated = DateTime.now();
                AppScope.of(context).updateSettings((x) => x.life = h);
                Navigator.pop(context);
              },
              child: const Text('Kaydet'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bugün ekranı / yan panel için küçük hedef kartı.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = s.settings.goal;
    if (g == null) {
      return Panel(
        onTap: () => openGoalScreen(context),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.flag_rounded, color: p.accent),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Hedefini koy: bölüm + sıralama', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      );
    }
    final plan = buildGoalPlan(s, g, atlasNets: atlasNetsFor(g));
    final v = plan.overall;
    final c = _vColor(p, v);
    final label = switch (v) {
      1 => 'İleridesin',
      0 => 'Tempodasın',
      -1 => 'Gerisindesin',
      _ => 'Veri bekleniyor',
    };
    final worst = [
      for (final x in plan.pace)
        if (x.verdict == -1) x,
    ];
    return Panel(
      onTap: () => openGoalScreen(context),
      padding: const EdgeInsets.all(14),
      borderColor: c.withValues(alpha: .45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, color: p.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${g.program} • ilk ${fmtRank(g.rank)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Tag(label, color: c),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'TYT ${plan.nets.tyt.round()} + ${g.type == 'DİL' ? 'YDT' : 'AYT'} ${plan.nets.ayt.round()} net • ${plan.tier.qPerDay} soru/gün',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          Builder(builder: (context) {
            final need = plan.tier.avgDailyH;
            final mine = s.settings.dailyMinutes / 60;
            final ok = mine >= need - 0.01;
            final c2 = ok ? p.success : const Color(0xFFF59E0B);
            return InkWell(
              onTap: () => showHourTargetsSheet(context),
              child: Row(children: [
                Icon(Icons.timer_outlined, size: 15, color: c2),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Gereken günde ${fmtH(need)} • seninki ${fmtH(mine)}',
                    style: TextStyle(color: c2, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Text('değiştir', style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            );
          }),
          if (worst.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Öncelik: ${worst.map((e) => e.label.toLowerCase()).join(', ')}',
              style: TextStyle(color: p.danger, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}
