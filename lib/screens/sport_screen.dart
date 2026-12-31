import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../sport.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

const _fire = Color(0xFFF97316);
const _pink = Color(0xFFEC4899);

/// Spor sekmesi: evde kısa karın / yan devresi, haftalık seri, hareketler, vücut verileri.
class SportScreen extends StatefulWidget {
  const SportScreen({super.key});

  @override
  State<SportScreen> createState() => _SportScreenState();
}

class _SportScreenState extends State<SportScreen> {
  String routineId = 'mini';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = routines.firstWhere((x) => x.id == routineId);
    final t0 = today();
    final todayLogs = [for (final l in s.sportLogs) if (sameDay(l.date, t0)) l];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
              children: [
                Text('SPOR', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: _fire)),
                const SizedBox(height: 3),
                Text('Evde karın ve yanlar', style: Theme.of(context).textTheme.headlineSmall),
                Text('Kısa, ekipmansız, ders arasına sığar.', style: TextStyle(color: p.muted)),
                const SizedBox(height: 14),
                _Hero(
                  routine: r,
                  doneToday: todayLogs,
                  onPick: (id) => setState(() => routineId = id),
                ),
                const SizedBox(height: 14),
                const _WeekStrip(),
                const SizedBox(height: 18),
                const SectionTitle('Hareketler'),
                const SizedBox(height: 8),
                const _ExerciseGrid(),
                const SizedBox(height: 18),
                const SectionTitle('Vücut verilerin'),
                const SizedBox(height: 8),
                const _BodyPanel(),
                const SizedBox(height: 18),
                const _TruthCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.routine, required this.doneToday, required this.onPick});
  final Routine routine;
  final List<SportLog> doneToday;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final done = doneToday.isNotEmpty;
    final mins = doneToday.fold<int>(0, (a, l) => a + l.seconds) ~/ 60;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_fire.withValues(alpha: .28), _pink.withValues(alpha: .14), p.card],
        ),
        border: Border.all(color: _fire.withValues(alpha: .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(done ? Icons.local_fire_department_rounded : Icons.bolt_rounded, color: _fire),
          const SizedBox(width: 6),
          Expanded(
            child: Text(done ? 'Bugün yaptın 🔥 ${mins < 1 ? '<1' : mins} dk' : 'Bugünün devresi',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final r in routines) ...[
            Expanded(
              child: _RoutineChip(r: r, selected: r.id == routine.id, onTap: () => onPick(r.id)),
            ),
            if (r != routines.last) const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 12),
        Text(routine.blurb, style: TextStyle(color: p.muted, fontSize: 12.5)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final id in routine.ids)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: p.text.withValues(alpha: .07), borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(exerciseById(id).icon, size: 13, color: _fire),
                const SizedBox(width: 4),
                Text(exerciseById(id).name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ]),
            ),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _fire,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => openWorkout(context, routine),
            icon: const Icon(Icons.play_arrow_rounded, size: 26),
            label: Text('${done ? 'Bir daha' : 'Başla'} • ~${routine.minutes} dk',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
        ),
      ]),
    );
  }
}

class _RoutineChip extends StatelessWidget {
  const _RoutineChip({required this.r, required this.selected, required this.onTap});
  final Routine r;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: selected ? _fire.withValues(alpha: .22) : p.text.withValues(alpha: .05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? _fire : p.border, width: selected ? 1.6 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            Text(r.name, style: TextStyle(fontWeight: FontWeight.w900, color: selected ? _fire : p.text)),
            Text('~${r.minutes} dk • ${r.rounds} tur', style: TextStyle(fontSize: 11, color: p.muted)),
          ]),
        ),
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final t0 = today();
    final start = addDays(t0, -(t0.weekday - 1));
    bool did(DateTime d) => s.sportLogs.any((l) => sameDay(l.date, d));
    var streak = 0;
    for (var d = did(t0) ? t0 : addDays(t0, -1); did(d); d = addDays(d, -1)) {
      streak++;
    }
    final weekSec = s.sportLogs.where((l) => !l.date.isBefore(start)).fold<int>(0, (a, l) => a + l.seconds);
    final weekDays = List.generate(7, (i) => did(addDays(start, i))).where((x) => x).length;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Text('Bu hafta', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const Spacer(),
          if (streak > 0) Tag('🔥 $streak gün üst üste', color: _fire),
        ]),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < 7; i++)
            Builder(builder: (_) {
              final d = addDays(start, i);
              final ok = did(d);
              final isToday = sameDay(d, t0);
              return Column(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ok ? _fire : (d.isAfter(t0) ? Colors.transparent : p.text.withValues(alpha: .06)),
                    border: Border.all(color: isToday ? _fire : (ok ? _fire : p.border), width: isToday ? 2 : 1),
                  ),
                  child: Icon(ok ? Icons.check_rounded : Icons.circle, size: ok ? 20 : 5, color: ok ? Colors.white : p.faint),
                ),
                const SizedBox(height: 4),
                Text(trWeekdaysShort[i], style: TextStyle(fontSize: 11, color: isToday ? _fire : p.muted, fontWeight: FontWeight.w700)),
              ]);
            }),
        ]),
        const SizedBox(height: 10),
        Text('$weekDays gün • ${(weekSec / 60).round()} dk. Hedef: haftada en az 4 gün mini devre.',
            style: TextStyle(color: p.muted, fontSize: 12)),
      ]),
    );
  }
}

