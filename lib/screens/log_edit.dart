import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../sw_split.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/place_chips.dart';
import 'day_journal.dart' show logTimeline;
import 'log_time.dart' show logSession;
import 'stopwatch.dart' show swKinds;

/// Kaydın ekranda görünen başlangıç–bitişi (birlikte kaydedilen bölümler arka arkaya dizilir).
(DateTime, DateTime) logSpan(AppState s, StudyLog log) {
  for (final (l, a, b) in logTimeline(s.logsOn(dayOf(log.date)))) {
    if (l.id == log.id) return (a, b);
  }
  return (log.date.subtract(Duration(minutes: log.minutes)), log.date);
}

/// Kaydı düzenle: gün, başlangıç / bitiş saati, süre, ders, konu, ne yaptın, soru / doğru / yanlış, yer, not.
/// [state]: kayıt ekranı kapandıktan sonra açılıyorsa (bildirimdeki "Düzenle") uygulama durumu.
Future<void> showLogEditSheet(BuildContext context, StudyLog log, {AppState? state}) {
  final st = state ?? AppScope.read(context);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AppScope(state: st, child: _LogEditSheet(log: log)),
  );
}

/// Bir kaydetmede birden çok kayıt oluştuysa (bölümler, gece yarısında bölünen parçalar) hangisini düzenleyeceğini seç.
Future<void> showLogsToEdit(BuildContext context, List<StudyLog> logs, {AppState? state}) {
  final st = state ?? AppScope.read(context);
  final live = [for (final l in logs) ?st.logs.where((x) => x.id == l.id).firstOrNull];
  if (live.isEmpty) return Future.value();
  if (live.length == 1) return showLogEditSheet(context, live.first, state: st);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => AppScope(
      state: st,
      child: Builder(builder: (c) {
        final p = Palette.of(c);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Hangi kaydı düzenleyeceksin?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              for (final l in live)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_logName(st, l), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${dayWord(dayOf(l.date))} • ${_hm(logSpan(st, l).$1)}–${_hm(logSpan(st, l).$2)} • ${fmtMinutes(l.minutes)}'
                    '${l.questions > 0 ? ' • ${l.questions} soru' : ''}',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                  trailing: const Icon(Icons.edit_rounded),
                  onTap: () {
                    Navigator.pop(c);
                    showLogEditSheet(context, l, state: st);
                  },
                ),
            ])),
          ),
        );
      }),
    ),
  );
}

/// Kaydettikten sonra bildirimdeki "Düzenle": kayıt ekranı kapanmış olsa da açılabilsin diye
/// gezgini ve durumu önceden yakala.
VoidCallback editLaterAction(BuildContext context, List<StudyLog> logs) {
  final nav = Navigator.of(context);
  final st = AppScope.read(context);
  return () {
    final ctx = nav.overlay?.context;
    if (ctx != null) showLogsToEdit(ctx, logs, state: st);
  };
}

String _hm(DateTime d) => fmtHm(d.hour * 60 + d.minute);

String _logName(AppState s, StudyLog l) =>
    s.curriculum.topicById[l.topicId]?.name ?? s.curriculum.subjectById[l.subjectId]?.fullName ?? 'Serbest çalışma';

class _LogEditSheet extends StatefulWidget {
  const _LogEditSheet({required this.log});
  final StudyLog log;

  @override
  State<_LogEditSheet> createState() => _LogEditSheetState();
}

class _LogEditSheetState extends State<_LogEditSheet> {
  late AppState s;
  late StudyLog lg;
  late DateTime start0, end0;

  /// Başladığın gün, başlangıç (gece yarısından dakika), süre (dk).
  late DateTime day;
  late int startMin, m;
  late DateTime day0;
  late int startMin0, m0;

  String? subjectId, topicId;
  late String kind, place;
  final qC = TextEditingController(), cC = TextEditingController(), wC = TextEditingController(), mC = TextEditingController();
  final note = TextEditingController();
  bool finished = false;
  SwDayMode mode = SwDayMode.split;

