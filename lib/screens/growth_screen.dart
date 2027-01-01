import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../gamify.dart';
import '../growth.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart' show planWeekStart;
import '../widgets/common.dart';
import '../widgets/study_room.dart';

const growthSections = ['Seviye', 'Rozetler', 'Takvim', 'Hedefler', 'Oda', 'Analiz'];

Future<void> openGrowth(BuildContext context, {int initial = 0}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GrowthScreen(initial: initial)));

/// "Gelişim": seviye ve XP, rozetler, aktivite takvimi, hedefler ve geri sayım, çalışma odası, analiz.
/// Ekranda tek bölüm görünür.
class GrowthScreen extends StatefulWidget {
  const GrowthScreen({super.key, this.initial = 0});
  final int initial;

  @override
  State<GrowthScreen> createState() => _GrowthScreenState();
}

class _GrowthScreenState extends State<GrowthScreen> {
  late int tab = widget.initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = buildGame(s);
    return Scaffold(
      appBar: AppBar(title: const Text('Gelişim')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < growthSections.length; i++)
                      ChoiceChip(
                        label: Text(i == 1 ? '${growthSections[i]} ${g.earned.length}/${gameBadges.length}' : growthSections[i]),
                        selected: tab == i,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => tab = i),
                      ),
                  ],
                ),
              ),
              Divider(height: 10, color: p.border),
              Expanded(
                child: ListView(
                  key: ValueKey('growth-$tab'),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
                  children: switch (tab) {
                    0 => _level(context, s, g),
                    1 => _badges(context, g),
                    2 => _calendar(context, s, g),
                    3 => _goals(context, s, g),
                    4 => _room(context, s, g),
                    _ => _analysis(context, s),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Seviye
  List<Widget> _level(BuildContext context, AppState s, GameReport g) {
    final p = Palette.of(context);
    final rank = g.rank;
    final next = nextRank(g.level);
    final src = g.bySource.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxSrc = src.isEmpty ? 1 : src.first.value;
    final last14 = [for (var i = 13; i >= 0; i--) (addDays(today(), -i), g.xpOn(addDays(today(), -i)))];
    final max14 = last14.fold(1, (a, x) => math.max(a, x.$2));
    return [
      Reveal(
        child: Panel(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [rank.color.withValues(alpha: 0.22), p.card]),
          child: Column(children: [
            Row(children: [
              LevelOrb(level: g.level, pct: g.levelPct, color: rank.color, size: 112),
              const SizedBox(width: 18),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(rank.icon, color: rank.color, size: 20),
                    const SizedBox(width: 6),
                    Flexible(child: Text(rank.name, style: TextStyle(color: rank.color, fontWeight: FontWeight.w900, fontSize: 20))),
                  ]),
                  const SizedBox(height: 4),
                  Text(rank.motto, style: TextStyle(color: p.muted, fontSize: 13, height: 1.35)),
                  const SizedBox(height: 10),
                  AnimatedCount(value: g.xp, fromZero: true, format: (v) => '${fmtInt(v)} XP', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
                  Text('toplam', style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Bar(value: g.levelPct, color: rank.color, height: 10),
            const SizedBox(height: 8),
            Row(children: [
              Text('${fmtInt(g.intoLevel)} / ${fmtInt(g.levelSpan)} XP', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Seviye ${g.level + 1} için ${fmtInt(g.levelEnd - g.xp)} XP',
                    textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _Mini(label: 'Bugün', value: '+${fmtInt(g.xpToday)} XP', color: p.accent)),
              const SizedBox(width: 8),
              Expanded(child: _Mini(label: 'Son 7 gün', value: '+${fmtInt(g.xpWeek)} XP', color: p.accent2)),
              const SizedBox(width: 8),
              Expanded(child: _Mini(label: 'Seri', value: '${g.streak} gün', color: const Color(0xFFF59E0B))),
            ]),
          ]),
        ),
      ),
      const SectionTitle('Son 14 gün'),
      Panel(
        child: SizedBox(
          height: 120,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (d, x) in last14)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (x > 0)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(x >= 1000 ? '${(x / 1000).toStringAsFixed(1).replaceAll('.', ',')}b' : '$x',
                            maxLines: 1, style: TextStyle(fontSize: 9, color: p.muted, fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(height: 2),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: x / max14),
                      duration: motionDuration(context, const Duration(milliseconds: 700)),
                      curve: Motion.curve,
                      builder: (_, v, _) => Container(
                        height: math.max(3, 60 * v),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [p.accent, d == today() ? p.accent2 : p.accent.withValues(alpha: 0.6)]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(trWeekdaysShort[d.weekday - 1].substring(0, 2), style: TextStyle(fontSize: 9.5, color: d == today() ? p.text : p.faint, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
      const SectionTitle('Rütbeler'),
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(children: [
          for (final r in ranks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: g.level >= r.from ? r.color.withValues(alpha: 0.18) : p.surface,
                    border: Border.all(color: g.level >= r.from ? r.color : p.border, width: r == rank ? 2 : 1),
                  ),
                  child: Icon(g.level >= r.from ? r.icon : Icons.lock_rounded, size: 19, color: g.level >= r.from ? r.color : p.faint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, style: TextStyle(fontWeight: FontWeight.w800, color: g.level >= r.from ? p.text : p.muted)),
                    Text('Seviye ${r.from}+', style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                ),
                if (r == rank)
                  Tag('Şu an', color: r.color, filled: true)
                else if (g.level >= r.from)
                  Icon(Icons.check_rounded, color: p.success, size: 20)
                else
                  Text('${fmtInt(xpForLevel(r.from) - g.xp)} XP', style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
        ]),
      ),
      if (next != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('${next.name} rütbesine ${fmtInt(xpForLevel(next.from) - g.xp)} XP kaldı.', style: TextStyle(color: p.muted, fontSize: 12.5)),
        ),
      const SectionTitle('XP nereden geldi'),
      Panel(
        child: Column(children: [
          if (src.isEmpty) Text('Henüz XP yok. İlk çalışmanı kaydet.', style: TextStyle(color: p.muted)),
          for (final e in src) ...[
            Row(children: [
              Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(fmtInt(e.value), style: TextStyle(color: p.muted, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 5),
            Bar(value: e.value / maxSrc, color: p.accent),
            const SizedBox(height: 10),
          ],
        ]),
      ),
      const SectionTitle('XP nasıl kazanılır'),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (t, d) in xpRules)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.bolt_rounded, size: 18, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '$t: ', style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: d, style: TextStyle(color: p.muted)),
                  ])),
                ),
              ]),
            ),
          Text('XP girdiğin kayıtlardan hesaplanır; uygulamayı açık bırakmak XP kazandırmaz. Kayıt silinirse XP de düşer.', style: TextStyle(color: p.faint, fontSize: 12, height: 1.4)),
        ]),
      ),
    ];
  }

  // ---------------------------------------------------------------- Rozetler
  List<Widget> _badges(BuildContext context, GameReport g) {
    final p = Palette.of(context);
    final nb = nextBadge(g);
    final list = [...gameBadges]..sort((a, b) {
        final ea = g.earned[a.id], eb = g.earned[b.id];
        if ((ea == null) != (eb == null)) return ea == null ? 1 : -1;
        if (ea != null && eb != null) return eb.compareTo(ea);
        final pa = (g.progress[a.id] ?? 0) / a.goal, pb = (g.progress[b.id] ?? 0) / b.goal;
        return pb.compareTo(pa);
      });
    return [
      Panel(
        child: Row(children: [
          Icon(Icons.emoji_events_rounded, color: tierColors[2], size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${g.earned.length} / ${gameBadges.length} rozet', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              if (nb != null)
                Text('Sıradaki: ${nb.name} (${_prog(g, nb)})', style: TextStyle(color: p.muted, fontSize: 12.5))
              else
                Text('Kilitli rozetler gri; dokun, şartını gör.', style: TextStyle(color: p.muted, fontSize: 12.5)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth > 600 ? 5 : (box.maxWidth > 420 ? 4 : 3);
        return GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.78,
          children: [
            for (var i = 0; i < list.length; i++)
              Reveal(delay: i, child: _BadgeTile(badge: list[i], game: g)),
          ],
        );
      }),
    ];
  }

  // ---------------------------------------------------------------- Takvim
  List<Widget> _calendar(BuildContext context, AppState s, GameReport g) {
    final p = Palette.of(context);
    var act = 0, goal = 0, mins = 0;
    for (var i = 0; i < 28; i++) {
      final d = g.days[addDays(today(), -i)];
      if (d == null) continue;
      if (d.rawMinutes > 0) act++;
      if (d.goal) goal++;
      mins += d.rawMinutes;
    }
    final best = g.bestDay;
    return [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Çalışma haritası', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 4),
          Text('Her kare bir gün. Renk, o günün saat hedefine göre koyulaşır; en koyu = hedef tamam. Güne dokun, ayrıntısı açılır.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 14),
          ActivityHeatmap(game: g),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _Mini(label: 'Son 28 gün', value: '$act gün çalıştın', color: p.accent)),
        const SizedBox(width: 8),
        Expanded(child: _Mini(label: 'Hedef tamam', value: '$goal gün', color: p.success)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: _Mini(label: '28 gün toplam', value: fmtMinutes(mins), color: p.accent2)),
        const SizedBox(width: 8),
        Expanded(
          child: _Mini(label: 'Rekor gün', value: best == null ? '—' : '${fmtMinutes(best.rawMinutes)} • ${fmtDateShort(best.day)}', color: const Color(0xFFF59E0B)),
        ),
      ]),
    ];
  }

  // ---------------------------------------------------------------- Hedefler
  List<Widget> _goals(BuildContext context, AppState s, GameReport g) {
    final p = Palette.of(context);
    return [
      LiveCountdown(target: s.settings.examDate),
      const SectionTitle('Kilometre taşları'),
      for (final m in g.milestones)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
                Text('%${(m.pct * 100).round()}', style: TextStyle(color: p.accent, fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 8),
              Bar(value: m.pct, color: m.done ? p.success : p.accent, height: 9),
              const SizedBox(height: 8),
              Text(
                '${_num(m.value)} / ${_num(m.goal)} ${m.unit} • ${m.done ? 'tamam' : '${_num(m.left)} ${m.unit} kaldı'}',
                style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                m.done
                    ? 'Bu hedefe ulaştın.'
                    : m.eta != null
                        ? 'Son 4 haftadaki temponla tahmini: ${fmtDate(m.eta!)}'
                        : (m.perDay == null && (m.unit == 'saat' || m.unit == 'soru' || m.unit == 'XP')
                            ? 'Tahmin için son 4 haftada en az 5 gün çalışma kaydı gerekiyor.'
                            : 'Tahmini tarih hesaplanmıyor.'),
                style: TextStyle(color: p.faint, fontSize: 12),
              ),
            ]),
          ),
        ),
    ];
  }

  String _num(double v) => v >= 100 || v == v.roundToDouble() ? fmtInt(v.round()) : v.toStringAsFixed(1);

  // ---------------------------------------------------------------- Oda
  List<Widget> _room(BuildContext context, AppState s, GameReport g) {
    final p = Palette.of(context);
    final trophies = [for (final b in gameBadges) if (g.earned.containsKey(b.id) && b.tier >= 2) b].length;
    final books = g.topicsDone + g.totalMinutes ~/ (60 * 20);
    final next = roomItems.where((x) => x.level > g.level).firstOrNull;
    return [
      Reveal(
        child: StudyRoom(
          level: g.level,
          streak: g.streak,
          books: books,
          trophies: trophies,
          daysLeft: math.max(0, daysBetween(today(), dayOf(s.settings.examDate))),
          studying: s.swRunning,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'Odan seviyenle büyür: yeni eşyalar açılır, kitaplık bitirdiğin konular ve çalışma saatinle dolar, çiçek serin uzadıkça yapraklanır, kronometre çalışırken lamba yanar.',
        style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
      ),
      if (next != null) ...[
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            Icon(Icons.lock_clock_rounded, color: p.accent),
            const SizedBox(width: 10),
            Expanded(child: Text('Sıradaki: ${next.name} • Seviye ${next.level} (${fmtInt(xpForLevel(next.level) - g.xp)} XP kaldı)', style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
      ],
      const SectionTitle('Eşyalar'),
      for (final it in roomItems)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Icon(g.level >= it.level ? Icons.check_circle_rounded : Icons.lock_rounded, size: 20, color: g.level >= it.level ? p.success : p.faint),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.name, style: TextStyle(fontWeight: FontWeight.w800, color: g.level >= it.level ? p.text : p.muted)),
                Text(it.desc, style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
            Text('Sv. ${it.level}', style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
    ];
  }

  // ---------------------------------------------------------------- Analiz
  List<Widget> _analysis(BuildContext context, AppState s) {
    final p = Palette.of(context);
    final a = analyzeGrowth(s);
    if (a.notEnough != null) {
      return [EmptyState(icon: Icons.insights_rounded, title: 'Henüz erken', message: a.notEnough!)];
    }
    final max7 = a.last7.fold(1, math.max);
    return [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Son 7 gün', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            Text(fmtMinutes(a.week), style: TextStyle(color: p.accent, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 90,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: a.last7[i] / max7),
                        duration: motionDuration(context, const Duration(milliseconds: 700)),
                        curve: Motion.curve,
                        builder: (_, v, _) => Container(
                          height: math.max(3, 62 * v),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [p.accent, p.accent2]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(trWeekdaysShort[addDays(today(), i - 6).weekday - 1], style: TextStyle(fontSize: 10, color: p.faint, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < a.items.length; i++)
        Reveal(
          delay: i,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _InsightCard(insight: a.items[i]),
          ),
        ),
      Text('Bütün değerlendirmeler girdiğin kayıtlardan hesaplanır; veri azsa o madde gösterilmez.', style: TextStyle(color: p.faint, fontSize: 12)),
    ];
  }
}

String _prog(GameReport g, GameBadge b) {
  final v = g.progress[b.id] ?? 0;
  String f(double x) => x >= 100 || x == x.roundToDouble() ? fmtInt(x.floor()) : x.toStringAsFixed(1);
  return '${f(math.min(v, b.goal.toDouble()))} / ${fmtInt(b.goal)}';
}

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.color});
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: color))),
      ]),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight});
  final Insight insight;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final x = insight;
    final c = x.good == null ? p.info : (x.good! ? p.success : p.warn);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
            child: Icon(x.good == null ? Icons.insights_rounded : (x.good! ? Icons.trending_up_rounded : Icons.trending_down_rounded), size: 18, color: c),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(x.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
        ]),
        const SizedBox(height: 8),
        Text(x.body, style: TextStyle(color: p.text, height: 1.4)),
        if (x.tip != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.tips_and_updates_rounded, size: 18, color: c),
              const SizedBox(width: 8),
              Expanded(child: Text(x.tip!, style: const TextStyle(height: 1.35, fontSize: 13))),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// Seviye halkası: XP ilerlemesi halka, ortada seviye numarası.
