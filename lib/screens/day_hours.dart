import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dictation.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'outlook.dart' show HoursOutlookPanel, BudgetTable;
import 'today_log.dart';
import 'log_edit.dart' show editLaterAction;

const _warn = Color(0xFFF59E0B);

/// Günün saat durumu: kaç dakika çalışıldı, min/hedef/max'a göre ne diyor.
({String text, Color Function(Palette) color}) hoursStatus(int done, ({int min, int target, int max}) h) {
  if (done >= h.max) {
    return (text: 'Maksimuma ulaştın. Yeter; dinlenmek de çalışmanın parçası.', color: (p) => p.danger);
  }
  if (done >= h.target) {
    return (text: 'Hedef tamam 🎉 İstersen ${fmtMinutes(h.max - done)} daha (max).', color: (p) => p.success);
  }
  if (done >= h.min) {
    return (text: 'Minimum tamam. Hedefe ${fmtMinutes(h.target - done)} kaldı.', color: (p) => p.info);
  }
  if (done == 0) return (text: 'Henüz başlamadın. Minimum ${fmtMinutes(h.min)}.', color: (p) => p.muted);
  return (text: 'Minimuma ${fmtMinutes(h.min - done)} kaldı.', color: (_) => _warn);
}

/// Saat çubuğu: dolu kısım çalışılan, açık kısım planlanan; çizgiler min / hedef / max.
class HourTargetBar extends StatelessWidget {
  const HourTargetBar({super.key, required this.done, required this.planned, required this.h, this.height = 12});
  final int done, planned;
  final ({int min, int target, int max}) h;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final full = [h.max, done, planned, 1].reduce((a, b) => a > b ? a : b).toDouble();
    final c = done >= h.max
        ? p.danger
        : done >= h.target
        ? p.success
        : done >= h.min
        ? p.accent
        : _warn;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double x(int v) => (v / full).clamp(0, 1) * w;
        Widget mark(int v, double thick, Color col) => Positioned(
          left: (x(v) - thick / 2).clamp(0, w - thick),
          top: -3,
          bottom: -3,
          child: Container(
            width: thick,
            decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)),
          ),
        );
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(height)),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: x(planned),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: x(done)),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: v,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(height)),
                  ),
                ),
              ),
              if (h.min > 0 && h.min < h.target) mark(h.min, 2, p.faint),
              mark(h.target, 3, p.text),
              if (h.max > h.target) mark(h.max, 2, p.danger.withValues(alpha: 0.7)),
            ],
          ),
        );
      },
    );
  }
}

/// "Bugünün saati": hedef çubuğu + kendi seçtiğin çalışmalar + sesle/elle ekleme.
/// Herhangi bir gün için çalışır (Ajanda'da da kullanılır).
class DayHoursCard extends StatefulWidget {
  const DayHoursCard({super.key, required this.day, this.compact = false});
  final DateTime day;

  /// Yan panel için: butonlar ve plan dışı satırı yok.
  final bool compact;

  @override
  State<DayHoursCard> createState() => _DayHoursCardState();
}

