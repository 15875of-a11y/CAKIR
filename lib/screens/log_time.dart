import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../sw_split.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'day_journal.dart' show logTimeline;

/// Bir kaydın (kronometreden birlikte kaydedilen bölümleriyle) oturumu: kayıtlar ve başlangıç–bitiş.
({List<StudyLog> logs, DateTime start, DateTime end}) logSession(AppState s, StudyLog log) {
  final all = [...s.logs]..sort((a, b) => a.date.compareTo(b.date));
  final i = all.indexWhere((l) => l.id == log.id);
  if (i < 0) return (logs: [log], start: log.date.subtract(Duration(minutes: log.minutes)), end: log.date);
  // Birlikte kaydedilenler: kayıt anları arasında 2 saniyeden az fark (logTimeline ile aynı kural).
  var a = i, b = i;
  while (a > 0 && all[a].date.difference(all[a - 1].date).inMilliseconds.abs() < 2000) {
    a--;
  }
  while (b + 1 < all.length && all[b + 1].date.difference(all[b].date).inMilliseconds.abs() < 2000) {
    b++;
  }
  final batch = all.sublist(a, b + 1);
  final tl = logTimeline(batch);
  return (logs: batch, start: tl.first.$2, end: tl.last.$3);
}

/// Kaydın başı önceki güne mi taşıyor (dün başlayıp gece yarısını geçmiş)?
bool logCrossesMidnight(DateTime start, DateTime end) => !sameDay(start, end.subtract(const Duration(milliseconds: 1)));

/// Kaydın gününü / saatini düzelt; gece yarısını geçen oturumu günlere böl.
Future<void> showLogTimeSheet(BuildContext context, StudyLog log) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: _LogTimeSheet(log: log)),
    );

class _LogTimeSheet extends StatefulWidget {
  const _LogTimeSheet({required this.log});
  final StudyLog log;

  @override
  State<_LogTimeSheet> createState() => _LogTimeSheetState();
}

class _LogTimeSheetState extends State<_LogTimeSheet> {
  late AppState s;
  late List<StudyLog> batch;
  late DateTime start0, end0;
  Duration shift = Duration.zero;
  SwDayMode mode = SwDayMode.split;

  static const _dative = ['Pazartesi\'ye', 'Salı\'ya', 'Çarşamba\'ya', 'Perşembe\'ye', 'Cuma\'ya', 'Cumartesi\'ye', 'Pazar\'a'];

  @override
  void initState() {
    super.initState();
    s = AppScope.read(context);
    final x = logSession(s, widget.log);
    batch = x.logs;
    start0 = x.start;
    end0 = x.end;
  }

  DateTime get start => start0.add(shift);
  DateTime get end => end0.add(shift);
  List<(DateTime, DateTime)> get runs => [(start, end)];
  bool get crosses => logCrossesMidnight(start, end);
  List<SwPiece> get pieces => splitSession(runs, [for (final l in batch) l.minutes], mode: mode);
  bool get changed => shift != Duration.zero || crosses;

  String _hm(DateTime d) => fmtHm(d.hour * 60 + d.minute);