class LevelOrb extends StatelessWidget {
  const LevelOrb({super.key, required this.level, required this.pct, required this.color, this.size = 64});
  final int level;
  final double pct;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: pct.clamp(0.0, 1.0)),
      duration: motionDuration(context, const Duration(milliseconds: 900)),
      curve: Motion.curve,
      builder: (_, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _OrbPainter(v, color, p.border, size * 0.085),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$level', style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w900, height: 1)),
              if (size >= 80) Text('SEVİYE', style: TextStyle(fontSize: size * 0.085, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: p.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.v, this.color, this.track, this.stroke);
  final double v, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - stroke / 2;
    canvas.drawCircle(c, r + stroke * 0.2, Paint()..color = color.withValues(alpha: 0.08));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (v <= 0) return;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: 3 * math.pi / 2,
          colors: [Color.lerp(color, Colors.white, 0.35)!, color, color],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );
    final a = -math.pi / 2 + 2 * math.pi * v;
    canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r, stroke * 0.42, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_OrbPainter o) => o.v != v || o.color != color || o.track != track;
}

/// Rozet kutucuğu: kazanıldıysa renkli madalya ve tarih, değilse gri ve ilerleme.
class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.game});
  final GameBadge badge;
  final GameReport game;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final at = game.earned[badge.id];
    final pct = badge.goal <= 1 ? 0.0 : ((game.progress[badge.id] ?? 0) / badge.goal).clamp(0.0, 1.0);
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      onTap: () => showBadgeSheet(context, badge, game),
      child: Column(children: [
        Medal(badge: badge, earned: at != null, size: 54),
        const SizedBox(height: 8),
        Text(badge.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: at != null ? p.text : p.muted, height: 1.2)),
        const Spacer(),
        if (at != null)
          Text(fmtDateShort(at), style: TextStyle(color: p.faint, fontSize: 11))
        else if (badge.goal > 1)
          Bar(value: pct, color: tierColors[badge.tier], height: 4)
        else
          Icon(Icons.lock_rounded, size: 13, color: p.faint),
      ]),
    );
  }
}