class _DayHoursCardState extends State<DayHoursCard> {
  Timer? ticker;

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  void _tick(bool on) {
    if (on && ticker == null) {
      ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!on && ticker != null) {
      ticker!.cancel();
      ticker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final day = dayOf(widget.day);
    final t0 = today();
    final isToday = sameDay(day, t0);
    final future = day.isAfter(t0);
    final h = s.hourTargets;
    final picks = s.picksOn(day);
    final st = s.pickStats(day);
    final running = picks.where((x) => x.running).toList();
    _tick(running.isNotEmpty);
    final liveMin = s.liveMinutes(day);
    final done = st.studied + liveMin;
    final status = hoursStatus(done, h);
    final free = h.target - st.planned;

    String planLine() {
      if (picks.isEmpty) return '';
      if (st.planned > h.max) return 'Planladığın ${fmtMinutes(st.planned)}: max\'ı ${fmtMinutes(st.planned - h.max)} aşıyor, birini başka güne taşı.';
      if (free > 0) return 'Planladığın ${fmtMinutes(st.planned)} • ${fmtMinutes(free)} boş';
      if (free == 0) return 'Planladığın ${fmtMinutes(st.planned)} • hedefe tam oturdu';
      return 'Planladığın ${fmtMinutes(st.planned)} • hedefin ${fmtMinutes(-free)} üstünde';
    }

    return Panel(
      padding: EdgeInsets.fromLTRB(16, 14, 12, widget.compact ? 10 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: future ? fmtMinutes(st.planned) : (done == 0 ? '0 dk' : fmtMinutes(done)),
                          style: TextStyle(
                            fontSize: widget.compact ? 20 : 24,
                            fontWeight: FontWeight.w800,
                            color: future ? p.accent : status.color(p),
                          ),
                        ),
                        TextSpan(
                          text: future ? '  planlı / hedef ${fmtMinutes(h.target)}' : '  / ${fmtMinutes(h.target)}',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => showHourTargetsSheet(context),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Hedef'),
              ),
            ],
          ),
          if (!future) ...[
            const SizedBox(height: 2),
            Text(
              status.text,
              style: TextStyle(color: status.color(p), fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: HourTargetBar(done: future ? 0 : done, planned: st.planned, h: h),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              children: [
                Text('min ${fmtMinutes(h.min)}', style: TextStyle(color: p.faint, fontSize: 11, fontWeight: FontWeight.w600)),
                const Spacer(),
                Text(
                  'hedef ${fmtMinutes(h.target)}',
                  style: TextStyle(color: p.text, fontSize: 11, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text('max ${fmtMinutes(h.max)}', style: TextStyle(color: p.faint, fontSize: 11, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (planLine().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              planLine(),
              style: TextStyle(
                color: st.planned > h.max ? p.danger : p.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (picks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, right: 4),
              child: Text(
                future
                    ? 'Bu güne bir şey seçmedin. İstersen şimdiden söyle: "cuma 2 saat organik kimya".'
                    : isToday
                    ? 'Mikrofona bas, bugün ne yapacağını anlat; ben maddelere ayırırım. Örn: "25 dakika geometri, '
                          'üçgenler konusunda hocanın videosunu izleyeceğim. Sonra 40 dakika paragraf, 30 soru çözeceğim."'
                    : 'Bu güne bir şey seçilmemişti.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
              ),
            )
          else
            for (final x in picks) _PickTile(pick: x, done: st.of(x), today: isToday),
          if (!widget.compact && (st.unplanned.minutes > 0 || st.unplanned.questions > 0))
            Padding(
              padding: const EdgeInsets.only(bottom: 8, right: 4),
              child: Row(
                children: [
                  Icon(Icons.add_circle_outline_rounded, size: 16, color: p.faint),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Plan dışı: ${[if (st.unplanned.minutes > 0) fmtMinutes(st.unplanned.minutes), if (st.unplanned.questions > 0) '${st.unplanned.questions} soru'].join(' • ')} (yine saatine sayıldı)',
                      style: TextStyle(color: p.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          if (!widget.compact && !future && picks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4, top: 4, bottom: 10),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                radius: 16,
                color: p.success.withValues(alpha: 0.08),
                borderColor: p.success.withValues(alpha: 0.35),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(isToday ? 'Neler yaptın?' : 'O gün neler yaptın?', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                          const SizedBox(height: 2),
                          Text(
                            '${picks.where((x) => s.pickDone(x, st)).length}/${picks.length} madde tamam • söyle, uyanlara tik atayım',
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => showDictationSheet(context, day: day, done: true),
                      icon: const Icon(Icons.mic_rounded, size: 18),
                      label: const Text('Söyle'),
                    ),
                  ],
                ),
              ),
            ),
          if (!widget.compact && !day.isBefore(t0))
            Padding(
              padding: const EdgeInsets.only(right: 4, top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => showDictationSheet(context, plan: true, day: day),
                      icon: const Icon(Icons.mic_rounded),
                      label: const Text('Sesle planla'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => showPickSheet(context, day: day),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Ekle'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({required this.pick, required this.done, required this.today});
  final StudyPick pick;
  final PickDone done;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final x = pick;
    final sb = s.pickSubject(x);
    final color = sb?.color ?? p.accent;
    final live = x.running ? DateTime.now().difference(x.runStart!) : Duration.zero;
    final mins = done.minutes + live.inMinutes;
    final finished = x.closed || (x.minutes > 0 && mins >= x.minutes);
    final sub = s.pickSubtitle(x);
    final parts = [
      if (sub.isNotEmpty) sub,
      '${fmtMinutes(mins)} / ${fmtMinutes(x.minutes)}',
      if (done.questions > 0) '${done.questions} soru',
      if (done.correct + done.wrong > 0) 'D ${done.correct} / Y ${done.wrong}',
    ];
    String clock(Duration d) =>
        '${d.inHours > 0 ? '${d.inHours}:' : ''}${(d.inMinutes % 60).toString().padLeft(d.inHours > 0 ? 2 : 1, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        radius: 16,
        color: x.running ? color.withValues(alpha: 0.10) : p.cardHi,
        borderColor: x.running ? color.withValues(alpha: 0.5) : null,
        onTap: () => showPickSheet(context, day: x.date, pick: x),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (dayOf(x.date).isAfter(dayOf(DateTime.now())))
                  Container(
                    width: 4,
                    height: 34,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                  )
                else
                  InkResponse(
                    radius: 22,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      final was = x.closed;
                      s.setPickDone(x, !was);
                      if (!was) toast(context, '✓ ${s.pickTitle(x)} yapıldı • kayda geçti');
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: x.closed ? p.success : Colors.transparent,
                          border: Border.all(color: x.closed ? p.success : color, width: 2.2),
                        ),
                        child: x.closed ? Icon(Icons.check_rounded, size: 18, color: p.bg) : null,
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.pickTitle(x),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          decoration: x.closed ? TextDecoration.lineThrough : null,
                          color: x.closed ? p.muted : p.text,
                        ),
                      ),
                      Text(
                        parts.join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                      if (x.detail.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            '${activityOf(x.detail)?.icon ?? '📌'} ${x.detail}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: x.closed ? p.faint : p.text.withValues(alpha: 0.85),
                              fontSize: 12.5,
                              height: 1.3,
                              decoration: x.closed ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (x.running) ...[
                  Text(
                    clock(live),
                    style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  IconButton(
                    tooltip: 'Durdur ve kaydet',
                    icon: Icon(Icons.stop_circle_rounded, color: p.danger, size: 30),
                    onPressed: () => stopPickAndLog(context, x),
                  ),
                ] else if (finished)
                  const SizedBox(width: 8)
                else if (today)
                  IconButton(
                    tooltip: 'Kronometreyi başlat',
                    icon: Icon(Icons.play_circle_fill_rounded, color: color, size: 30),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      s.startPick(x);
                    },
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 14, right: 6),
              child: Bar(
                value: x.minutes == 0 ? 0 : mins / x.minutes,
                color: finished ? p.success : color,
                height: 5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kronometreyi durdurur, kayıt ekranını süreyle açar. Ekran kapatılırsa süre yine yazılır.
Future<void> stopPickAndLog(BuildContext context, StudyPick x) async {
  final s = AppScope.read(context);
  HapticFeedback.mediumImpact();
  final mins = s.stopPick(x);
  if (mins < 1) {
    toast(context, '1 dakikadan kısa sürdü, kaydetmedim');
    return;
  }
  final saved = await showFreeLogSheet(
    context,
    day: today(),
    subjectId: s.pickSubject(x)?.id,
    topicId: x.topicId,
    minutes: mins,
    title: '${fmtMinutes(mins)} çalıştın 👏',
  );
  if (saved != true) {
    final log = StudyLog(id: newId(), date: DateTime.now(), topicId: x.topicId, subjectId: s.pickSubject(x)?.id, minutes: mins);
    s.addLog(log);
    if (context.mounted) toast(context, '${fmtMinutes(mins)} kaydedildi', action: 'Düzenle', onAction: editLaterAction(context, [log]));
  }
}

// ---------------------------------------------------------------------------
// Seçim ekle / düzenle
// ---------------------------------------------------------------------------

/// Bir güne çalışma seçer ya da var olanı düzenler. [edit]: dikte önizlemesindeki planı düzeltir.
Future<void> showPickSheet(BuildContext context, {required DateTime day, StudyPick? pick, DictEntry? edit}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AppScope(
        state: AppScope.read(context),
        child: _PickSheet(day: day, pick: pick, edit: edit),
      ),
    );

class _PickSheet extends StatefulWidget {
  const _PickSheet({required this.day, this.pick, this.edit});
  final DateTime day;
  final StudyPick? pick;
  final DictEntry? edit;

  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  late final x = widget.pick;
  late final e = widget.edit;
  late String? subjectId = x?.subjectId ?? e?.subjectId;
  late String? topicId = x?.topicId ?? e?.topicId;
  late int minutes = x?.minutes ?? (e != null && e!.minutes > 0 ? e!.minutes : 60);
  late DateTime day = dayOf(x?.date ?? e?.day ?? widget.day);
  late final note = TextEditingController(text: x?.note ?? e?.note ?? '');
  late final detail = TextEditingController(text: x?.detail ?? e?.detail ?? '');

  @override
  void dispose() {
    note.dispose();
    detail.dispose();
    super.dispose();
  }

  void _save(AppState s) {
    if (e != null) {
      e!
        ..subjectId = subjectId
        ..topicId = topicId
        ..minutes = minutes
        ..minutesGiven = true
        ..day = day
        ..note = note.text.trim()
        ..detail = detail.text.trim();
      Navigator.pop(context);
      return;
    }
    if (x != null) {
      x!
        ..subjectId = subjectId
        ..topicId = topicId
        ..minutes = minutes
        ..note = note.text.trim()
        ..detail = detail.text.trim();
      if (!sameDay(x!.date, day)) {
        s.movePick(x!, day);
      } else {
        s.updatePick(x!);
      }
      Navigator.pop(context);
      return;
    }
    s.addPick(
      StudyPick(
        id: newId(),
        date: day,
        subjectId: subjectId,
        topicId: topicId,
        minutes: minutes,
        note: note.text.trim(),
        detail: detail.text.trim(),
      ),
    );
    Navigator.pop(context);
    toast(context, '${relativeDay(day)}: ${fmtMinutes(minutes)} eklendi');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subjects = [for (final ex in s.curriculum.exams) ...s.visibleSubjects(ex)];
    final subject = subjectId == null ? null : s.curriculum.subjectById[subjectId];
    final topics = subject == null ? const <Topic>[] : subject.topics.toList();
    final t0 = today();
    final h = s.hourTargets;
    final dayPlanned = s.picksOn(day).where((o) => o.id != x?.id).fold<int>(0, (a, o) => a + o.minutes);
    final free = h.target - dayPlanned;

    Widget dayChip(DateTime d, String label) => ChoiceChip(
      label: Text(label),
      selected: sameDay(day, d),
      onSelected: (_) => setState(() => day = d),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                x != null ? 'Çalışmanı düzenle' : 'Ne çalışacaksın?',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Sen seç: ders, istersen konu ve ne kadar süre. O günün kayıtları bunu kendiliğinden doldurur.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  dayChip(t0, 'Bugün'),
                  dayChip(addDays(t0, 1), 'Yarın'),
                  for (var i = 2; i < 7; i++) dayChip(addDays(t0, i), trWeekdaysShort[addDays(t0, i).weekday - 1]),
                  ActionChip(
                    avatar: const Icon(Icons.event_rounded, size: 16),
                    label: Text(daysBetween(t0, day) >= 7 || day.isBefore(t0) ? fmtDateShort(day) : 'Tarih'),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: day,
                        firstDate: addDays(t0, -30),
                        lastDate: DateTime(2028, 12, 31),
                      );
                      if (d != null) setState(() => day = dayOf(d));
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: subjectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ders'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Serbest (hangi ders olursa)')),
                  for (final sb in subjects)
                    DropdownMenuItem<String?>(
                      value: sb.id,
                      child: Text(sb.fullName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() {
                  subjectId = v;
                  topicId = null;
                }),
              ),
              if (topics.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  key: ValueKey(subjectId),
                  initialValue: topicId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Konu (isteğe bağlı)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Dersin geneli / listede yok')),
                    for (final t in topics)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text('${t.code}  ${t.name}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => topicId = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: note,
                decoration: const InputDecoration(
                  labelText: 'Başlık / not (isteğe bağlı)',
                  hintText: 'ör. Türev, 345 Fasikül 3 s. 40-52',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detail,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Ne yapacaksın? (isteğe bağlı)',
                  hintText: 'ör. Üçgenler videosunu izle, 30 soru çöz',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text('Süre', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13)),
                  const Spacer(),
                  Text(
                    free > 0 ? 'Bu gün ${fmtMinutes(free)} boş' : 'Bu gün hedef dolu',
                    style: TextStyle(color: free > 0 ? p.muted : _warn, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in [30, 45, 60, 90, 120, 180])
                    ChoiceChip(
                      label: Text(fmtMinutes(m)),
                      selected: minutes == m,
                      onSelected: (_) => setState(() => minutes = m),
                    ),
                  if (free > 0 && ![30, 45, 60, 90, 120, 180].contains(free) && free <= 360)
                    ChoiceChip(
                      label: Text('Boşun hepsi (${fmtMinutes(free)})'),
                      selected: minutes == free,
                      onSelected: (_) => setState(() => minutes = free),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Stepper2(label: 'Dakika', value: minutes, step: 15, min: 15, max: 720, onChanged: (v) => setState(() => minutes = v)),
              if (x != null) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        await showFreeLogSheet(
                          context,
                          day: x!.date,
                          subjectId: s.pickSubject(x!)?.id,
                          topicId: x!.topicId,
                        );
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Yaptığını gir'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        s.setPickDone(x!, !x!.closed);
                        Navigator.pop(context);
                      },
                      icon: Icon(x!.closed ? Icons.undo_rounded : Icons.check_rounded, size: 18),
                      label: Text(x!.closed ? 'Tamamı geri al' : 'Tamam say'),
                    ),
                    if (!x!.date.isAfter(t0))
                      OutlinedButton.icon(
                        onPressed: () {
                          s.movePick(x!, addDays(t0, 1));
                          Navigator.pop(context);
                          toast(context, 'Yarına taşındı');
                        },
                        icon: const Icon(Icons.redo_rounded, size: 18),
                        label: const Text('Yarına taşı'),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: p.danger),
                      onPressed: () {
                        s.removePick(x!.id);
                        Navigator.pop(context);
                        toast(context, 'Silindi (kayıtların duruyor)');
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Sil'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _save(s),
                icon: const Icon(Icons.check_rounded),
                label: Text(x != null || e != null ? 'Tamam' : '${relativeDay(day) == fmtDayLong(day) ? fmtDateShort(day) : relativeDay(day)} için ekle'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Günlük saat hedefi
// ---------------------------------------------------------------------------

Future<void> showHourTargetsSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(state: AppScope.read(context), child: const _TargetsSheet()),
);

class _TargetsSheet extends StatefulWidget {
  const _TargetsSheet();

  @override
  State<_TargetsSheet> createState() => _TargetsSheetState();
}

class _TargetsSheetState extends State<_TargetsSheet> {
  late final st = AppScope.read(context).settings;
  late int mn = st.minMinutes, target = st.dailyMinutes, mx = st.maxMinutes, ms = st.maxSubjects.clamp(1, 2);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);

    Widget row(String label, String hint, int v, int lo, int hi, ValueChanged<int> on, Color c) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(hint, style: TextStyle(color: p.muted, fontSize: 12), overflow: TextOverflow.ellipsis),
              ),
              Text(fmtMinutes(v), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c)),
            ],
          ),
          Slider(
            value: v.clamp(lo, hi).toDouble(),
            min: lo.toDouble(),
            max: hi.toDouble(),
            divisions: ((hi - lo) / 15).round().clamp(1, 200),
            activeColor: c,
            onChanged: (x) => on((x / 15).round() * 15),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Günlük çalışma saatin', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Uygulama sana görev atmaz. Hedefin altına da inebilirsin: aşağıda inince ve çıkınca sıralamana ne olacağını görürsün.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 18),
              row('Minimum', 'altı "eksik gün"', mn, 0, 600, (v) => setState(() {
                mn = v;
                if (target < mn) target = mn;
                if (mx < target) mx = target;
              }), _warn),
              row('Hedef', 'ideal gün', target, 15, 720, (v) => setState(() {
                target = v;
                if (mn > target) mn = target;
                if (mx < target) mx = target;
              }), p.accent),
              row('Maksimum', 'fazlası verimsiz', mx, 60, 840, (v) => setState(() {
                mx = v;
                if (target > mx) target = mx;
                if (mn > target) mn = target;
              }), p.danger),
              const SizedBox(height: 4),
              HourTargetBar(done: 0, planned: target, h: (min: mn, target: target, max: mx)),
              const SizedBox(height: 14),
              HoursOutlookPanel(minutes: target),
              const SizedBox(height: 12),
              const BudgetTable(),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text('Günde en fazla ders', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  ),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [ButtonSegment(value: 1, label: Text('1 ders')), ButtonSegment(value: 2, label: Text('2 ders'))],
                    selected: {ms},
                    onSelectionChanged: (v) => setState(() => ms = v.first),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Aynı gün ${ms + 1}. derse geçersen uyarırım; yıldızların da buna bakar. TYT ve AYT aynı ders sayılır.',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  s.updateSettings((x) {
                    x
                      ..minMinutes = mn
                      ..dailyMinutes = target
                      ..maxMinutes = mx
                      ..maxSubjects = ms
                      ..planMode = 0;
                  });
                  Navigator.pop(context);
                  toast(context, 'Hedef: ${fmtMinutes(target)} (min ${fmtMinutes(mn)} • max ${fmtMinutes(mx)})');
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