class _ExerciseGrid extends StatelessWidget {
  const _ExerciseGrid();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 520 ? 3 : 2;
      const gap = 10.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final e in exercises) SizedBox(width: w, child: _ExerciseCard(e: e)),
      ]);
    });
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.e});
  final Exercise e;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: p.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showExercise(context, e),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [_fire.withValues(alpha: .35), _pink.withValues(alpha: .25)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(e.icon, color: Colors.white, size: 22),
            ),
            const SizedBox(height: 10),
            Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(e.target, style: const TextStyle(color: _fire, fontWeight: FontWeight.w800, fontSize: 12.5)),
            const SizedBox(height: 2),
            Text(e.works, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}

void _showExercise(BuildContext context, Exercise e) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) {
        final p = Palette.of(c);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(e.icon, color: _fire, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text(e.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
                Tag(e.target, color: _fire),
              ]),
              const SizedBox(height: 10),
              Text(e.tip, style: const TextStyle(fontSize: 14.5, height: 1.45)),
              const SizedBox(height: 6),
              Text('Çalışan bölge: ${e.works}', style: TextStyle(color: p.muted)),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _fire, foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(c);
                  openWorkout(context, Routine('tek', e.name, '', [e.id], rest: 0));
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Sadece bunu yap'),
              ),
            ])),
          ),
        );
      },
    );

// ---------------------------------------------------------------------------
// Antrenman oynatıcı
// ---------------------------------------------------------------------------

class _Step {
  _Step(this.ex, this.seconds, {this.rest = false, this.round = 1, this.prep = false});
  final Exercise? ex;
  final int seconds;
  final bool rest, prep;
  final int round;
}

void openWorkout(BuildContext context, Routine r) {
  final s = AppScope.read(context);
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AppScope(state: s, child: _Workout(r: r))));
}

class _Workout extends StatefulWidget {
  const _Workout({required this.r});
  final Routine r;

  @override
  State<_Workout> createState() => _WorkoutState();
}

class _WorkoutState extends State<_Workout> {
  late final List<_Step> steps;
  int i = 0, left = 0, elapsed = 0, workDone = 0;
  bool paused = false, finished = false, saved = false;
  Timer? timer;

  int get works => steps.where((x) => x.ex != null && !x.rest).length;