/// Madalya: kademe rengi (bronz, gümüş, altın, elmas) ve simge.
class Medal extends StatelessWidget {
  const Medal({super.key, required this.badge, required this.earned, this.size = 54});
  final GameBadge badge;
  final bool earned;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = tierColors[badge.tier];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: earned
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, 0.35)!, c, Color.lerp(c, Colors.black, 0.25)!])
            : null,
        color: earned ? null : p.surface,
        border: Border.all(color: earned ? Color.lerp(c, Colors.white, 0.5)! : p.border, width: 2),
        boxShadow: earned ? [BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: size * 0.3)] : null,
      ),
      child: Icon(earned ? badge.icon : Icons.lock_rounded, size: size * 0.46, color: earned ? const Color(0xFF1B1405) : p.faint),
    );
  }
}

Future<void> showBadgeSheet(BuildContext context, GameBadge b, GameReport g) {
  final at = g.earned[b.id];
  return showModalBottomSheet(
    context: context,
    builder: (ctx) {
      final p = Palette.of(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Medal(badge: b, earned: at != null, size: 92),
            const SizedBox(height: 14),
            Text(b.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
            const SizedBox(height: 4),
            Tag(tierNames[b.tier], color: tierColors[b.tier]),
            const SizedBox(height: 12),
            Text(b.desc, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 14.5, height: 1.4)),
            const SizedBox(height: 14),
            if (at != null)
              Text('Kazanıldı: ${fmtDate(at)}', style: TextStyle(color: p.success, fontWeight: FontWeight.w800))
            else if (b.goal > 1) ...[
              Bar(value: ((g.progress[b.id] ?? 0) / b.goal).clamp(0.0, 1.0), color: tierColors[b.tier], height: 9),
              const SizedBox(height: 6),
              Text(_prog(g, b), style: TextStyle(color: p.muted, fontWeight: FontWeight.w800)),
            ] else
              Text('Henüz kazanılmadı', style: TextStyle(color: p.faint, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
    },
  );
}

/// GitHub tarzı çalışma haritası. Hafta başlangıcı uygulamadaki hafta gününe göre.
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({super.key, required this.game});
  final GameReport game;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    return LayoutBuilder(builder: (context, box) {
      const label = 30.0, gap = 3.0;
      final cell = box.maxWidth > 560 ? 17.0 : 19.0;
      final weeks = ((box.maxWidth - label) / (cell + gap)).floor().clamp(8, 53);
      final start = addDays(planWeekStart(s, t0), -(weeks - 1) * 7);
      Color col(int lv) => switch (lv) {
            0 => p.border.withValues(alpha: 0.55),
            1 => p.accent.withValues(alpha: 0.28),
            2 => p.accent.withValues(alpha: 0.5),
            3 => p.accent.withValues(alpha: 0.78),
            _ => Color.lerp(p.accent, p.accent2, 0.35)!,
          };
      final months = <Widget>[];
      int? lastMonth;
      for (var w = 0; w < weeks; w++) {
        final d = addDays(start, w * 7);
        final end = addDays(d, 6);
        final m = end.day <= 7 ? end.month : (w == 0 ? d.month : null);
        months.add(SizedBox(
          width: cell + gap,
          height: 14,
          child: m != null && m != lastMonth
              ? OverflowBox(
                  alignment: Alignment.centerLeft,
                  maxWidth: 40,
                  child: Text(trMonthsShort[m - 1], style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700)),
                )
              : null,
        ));
        if (m != null) lastMonth = m;
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const SizedBox(width: label), ...months]),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: label,
            child: Column(children: [
              for (var r = 0; r < 7; r++)
                SizedBox(
                  height: cell + gap,
                  child: r.isEven
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Text(trWeekdaysShort[addDays(start, r).weekday - 1], style: TextStyle(fontSize: 9.5, color: p.faint, fontWeight: FontWeight.w700)),
                        )
                      : null,
                ),
            ]),
          ),
          for (var w = 0; w < weeks; w++)
            Column(children: [
              for (var r = 0; r < 7; r++)
                () {
                  final d = addDays(start, w * 7 + r);
                  if (d.isAfter(t0)) return SizedBox(width: cell + gap, height: cell + gap);
                  final g = game.days[d];
                  final lv = heatLevel(g?.rawMinutes ?? 0, s.targetFor(d));
                  return Padding(
                    padding: const EdgeInsets.only(right: gap, bottom: gap),
                    child: GestureDetector(
                      onTap: () => showGameDay(context, d),
                      child: Tooltip(
                        message: '${fmtDateShort(d)} • ${fmtMinutes(g?.rawMinutes ?? 0)}',
                        child: Container(
                          width: cell,
                          height: cell,
                          decoration: BoxDecoration(
                            color: col(lv),
                            borderRadius: BorderRadius.circular(4),
                            border: d == t0 ? Border.all(color: p.text, width: 1.4) : null,
                          ),
                        ),
                      ),
                    ),
                  );
                }(),
            ]),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text('Az', style: TextStyle(fontSize: 10.5, color: p.faint)),
          const SizedBox(width: 4),
          for (var i = 0; i <= 4; i++)
            Container(width: 11, height: 11, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: col(i), borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 4),
          Text('Hedef', style: TextStyle(fontSize: 10.5, color: p.faint)),
        ]),
      ]);
    });
  }
}