  static const _dative = ['Pazartesi\'ye', 'Salı\'ya', 'Çarşamba\'ya', 'Perşembe\'ye', 'Cuma\'ya', 'Cumartesi\'ye', 'Pazar\'a'];

  @override
  void initState() {
    super.initState();
    s = AppScope.read(context);
    lg = widget.log;
    final span = logSpan(s, lg);
    start0 = span.$1;
    end0 = span.$2;
    day = day0 = dayOf(start0);
    startMin = startMin0 = start0.hour * 60 + start0.minute;
    m = m0 = math.max(0, lg.minutes);
    final t = s.curriculum.topicById[lg.topicId];
    subjectId = t?.unit.subject.id ?? lg.subjectId;
    topicId = t == null ? null : lg.topicId;
    kind = lg.kind;
    place = lg.place;
    qC.text = lg.questions > 0 ? '${lg.questions}' : '';
    cC.text = lg.correct > 0 ? '${lg.correct}' : '';
    wC.text = lg.wrong > 0 ? '${lg.wrong}' : '';
    mC.text = '$m';
    note.text = lg.note;
  }

  @override
  void dispose() {
    for (final c in [qC, cC, wC, mC, note]) {
      c.dispose();
    }
    super.dispose();
  }

  int _n(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;
  int get q => _n(qC);
  int get c => _n(cC);
  int get w => _n(wC);

  DateTime get start => DateTime(day.year, day.month, day.day, startMin ~/ 60, startMin % 60);
  DateTime get end => start.add(Duration(minutes: m));
  bool get timeChanged => !sameDay(day, day0) || startMin != startMin0 || m != m0;

  /// Kayıt, ekranda göründüğü günden başka bir güne yazılmış (eski: dün başlayıp bugüne yazılan).
  bool get misplaced => !sameDay(end0.subtract(const Duration(milliseconds: 1)), lg.date);
  bool get crosses => m > 0 && crossesMidnight([(start, end)]);

  String? get error {
    if (q == 0 && m == 0) return 'Süre ya da soru sayısı gir. Kaydı kaldırmak istiyorsan "Sil".';
    if (c + w > q) return 'Doğru + yanlış, soru sayısını geçemez.';
    if ((timeChanged || crosses) && end.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      return 'Bitiş saati şu andan sonra olamaz.';
    }
    return null;
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: day.isAfter(today()) ? today() : day,
      firstDate: addDays(today(), -365),
      lastDate: today(),
      helpText: 'Hangi gün başladın?',
    );
    if (d != null && mounted) setState(() => day = dayOf(d));
  }