  @override
  void initState() {
    super.initState();
    final r = widget.r;
    steps = [_Step(null, 5, prep: true)];
    for (var round = 1; round <= r.rounds; round++) {
      for (var k = 0; k < r.ids.length; k++) {
        final e = exerciseById(r.ids[k]);
        steps.add(_Step(e, e.seconds ?? 0, round: round));
        final last = round == r.rounds && k == r.ids.length - 1;
        if (!last && r.rest > 0) steps.add(_Step(exerciseById(r.ids[(k + 1) % r.ids.length]), r.rest, rest: true, round: round));
      }
    }
    left = steps.first.seconds;
    timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  _Step get cur => steps[i];
  bool get timed => cur.prep || cur.rest || (cur.ex?.seconds != null);

  void _tick() {
    if (paused || finished || !mounted) return;
    setState(() {
      elapsed++;
      if (timed) {
        left--;
        if (left <= 3 && left > 0) HapticFeedback.selectionClick();
        if (left <= 0) _next();
      } else {
        left++; // tekrarlı harekette geçen süre
      }
    });
  }

  void _next() {
    if (cur.ex != null && !cur.rest && !cur.prep) workDone++;
    HapticFeedback.mediumImpact();
    if (i >= steps.length - 1) {
      _finish();
      return;
    }
    i++;
    left = timed ? cur.seconds : 0;
  }

  void _back() {
    if (i <= 1) return;
    setState(() {
      i--;
      while (i > 0 && steps[i].rest) {
        i--;
      }
      if (workDone > 0) workDone--;
      left = timed ? cur.seconds : 0;
    });
  }

  void _finish() {
    finished = true;
    timer?.cancel();
    _save();
  }

  void _save() {
    if (saved || workDone == 0) return;
    saved = true;
    AppScope.read(context).addSportLog(SportLog(id: newId(), date: DateTime.now(), routine: widget.r.id, seconds: elapsed, steps: workDone, total: works));
  }

  Future<bool> _confirmExit() async {
    if (finished || workDone == 0) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bitirelim mi?'),
        content: Text('$workDone / $works hareket yaptın.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'cont'), child: const Text('Devam et')),
          TextButton(onPressed: () => Navigator.pop(c, 'quit'), child: const Text('Kaydetmeden çık')),
          FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Kaydet ve çık')),
        ],
      ),
    );
    if (r == 'save') _save();
    return r == 'save' || r == 'quit';
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (finished) return _done(context);
    final st = cur;
    final color = st.prep ? p.info : (st.rest ? p.success : _fire);
    final title = st.prep ? 'Hazırlan' : (st.rest ? 'Dinlen' : st.ex!.name);
    final frac = timed && st.seconds > 0 ? left / st.seconds : 1.0;
    final nextWork = steps.skip(i + 1).where((x) => !x.rest).firstOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: Color.lerp(p.bg, color, .10),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(children: [
              Row(children: [
                IconButton(
                  onPressed: () async {
                    if (await _confirmExit() && context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
                Expanded(
                  child: Text('${widget.r.name}${widget.r.rounds > 1 ? ' • Tur ${st.round}/${widget.r.rounds}' : ''}',
                      textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                Text(fmtClock(elapsed), style: TextStyle(color: p.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 8),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: workDone / works, minHeight: 6, color: _fire, backgroundColor: p.text.withValues(alpha: .08)),
              ),
              const Spacer(),
              Text(st.rest ? 'SIRADAKİ: ${st.ex!.name.toUpperCase()}' : (st.prep ? 'İLK HAREKET: ${steps[1].ex!.name.toUpperCase()}' : st.ex!.works.toUpperCase()),
                  textAlign: TextAlign.center, style: TextStyle(color: color, fontWeight: FontWeight.w900, letterSpacing: 1.2, fontSize: 12)),
              const SizedBox(height: 6),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
              const SizedBox(height: 22),
              SizedBox(
                width: 240,
                height: 240,
                child: Stack(alignment: Alignment.center, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: frac),
                    duration: const Duration(milliseconds: 900),
                    builder: (_, v, _) => CustomPaint(size: const Size(240, 240), painter: _Ring(v, color, p.text.withValues(alpha: .08))),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                      timed ? '$left' : '${st.ex!.reps}',
                      style: TextStyle(fontSize: 76, fontWeight: FontWeight.w900, color: color, height: 1, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                    Text(timed ? 'saniye' : 'tekrar${st.ex!.perSide ? ' / taraf' : ''} • ${fmtClock(left)}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
              const SizedBox(height: 18),
              if (st.ex != null && !st.rest)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(st.ex!.tip, textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.4)),
                ),
              const Spacer(),
              if (nextWork?.ex != null && !st.rest)
                Text('Sonra: ${nextWork!.ex!.name} • ${nextWork.ex!.target}', style: TextStyle(color: p.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              Row(children: [
                _CircleBtn(icon: Icons.skip_previous_rounded, onTap: i > 1 ? _back : null),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 60,
                    child: timed
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                            onPressed: () => setState(() => paused = !paused),
                            icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 28),
                            label: Text(paused ? 'Devam' : 'Duraklat', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                          )
                        : FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                            onPressed: () => setState(_next),
                            icon: const Icon(Icons.check_rounded, size: 28),
                            label: const Text('Bitti', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                _CircleBtn(icon: Icons.skip_next_rounded, onTap: () => setState(_next)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _done(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            const Text('🔥', style: TextStyle(fontSize: 72)),
            const SizedBox(height: 8),
            const Text('Bitti!', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('${fmtClock(elapsed)} • $workDone hareket', style: TextStyle(color: p.muted, fontSize: 16)),
            const SizedBox(height: 18),
            Text('Kayda geçti. Yanların diyetle erir; bu devre altındaki kası sıkılaştırır.',
                textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.4)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _fire, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(context),
                child: const Text('Tamam', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

String fmtClock(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.card,
      shape: CircleBorder(side: BorderSide(color: p.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 56, height: 56, child: Icon(icon, color: onTap == null ? p.faint : p.text)),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.color, this.bg);
  final double v;
  final Color color, bg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 10;
    final base = Paint()
      ..color = bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    canvas.drawCircle(c, r, base);
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * v.clamp(0.0, 1.0), false, arc);
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------------------
// Vücut verileri
// ---------------------------------------------------------------------------

class _BodyPanel extends StatelessWidget {
  const _BodyPanel();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = s.bodyLogs;
    final buttons = Row(children: [
      Expanded(
        child: FilledButton.tonalIcon(
          onPressed: () => _addBody(context),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Ölçüm ekle'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => _importBody(context),
          icon: const Icon(Icons.upload_rounded, size: 18),
          label: const Text('Toplu yükle'),
        ),
      ),
    ]);
    if (b.isEmpty) {
      return Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            for (final (icon, label) in [(Icons.monitor_weight_rounded, 'Kilo'), (Icons.straighten_rounded, 'Bel'), (Icons.water_drop_rounded, 'Yağ %')])
              Expanded(
                child: Column(children: [
                  Icon(icon, color: p.faint, size: 26),
                  const SizedBox(height: 4),
                  Text(label, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12)),
                  Text('—', style: TextStyle(color: p.faint, fontSize: 20, fontWeight: FontWeight.w900)),
                ]),
              ),
          ]),
          const SizedBox(height: 12),
          Text('Verilerini yükleyince grafik burada çıkar. Tek tek ekleyebilir ya da listeyi toplu yapıştırabilirsin.',
              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
          const SizedBox(height: 12),
          buttons,
        ]),
      );
    }
    final last = b.last, first = b.first;
    Widget tile(String label, double? v, double? v0, String unit, IconData icon, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.withValues(alpha: .08), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: .25))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 15, color: c),
                const SizedBox(width: 4),
                Text(label, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 4),
              Text(v == null ? '—' : '${_n(v)} $unit', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              if (v != null && v0 != null && b.length > 1)
                Text('${v - v0 <= 0 ? '' : '+'}${_n(v - v0)} $unit', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: v - v0 <= 0 ? p.success : p.danger)),
            ]),
          ),
        );
    final kg = [for (final x in b) if (x.kg != null) x];
    final ws = [for (final x in b) if (x.waist != null) x];
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          tile('Kilo', last.kg, first.kg, 'kg', Icons.monitor_weight_rounded, _fire),
          const SizedBox(width: 8),
          tile('Bel', last.waist, first.waist, 'cm', Icons.straighten_rounded, _pink),
          const SizedBox(width: 8),
          tile('Yağ', last.fat, first.fat, '%', Icons.water_drop_rounded, p.info),
        ]),
        if (kg.length > 1) ...[
          const SizedBox(height: 14),
          Text('Kilo', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12)),
          _Spark(values: [for (final x in kg) x.kg!], labels: [for (final x in kg) fmtDateShort(x.date)], color: _fire),
        ],
        if (ws.length > 1) ...[
          const SizedBox(height: 10),
          Text('Bel', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12)),
          _Spark(values: [for (final x in ws) x.waist!], labels: [for (final x in ws) fmtDateShort(x.date)], color: _pink),
        ],
        const SizedBox(height: 10),
        for (final x in b.reversed.take(5))
          Row(children: [
            SizedBox(width: 70, child: Text(fmtDateShort(x.date), style: TextStyle(color: p.muted, fontSize: 12.5))),
            Expanded(
              child: Text([if (x.kg != null) '${_n(x.kg!)} kg', if (x.waist != null) 'bel ${_n(x.waist!)}', if (x.fat != null) 'yağ %${_n(x.fat!)}'].join(' • '),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => s.removeBodyLog(x.id),
              icon: Icon(Icons.close_rounded, size: 16, color: p.faint),
            ),
          ]),
        const SizedBox(height: 6),
        buttons,
      ]),
    );
  }
}