/// Bir günün ayrıntısı: süre, soru, XP, dersler ve kayıtlar.
Future<void> showGameDay(BuildContext context, DateTime day) {
  final s = AppScope.read(context);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final p = Palette.of(ctx);
      final g = buildGame(s);
      final d = g.days[day];
      final logs = s.logs.where((l) => dayOf(l.date) == day).toList()..sort((a, b) => a.date.compareTo(b.date));
      final bySub = <String, int>{};
      for (final l in logs) {
        final sub = s.curriculum.topicById[l.topicId]?.subject ?? s.curriculum.subjectById[l.subjectId];
        final k = sub?.fullName ?? 'Serbest';
        bySub[k] = (bySub[k] ?? 0) + l.minutes;
      }
      final cor = logs.fold(0, (a, l) => a + l.correct), wr = logs.fold(0, (a, l) => a + l.wrong);
      final target = s.targetFor(day);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(fmtDayLong(day), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _Mini(label: 'Süre', value: fmtMinutes(d?.rawMinutes ?? 0), color: p.accent)),
              const SizedBox(width: 8),
              Expanded(child: _Mini(label: 'Soru', value: '${d?.questions ?? 0}', color: p.info)),
              const SizedBox(width: 8),
              Expanded(child: _Mini(label: 'XP', value: '+${d?.xp ?? 0}', color: const Color(0xFFF59E0B))),
            ]),
            const SizedBox(height: 10),
            Text(
              '${(d?.goal ?? false) ? 'Hedef tamam' : 'Hedef: ${fmtMinutes(target)}'}${cor + wr > 0 ? ' • $cor doğru, $wr yanlış' : ''}',
              style: TextStyle(color: (d?.goal ?? false) ? p.success : p.muted, fontWeight: FontWeight.w700),
            ),
            if (bySub.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final e in (bySub.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                    Text(fmtMinutes(e.value), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ],
            if (logs.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('KAYITLAR', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted)),
              const SizedBox(height: 6),
              for (final l in logs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${fmtHm(l.date.subtract(Duration(minutes: l.minutes)).hour * 60 + l.date.subtract(Duration(minutes: l.minutes)).minute)}  '
                    '${s.curriculum.topicById[l.topicId]?.name ?? s.curriculum.subjectById[l.subjectId]?.fullName ?? 'Serbest çalışma'} • ${fmtMinutes(l.minutes)}${l.questions > 0 ? ' • ${l.questions} soru' : ''}',
                    style: TextStyle(color: p.text, fontSize: 13),
                  ),
                ),
            ] else
              Padding(padding: const EdgeInsets.only(top: 12), child: Text('Bu gün kayıt yok.', style: TextStyle(color: p.faint))),
          ]),
        ),
      );
    },
  );
}

