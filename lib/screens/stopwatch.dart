import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'today_log.dart' show showDictationSheet;

String fmtClockSec(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

/// Saniyede bir yenilenen saat metni.
class _Ticker extends StatefulWidget {
  const _Ticker({required this.builder});
  final Widget Function(BuildContext context, int seconds) builder;

  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  Timer? t;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && AppScope.read(context).swRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, AppScope.of(context).swSeconds);
}

/// Tablet sol menüsü: kronometre.
class StopwatchNav extends StatelessWidget {
  const StopwatchNav({super.key, required this.extended});
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final c = s.swRunning ? p.success : (s.swActive ? const Color(0xFFF59E0B) : p.muted);
    if (!extended) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showStopwatchSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              Icon(Icons.timer_rounded, color: c),
              _Ticker(builder: (_, sec) => Text(s.swActive ? fmtClockSec(sec) : 'Kronometre', style: TextStyle(fontSize: 10.5, color: c, fontWeight: FontWeight.w800))),
            ]),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.withValues(alpha: 0.4)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: () => showStopwatchSheet(context),
            child: Row(children: [
              Icon(Icons.timer_rounded, color: c, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: _Ticker(
                  builder: (_, sec) => Text(
                    fmtClockSec(sec),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: s.swActive ? p.text : p.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ]),
          ),
          if (s.swLaps.isNotEmpty)
            Text('${s.swLaps.length + 1}. bölüm', style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          _Controls(compact: true),
        ]),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final size = compact ? 20.0 : 28.0;
    return Row(mainAxisAlignment: compact ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
      IconButton(
        tooltip: s.swRunning ? 'Duraklat' : 'Başlat',
        onPressed: () {
          HapticFeedback.mediumImpact();
          s.swToggle();
        },
        icon: Icon(s.swRunning ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: size + 6, color: p.accent),
      ),
      IconButton(
        tooltip: 'Bölüm ayır',
        onPressed: s.swActive ? s.swLap : null,
        icon: Icon(Icons.flag_rounded, size: size),
      ),
      IconButton(
        tooltip: 'Bitir ve kaydet',
        onPressed: s.swActive ? () => showStopwatchSave(context) : null,
        icon: Icon(Icons.stop_circle_rounded, size: size, color: s.swActive ? p.danger : null),
      ),
    ]);
  }
}

/// Telefon / küçük menü: kronometre penceresi.
Future<void> showStopwatchSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      builder: (c) => AppScope(
        state: AppScope.read(context),
        child: Builder(builder: (c) {
          final s = AppScope.of(c);
          final p = Palette.of(c);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Kronometre', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                _Ticker(
                  builder: (_, sec) => Text(fmtClockSec(sec),
                      style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
                ),
                if (s.swLaps.isNotEmpty)
                  Text('${s.swLaps.length + 1}. bölüm • önceki bölümler: ${[for (var i = 0; i < s.swLaps.length; i++) fmtClockSec(s.swLaps[i] - (i == 0 ? 0 : s.swLaps[i - 1]))].join(', ')}',
                      style: TextStyle(color: p.muted, fontSize: 12.5)),
                Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
                  for (final d in [-5, -1, 1, 5])
                    ActionChip(label: Text('${d > 0 ? '+' : ''}$d dk'), onPressed: () => s.swAdjust(d * 60)),
                ]),
                const _Controls(),
                Text('Bayrak: bölüm ayır (ör. video bitti, soruya geçtim). Kırmızı: bitir ve kaydet.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
          );
        }),
      ),
    );

const _kinds = [('video', 'Konu videosu', Icons.smart_display_rounded), ('vsoru', 'Videodan soru', Icons.ondemand_video_rounded), ('kitap', 'Kendi kitabım / PDF', Icons.menu_book_rounded), ('', 'Diğer', Icons.more_horiz_rounded)];
const moods = ['😫', '😕', '😐', '🙂', '🔥'];
const ratings = ['Boşa geçti', 'İdare eder', 'İyi', 'Çok verimli'];

class _Seg {
  _Seg(this.minutes, this.kind);
  int minutes;
  String kind;
  final q = TextEditingController(), c = TextEditingController(), w = TextEditingController();
  int n(TextEditingController x) => int.tryParse(x.text.trim()) ?? 0;
}

Future<void> showStopwatchSave(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: const _SaveSheet()),
    );

class _SaveSheet extends StatefulWidget {
  const _SaveSheet();

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  late AppState s;
  final segs = <_Seg>[];
  String exam = 'tyt';
  Subject? subject;
  Topic? topic;
  String? kazanim;
  int? mood, rating;

  @override
  void initState() {
    super.initState();
    s = AppScope.read(context);
    if (s.swRunning) s.swToggle();
    final total = s.swSeconds;
    var prev = 0;
    final bounds = [...s.swLaps, total];
    for (var i = 0; i < bounds.length; i++) {
      final m = ((bounds[i] - prev) / 60).round();
      prev = bounds[i];
      segs.add(_Seg(m < 1 ? 1 : m, bounds.length > 1 && i == 0 ? 'video' : (bounds.length > 1 ? 'kitap' : 'kitap')));
    }
  }

  int get total => segs.fold(0, (a, x) => a + x.minutes);