  Future<void> _changeStart() async {
    final d = await showDatePicker(
      context: context,
      initialDate: dayOf(start).isAfter(today()) ? today() : dayOf(start),
      firstDate: addDays(today(), -365),
      lastDate: today(),
      helpText: 'Hangi gün başladın?',
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: start.hour, minute: start.minute),
      helpText: 'Saat kaçta başladın?',
    );
    if (t == null || !mounted) return;
    var delta = DateTime(d.year, d.month, d.day, t.hour, t.minute).difference(start0);
    final now = DateTime.now();
    if (end0.add(delta).isAfter(now)) {
      delta -= end0.add(delta).difference(now);
      toast(context, 'Bitiş şu andan sonra olamaz: başlangıç ${_hm(start0.add(delta))} yapıldı.');
    }
    setState(() => shift = delta);
  }

  void _save() {
    final pcs = pieces;
    final fresh = <StudyLog>[
      for (final pc in pcs)
        () {
          final o = batch[pc.seg];
          return StudyLog(
            id: newId(),
            date: pc.end,
            topicId: o.topicId,
            subjectId: o.subjectId,
            minutes: pc.minutes,
            questions: pc.main ? o.questions : 0,
            correct: pc.main ? o.correct : 0,
            wrong: pc.main ? o.wrong : 0,
            kind: o.kind,
            kazanim: o.kazanim,
            mood: o.mood,
            rating: o.rating,
            note: o.note,
            place: o.place,
          );
        }(),
    ];
    s.replaceLogs([for (final l in batch) l.id], fresh);
    Navigator.pop(context);
    final per = minutesPerDay(pcs);
    toast(context, 'Düzeltildi: ${per.map((x) => '${dayWord(x.$1)} ${fmtMinutes(x.$2)}').join(' + ')}');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const amber = Color(0xFFF59E0B);
    final b = start, e = end;
    final eDay = dayOf(e.subtract(const Duration(milliseconds: 1)));
    final cross = crosses;
    final per = minutesPerDay(pieces);
    final total = batch.fold<int>(0, (a, l) => a + l.minutes);
    final names = <String>{
      for (final l in batch)
        s.curriculum.topicById[l.topicId]?.name ?? s.curriculum.subjectById[l.subjectId]?.fullName ?? 'Serbest çalışma',
    };
    final span = sameDay(b, eDay) ? '${dayWord(b)} • ${_hm(b)}–${_hm(e)}' : '${dayWord(b)} ${_hm(b)} → ${dayWord(eDay)} ${_hm(e)}';
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Kaydın günü ve saati', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        const SizedBox(height: 4),
        Text(
          '${names.join(', ')} • ${fmtMinutes(total)}${batch.length > 1 ? ' • ${batch.length} bölüm (birlikte kaydedilmiş, birlikte taşınır)' : ''}',
          style: TextStyle(color: p.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: (cross ? amber : p.info).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: (cross ? amber : p.info).withValues(alpha: .35)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(cross ? Icons.nights_stay_rounded : Icons.schedule_rounded, size: 18, color: cross ? amber : p.info),
              const SizedBox(width: 8),
              Expanded(child: Text(span, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
            ]),
            if (cross) ...[
              const SizedBox(height: 8),
              Text('Gece yarısını geçiyor. Hangi güne yazılsın?', style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (m, t) in [
                  (SwDayMode.split, 'Gece yarısından böl'),
                  (SwDayMode.start, 'Hepsi ${_dative[b.weekday - 1]}'),
                  (SwDayMode.end, 'Hepsi ${_dative[eDay.weekday - 1]}'),
                ])
                  ChoiceChip(label: Text(t, style: const TextStyle(fontSize: 12.5)), selected: mode == m, onSelected: (_) => setState(() => mode = m)),
              ]),
            ],
            const SizedBox(height: 6),
            Text(
              [
                per.map((x) => '${dayWord(x.$1)}: ${fmtMinutes(x.$2)}').join(' • '),
                if (cross && mode == SwDayMode.split) 'Her gün kendi saatlerini alır. Soru sayıları bölümün çoğunun geçtiği güne yazılır.',
                if (cross && mode == SwDayMode.start) 'Gece yarısından sonraki kısım 23:59\'da biter gibi yazılır.',
                if (cross && mode == SwDayMode.end) 'Gece yarısından önceki kısım 00:00\'da biter gibi yazılır.',
              ].join('\n'),
              style: TextStyle(fontSize: 12, color: p.muted, height: 1.35),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _changeStart,
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            label: const Text('Başka güne / saate taşı'),
          ),
        ),
        Text(
          'Kayıtlarda yalnız süre ve bitiş anı var; aradaki molaları bilmediğim için oturum kesintisiz sayıldı.',
          style: TextStyle(fontSize: 11, color: p.faint),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç'))),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: changed ? _save : null,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Kaydet'),
            ),
          ),
        ]),
      ])),
    );
  }
}