/// Canlı YKS geri sayımı: gün, saat, dakika, saniye. Tarih ayarlanabilir.
class LiveCountdown extends StatefulWidget {
  const LiveCountdown({super.key, required this.target});
  final DateTime target;

  @override
  State<LiveCountdown> createState() => _LiveCountdownState();
}

class _LiveCountdownState extends State<LiveCountdown> {
  late final Timer t = Timer.periodic(const Duration(seconds: 1), (_) {
    if (mounted) setState(() {});
  });

  @override
  void dispose() {
    t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.read(context);
    final diff = widget.target.difference(DateTime.now());
    final past = diff.isNegative;
    final d = past ? 0 : diff.inDays, h = past ? 0 : diff.inHours % 24, m = past ? 0 : diff.inMinutes % 60, sec = past ? 0 : diff.inSeconds % 60;
    Widget box(String v, String l) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
            child: Column(children: [
              Text(v, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 24, fontFeatures: [FontFeature.tabularFigures()])),
              Text(l, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    return Panel(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.accent.withValues(alpha: 0.25), p.accent2.withValues(alpha: 0.08), p.card]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Tag('YKS ${widget.target.year}', color: p.accent, filled: true),
          const Spacer(),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: TextButton.icon(
                onPressed: () async {
                  final x = await showDatePicker(context: context, initialDate: widget.target, firstDate: DateTime(2024), lastDate: DateTime(2032));
                  if (x != null) s.updateSettings((st) => st.examDate = DateTime(x.year, x.month, x.day, 10, 15));
                },
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                label: const Text('Tarihi değiştir'),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(fmtInt(d), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 52, height: 1, letterSpacing: -1.5)),
          const SizedBox(width: 8),
          Flexible(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('gün kaldı', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 16)))),
        ]),
        const SizedBox(height: 4),
        Text('${fmtDate(widget.target)} • ${(d / 7).floor()} hafta', style: TextStyle(color: p.muted, fontSize: 12.5)),
        const SizedBox(height: 14),
        Row(children: [
          box(h.toString().padLeft(2, '0'), 'saat'),
          const SizedBox(width: 8),
          box(m.toString().padLeft(2, '0'), 'dakika'),
          const SizedBox(width: 8),
          box(sec.toString().padLeft(2, '0'), 'saniye'),
        ]),
        const SizedBox(height: 10),
        Text('Sınav tarihi resmî takvim açıklanınca buradan ya da Ayarlar\'dan güncellenir.', style: TextStyle(color: p.faint, fontSize: 11.5)),
      ]),
    );
  }
}