  void _save() {
    if (topic == null && subject == null) {
      toast(context, 'Hangi ders/konu olduğunu seç.');
      return;
    }
    var q = 0;
    final now = DateTime.now();
    for (final x in segs) {
      final qq = x.kind == 'video' ? 0 : x.n(x.q);
      q += qq;
      s.addLog(StudyLog(
        id: newId(),
        date: now,
        topicId: topic?.id,
        subjectId: (topic?.subject ?? subject)!.id,
        minutes: x.minutes,
        questions: qq,
        correct: x.kind == 'video' ? 0 : x.n(x.c),
        wrong: x.kind == 'video' ? 0 : x.n(x.w),
        kind: x.kind,
        kazanim: kazanim,
        mood: mood,
        rating: rating,
      ));
    }
    if (topic != null && s.statusOf(topic!.id) == TopicStatus.none) s.setStatus(topic!.id, TopicStatus.studying);
    s.swReset();
    Navigator.pop(context);
    toast(context, 'Kaydedildi: ${fmtMinutes(total)}${q > 0 ? ' • $q soru' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final exams = [for (final e in s.curriculum.exams) if (!(s.settings.field == 'DİL' && e.id == 'ayt')) e];
    final et = exams.firstWhere((e) => e.id == exam, orElse: () => exams.first);
    final subjects = s.visibleSubjects(et);
    final kz = topic == null ? const <Kazanim>[] : [...topic!.outcomes, if (topic!.outcomes.isEmpty) ...topic!.unit.outcomes];
    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        );
    Widget numField(TextEditingController c, String hint) => SizedBox(
          width: 88,
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: InputDecoration(labelText: hint, isDense: true),
          ),
        );
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.92,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Çalışmayı kaydet • ${fmtMinutes(total)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                showDictationSheet(context, done: true);
              },
              icon: const Icon(Icons.mic_rounded, size: 18),
              label: const Text('Sesle anlat'),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            children: [
              label('Ders ve konu'),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [for (final e in exams) ButtonSegment(value: e.id, label: Text(e.id.toUpperCase()))],
                selected: {et.id},
                onSelectionChanged: (v) => setState(() {
                  exam = v.first;
                  subject = null;
                  topic = null;
                  kazanim = null;
                }),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final sb in subjects)
                  ChoiceChip(
                    label: Text(sb.name),
                    selected: subject == sb,
                    onSelected: (_) => setState(() {
                      subject = sb;
                      topic = null;
                      kazanim = null;
                    }),
                  ),
              ]),
              if (subject != null) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<Topic>(
                  isExpanded: true,
                  initialValue: topic,
                  decoration: const InputDecoration(labelText: 'Konu'),
                  items: [for (final t in subject!.topics) DropdownMenuItem(value: t, child: Text(t.name, overflow: TextOverflow.ellipsis))],
                  onChanged: (t) => setState(() {
                    topic = t;
                    kazanim = null;
                  }),
                ),
              ],
              if (kz.isNotEmpty) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: kazanim,
                  decoration: const InputDecoration(labelText: 'Kazanım (isteğe bağlı)'),
                  items: [for (final k in kz) DropdownMenuItem(value: k.code, child: Text('${k.code} ${k.text}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => kazanim = v),
                ),
              ],
              label('Bölümler'),
              for (var i = 0; i < segs.length; i++)
                Panel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Text('${i + 1}. bölüm', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(onPressed: () => setState(() => segs[i].minutes = (segs[i].minutes - 5).clamp(1, 600)), icon: const Icon(Icons.remove_rounded)),
                      Text(fmtMinutes(segs[i].minutes), style: const TextStyle(fontWeight: FontWeight.w800)),
                      IconButton(onPressed: () => setState(() => segs[i].minutes += 5), icon: const Icon(Icons.add_rounded)),
                      if (segs.length > 1)
                        IconButton(
                          tooltip: 'Önceki bölümle birleştir',
                          onPressed: () => setState(() {
                            final x = segs.removeAt(i);
                            segs[i == 0 ? 0 : i - 1].minutes += x.minutes;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                    ]),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (k, name, icon) in _kinds)
                        ChoiceChip(
                          avatar: Icon(icon, size: 16),
                          label: Text(name),
                          selected: segs[i].kind == k,
                          onSelected: (_) => setState(() => segs[i].kind = k),
                        ),
                    ]),
                    if (segs[i].kind != 'video') ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        numField(segs[i].q, 'Soru'),
                        const SizedBox(width: 8),
                        numField(segs[i].c, 'Doğru'),
                        const SizedBox(width: 8),
                        numField(segs[i].w, 'Yanlış'),
                      ]),
                    ],
                  ]),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    final last = segs.last;
                    if (last.minutes < 2) return;
                    final half = last.minutes ~/ 2;
                    last.minutes -= half;
                    segs.add(_Seg(half, 'kitap'));
                  }),
                  icon: const Icon(Icons.call_split_rounded, size: 18),
                  label: const Text('Son bölümü ikiye ayır'),
                ),
              ),
              label('Şu an nasıl hissediyorsun?'),
              Wrap(spacing: 8, children: [
                for (var i = 0; i < moods.length; i++)
                  ChoiceChip(label: Text(moods[i], style: const TextStyle(fontSize: 20)), selected: mood == i + 1, onSelected: (_) => setState(() => mood = i + 1)),
              ]),
              label('Bu süreyi iyi değerlendirdin mi?'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < ratings.length; i++)
                  ChoiceChip(label: Text(ratings[i]), selected: rating == i + 1, onSelected: (_) => setState(() => rating = i + 1)),
              ]),
              const SizedBox(height: 14),
              Text('Kaydedince süre ve sorular bugüne, konuya ve haftalık hedeflerine işlenir.', style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Row(children: [
              TextButton(
                onPressed: () {
                  s.swReset();
                  Navigator.pop(context);
                },
                child: Text('Sil', style: TextStyle(color: p.danger)),
              ),
              const Spacer(),
              FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: const Text('Kaydet')),
            ]),
          ),
        ),
      ]),
    );
  }
}