  Future<void> _pickStart() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: startMin ~/ 60, minute: startMin % 60),
      helpText: 'Başlangıç saati',
    );
    if (t != null && mounted) setState(() => startMin = t.hour * 60 + t.minute);
  }

  Future<void> _pickEnd() async {
    final e = end;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: e.hour, minute: e.minute), helpText: 'Bitiş saati');
    if (t == null || !mounted) return;
    var d = t.hour * 60 + t.minute - startMin;
    if (d <= 0) d += 24 * 60; // bitiş başlangıçtan önceyse ertesi gün
    setState(() {
      m = d;
      mC.text = '$m';
    });
  }

  void _save() {
    final err = error;
    if (err != null) {
      toast(context, err);
      return;
    }
    final sb = subjectId ?? s.curriculum.topicById[topicId]?.unit.subject.id;
    // Müfredatta artık bulunmayan konu: ders değişmediyse kimliği korunur (kayıt konusuz kalmasın).
    final tp = topicId ?? (s.curriculum.topicById[lg.topicId] == null && sb == lg.subjectId ? lg.topicId : null);
    StudyLog make(DateTime date, int minutes, bool main) => StudyLog(
          id: newId(),
          date: date,
          topicId: tp,
          subjectId: sb,
          minutes: minutes,
          questions: main ? q : 0,
          correct: main ? c : 0,
          wrong: main ? w : 0,
          kind: kind,
          kazanim: tp == lg.topicId ? lg.kazanim : null,
          mood: lg.mood,
          rating: lg.rating,
          note: note.text.trim(),
          place: place,
        );
    final List<StudyLog> fresh;
    if (crosses) {
      fresh = [for (final pc in splitSession([(start, end)], [m], mode: mode)) make(pc.end, pc.minutes, pc.main)];
    } else if (timeChanged || misplaced) {
      fresh = [make(m == 0 ? start : end, m, true)];
    } else {
      fresh = [make(lg.date, m, true)];
    }
    // Birlikte kaydedilmiş bölümler arka arkaya dizilir; bu kaydın saati değişince diğerleri
    // yerinde kalsın diye gerçek bitiş saatleriyle yeniden yazılır.
    final ids = [lg.id];
    final keep = <StudyLog>[];
    final batch = logSession(s, lg).logs;
    if (batch.length > 1 && fresh.any((x) => x.date != lg.date)) {
      for (final (o, _, b) in logTimeline(batch)) {
        if (o.id == lg.id) continue;
        ids.add(o.id);
        keep.add(StudyLog(
          id: newId(),
          date: b,
          topicId: o.topicId,
          subjectId: o.subjectId,
          minutes: o.minutes,
          questions: o.questions,
          correct: o.correct,
          wrong: o.wrong,
          kind: o.kind,
          kazanim: o.kazanim,
          mood: o.mood,
          rating: o.rating,
          note: o.note,
          place: o.place,
        ));
      }
    }
    s.replaceLogs(ids, [...keep, ...fresh]);
    if (topicId != null) {
      if (finished) {
        s.setStatus(topicId!, TopicStatus.done);
      } else if (s.statusOf(topicId!) == TopicStatus.none) {
        s.setStatus(topicId!, TopicStatus.studying);
      }
    }
    Navigator.pop(context);
    final per = <DateTime, int>{};
    for (final x in fresh) {
      per[dayOf(x.date)] = (per[dayOf(x.date)] ?? 0) + x.minutes;
    }
    final days = per.keys.toList()..sort();
    toast(context, 'Düzenlendi: ${days.map((d) => '${dayWord(d)} ${fmtMinutes(per[d]!)}').join(' + ')}${q > 0 ? ' • $q soru' : ''}');
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kaydı sil'),
        content: Text('${_logName(s, lg)} • ${fmtMinutes(lg.minutes)}${lg.questions > 0 ? ' • ${lg.questions} soru' : ''} silinsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    s.removeLog(lg.id);
    Navigator.pop(context);
    toast(context, 'Kayıt silindi');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const amber = Color(0xFFF59E0B);
    final subjects = [for (final e in s.curriculum.exams) ...s.visibleSubjects(e)];
    // Kaydın dersi gizlenmiş olsa da listede dursun (yoksa açılır liste bozulur).
    final own = subjectId == null ? null : s.curriculum.subjectById[subjectId];
    if (own != null && !subjects.any((x) => x.id == own.id)) subjects.insert(0, own);
    final subject = subjectId == null ? null : s.curriculum.subjectById[subjectId];
    final topics = subject == null ? const <Topic>[] : subject.topics.toList();
    final b = start, e = end;
    final eDay = dayOf(e.subtract(const Duration(milliseconds: 1)));
    final cross = crosses;
    final pieces = cross ? splitSession([(b, e)], [m], mode: mode) : const <SwPiece>[];
    final per = minutesPerDay(pieces);
    final err = error;

    Widget head(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        );
    Widget numField(TextEditingController ctl, String label, {Color? color}) => Expanded(
          child: TextField(
            controller: ctl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label, isDense: true, hintText: '0'),
          ),
        );
    Widget timeBtn(String label, String value, VoidCallback onTap, {String? sub}) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                if (sub != null) Text(sub, style: const TextStyle(color: amber, fontSize: 10.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        );

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.92,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Row(children: [
            const Expanded(child: Text('Kaydı düzenle', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
            IconButton(tooltip: 'Kapat', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 16 + MediaQuery.viewInsetsOf(context).bottom),
            children: [
              head('Ne zaman?'),
              Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final (d, t) in [(today(), 'Bugün'), (addDays(today(), -1), 'Dün'), (addDays(today(), -2), 'Önceki gün')])
                  ChoiceChip(label: Text(t), selected: sameDay(day, d), onSelected: (_) => setState(() => day = d)),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month_rounded, size: 16),
                  label: Text('${trWeekdaysShort[day.weekday - 1]} ${fmtDateShort(day)}'),
                  onPressed: _pickDay,
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                timeBtn('Başlangıç', _hm(b), _pickStart),
                const SizedBox(width: 8),
                timeBtn('Bitiş', _hm(e), _pickEnd, sub: sameDay(b, eDay) ? null : 'ertesi gün'),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: mC,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    onChanged: (v) => setState(() => m = (int.tryParse(v) ?? 0).clamp(0, 24 * 60)),
                    decoration: const InputDecoration(labelText: 'Süre (dk)', isDense: true),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              Text(
                '${fmtMinutes(m)} • başlangıcı değiştirince süre aynı kalır, bitişi değiştirince süre değişir.',
                style: TextStyle(color: p.faint, fontSize: 11.5),
              ),
              if (cross) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: amber.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: amber.withValues(alpha: .35)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Gece yarısını geçiyor. Hangi güne yazılsın?', style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (md, t) in [
                        (SwDayMode.split, 'Gece yarısından böl'),
                        (SwDayMode.start, 'Hepsi ${_dative[b.weekday - 1]}'),
                        (SwDayMode.end, 'Hepsi ${_dative[eDay.weekday - 1]}'),
                      ])
                        ChoiceChip(label: Text(t, style: const TextStyle(fontSize: 12.5)), selected: mode == md, onSelected: (_) => setState(() => mode = md)),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                      [
                        per.map((x) => '${dayWord(x.$1)}: ${fmtMinutes(x.$2)}').join(' • '),
                        if (mode == SwDayMode.split) 'Soru sayıları çoğunun geçtiği güne yazılır.',
                      ].join('\n'),
                      style: TextStyle(fontSize: 12, color: p.muted, height: 1.35),
                    ),
                  ]),
                ),
              ],
              head('Ne çalıştın?'),
              DropdownButtonFormField<String>(
                initialValue: subjects.any((x) => x.id == subjectId) ? subjectId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ders'),
                items: [for (final sb in subjects) DropdownMenuItem(value: sb.id, child: Text(sb.fullName, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => setState(() {
                  subjectId = v;
                  topicId = null;
                }),
              ),
              if (topics.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  key: ValueKey('t-$subjectId'),
                  initialValue: topicId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Konu'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Karışık / genel')),
                    for (final t in topics) DropdownMenuItem<String?>(value: t.id, child: Text('${t.code}  ${t.name}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => topicId = v),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (k, name, icon) in swKinds)
                  ChoiceChip(
                    avatar: Icon(icon, size: 16),
                    label: Text(name, style: const TextStyle(fontSize: 12.5)),
                    selected: kind == k,
                    onSelected: (_) => setState(() => kind = k),
                  ),
              ]),
              head('Sorular'),
              Row(children: [
                numField(qC, 'Soru'),
                const SizedBox(width: 8),
                numField(cC, 'Doğru', color: p.success),
                const SizedBox(width: 8),
                numField(wC, 'Yanlış', color: p.danger),
              ]),
              const SizedBox(height: 4),
              Text(
                q == 0 ? 'Soru çözmediysen boş bırak.' : 'Boş: ${math.max(0, q - c - w)}',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
              head('Nerede?'),
              PlaceChips(value: place, onChanged: (v) => setState(() => place = v)),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', isDense: true),
              ),
              if (topicId != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bu konuyu bitirdim'),
                  value: finished,
                  onChanged: (v) => setState(() => finished = v),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(err, style: TextStyle(color: p.danger, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              Row(children: [
                TextButton.icon(
                  onPressed: _delete,
                  icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                  label: Text('Sil', style: TextStyle(color: p.danger)),
                ),
                const Spacer(),
                FilledButton.icon(onPressed: err == null ? _save : null, icon: const Icon(Icons.check_rounded), label: const Text('Kaydet')),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