String _n(double v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1).replaceAll('.', ',');
}

class _Spark extends StatelessWidget {
  const _Spark({required this.values, required this.labels, required this.color});
  final List<double> values;
  final List<String> labels;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(children: [
      SizedBox(height: 80, child: CustomPaint(size: Size.infinite, painter: _SparkPainter(values, color, p.text.withValues(alpha: .08)))),
      Row(children: [
        Text(labels.first, style: TextStyle(color: p.faint, fontSize: 10.5)),
        const Spacer(),
        Text(labels.last, style: TextStyle(color: p.faint, fontSize: 10.5)),
      ]),
    ]);
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color, this.grid);
  final List<double> v;
  final Color color, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = v.reduce(math.min), hi = v.reduce(math.max);
    final span = (hi - lo).abs() < 0.5 ? 1.0 : hi - lo;
    Offset pt(int i) => Offset(
          v.length == 1 ? size.width / 2 : i * size.width / (v.length - 1),
          8 + (1 - (v[i] - lo) / span) * (size.height - 16),
        );
    final gp = Paint()..color = grid;
    for (var k = 0; k < 3; k++) {
      final y = 8 + k * (size.height - 16) / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gp);
    }
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    final area = Path.from(path)
      ..lineTo(pt(v.length - 1).dx, size.height)
      ..lineTo(pt(0).dx, size.height)
      ..close();
    canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .3), color.withValues(alpha: 0)]).createShader(Offset.zero & size));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round);
    for (var i = 0; i < v.length; i++) {
      canvas.drawCircle(pt(i), 3.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.v != v;
}

Future<void> _addBody(BuildContext context) async {
  final s = AppScope.read(context);
  final kg = TextEditingController(), w = TextEditingController(), f = TextEditingController();
  double? n(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Bugünkü ölçüm'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: kg, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Kilo (kg)')),
        TextField(controller: w, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Bel (cm, göbek hizası)')),
        TextField(controller: f, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Yağ oranı (%) — isteğe bağlı')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
      ],
    ),
  );
  if (ok != true) return;
  if (n(kg) == null && n(w) == null && n(f) == null) return;
  s.addBodyLog(BodyLog(id: newId(), date: today(), kg: n(kg), waist: n(w), fat: n(f)));
}