/// Bugün ekranındaki seviye şeridi: seviye halkası, rütbe, XP çubuğu. Dokununca Gelişim açılır.
class LevelStrip extends StatelessWidget {
  const LevelStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = buildGame(s);
    final rank = g.rank;
    return Pressable(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openGrowth(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
          child: Row(children: [
            LevelOrb(level: g.level, pct: g.levelPct, color: rank.color, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(rank.name, style: TextStyle(color: rank.color, fontWeight: FontWeight.w900, fontSize: 14)),
                  const Spacer(),
                  Text('bugün +${fmtInt(g.xpToday)} XP', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
                const SizedBox(height: 6),
                Bar(value: g.levelPct, color: rank.color, height: 6),
                const SizedBox(height: 4),
                Text('${fmtInt(g.levelEnd - g.xp)} XP sonra seviye ${g.level + 1} • ${g.earned.length} rozet',
                    style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: p.faint),
          ]),
        ),
      ),
    );
  }
}

/// Koç sekmesindeki giriş kartı.
class GrowthCard extends StatelessWidget {
  const GrowthCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = buildGame(s);
    return Panel(
      onTap: () => openGrowth(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.auto_graph_rounded, color: p.accent, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('GELİŞİM', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted))),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          LevelOrb(level: g.level, pct: g.levelPct, color: g.rank.color, size: 58),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Seviye ${g.level} • ${g.rank.name}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 2),
              Text('${fmtInt(g.xp)} XP • ${g.earned.length}/${gameBadges.length} rozet • ${g.streak} gün seri', style: TextStyle(color: p.muted, fontSize: 12.5)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (i, t) in const [(1, 'Rozetler'), (2, 'Takvim'), (3, 'Hedefler'), (4, 'Oda'), (5, 'Analiz')])
            ActionChip(
              label: Text(t),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onPressed: () => openGrowth(context, initial: i),
            ),
        ]),
      ]),
    );
  }
}