Future<void> _importBody(BuildContext context) async {
  final s = AppScope.read(context);
  final ctrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Verileri toplu yükle'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Her satıra: tarih  kilo  bel  yağ%\nÖrn: 01.12.2026 72,4 84 18', style: TextStyle(fontSize: 13, height: 1.4)),
        const SizedBox(height: 8),
        TextField(controller: ctrl, maxLines: 8, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '01.12.2026 72,4 84\n08.12.2026 71,9 83')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yükle')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final rows = parseBodyLines(ctrl.text);
  for (final r in rows) {
    s.addBodyLog(BodyLog(id: newId(), date: r.date, kg: r.kg, waist: r.waist, fat: r.fat));
  }
  toast(context, rows.isEmpty ? 'Satır okunamadı. Örnek: 01.12.2026 72,4 84' : '${rows.length} ölçüm yüklendi');
}

class _TruthCard extends StatelessWidget {
  const _TruthCard();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.lightbulb_rounded, color: p.accent, size: 20),
          const SizedBox(width: 6),
          const Text('Yanlar nasıl erir?', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
        const SizedBox(height: 8),
        Text(
          '• Bölgesel yağ yakımı yok: plank yanlardaki yağı doğrudan eritmez, altındaki kası sıkılaştırır ve duruşu düzeltir.\n'
          '• Yağı kalori açığı eritir: diyet + uyku + gün içi hareket (yürüyüş, merdiven).\n'
          '• Kısa ama düzenli > uzun ama arada bir: haftada 4 gün mini devre yeter.\n'
          '• Bel ölçüsünü haftada bir, aynı saatte al; kilo günden güne oynar, bel daha dürüst.',
          style: TextStyle(color: p.muted, fontSize: 13, height: 1.5),
        ),
      ]),
    );
  }
}
