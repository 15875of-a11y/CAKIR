import 'package:material_ui/material_ui.dart';

import '../dictation.dart';
import '../fx/speech.dart';
import '../models.dart';
import '../place.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/place_chips.dart';
import 'day_hours.dart';
import 'day_journal.dart' show SubjectRuleChip, logTimeline;
import 'log_time.dart' show showLogTimeSheet, logCrossesMidnight;
import 'log_edit.dart' show showLogEditSheet, editLaterAction;
import '../projections.dart' show subjectsOn;

/// "Bugün yaptıkların": plan dışı da olsa bugün girilen tüm çalışmalar ve toplamları.
class TodayDoneCard extends StatelessWidget {
  const TodayDoneCard({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final logs = s.logsOn(day);
    var q = 0, m = 0, c = 0, w = 0;
    for (final l in logs) {
      q += l.questions;
      m += l.minutes;
      c += l.correct;
      w += l.wrong;
    }
    final doneTasks = s.tasksOn(day).where((t) => t.done).length;
    final target = s.hourTargets.target;

    Widget total(String label, String value, Color color) => Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              total('soru', fmtInt(q), p.info),
              total('çalışma', m == 0 ? '0 dk' : fmtMinutes(m), p.success),
              total('D / Y', q == 0 ? '—' : '$c / $w', p.text),
              s.selfPlan
                  ? total('hedefin', target == 0 ? '—' : '%${(m * 100 / target).round()}', p.accent)
                  : total('görev', '$doneTasks', p.accent),
            ],
          ),
          const SizedBox(height: 12),
          if (logs.isNotEmpty) ...[SubjectRuleChip(day: day), const SizedBox(height: 10)],
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Henüz kayıt yok. Ne çalıştıysan söyle ya da ekle; saatine ve istatistiklere yazılır.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
              ),
            )
          else
            for (final (l, a, b) in logTimeline(logs)) _LogRow(log: l, start: a, end: b),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showDictationSheet(context),
                  icon: const Icon(Icons.mic_rounded),
                  label: const Text('Sesle anlat'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => showFreeLogSheet(context, day: day),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Elle ekle'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log, required this.start, required this.end});
  final StudyLog log;
  final DateTime start, end;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final topic = log.topicId == null ? null : s.curriculum.topicById[log.topicId];
    final subject = topic?.unit.subject ?? (log.subjectId == null ? null : s.curriculum.subjectById[log.subjectId]);
    final color = subject?.color ?? p.muted;
    const kinds = {'video': 'Video', 'vsoru': 'Videodan soru', 'kitap': 'Kitap/PDF'};
    const moodIcons = ['😫', '😕', '😐', '🙂', '🔥'];
    final parts = [
      if (log.place.isNotEmpty) placeLabel(log.place),
      if (kinds[log.kind] != null) kinds[log.kind]!,
      if (log.questions > 0) '${log.questions} soru',
      if (log.minutes > 0) fmtMinutes(log.minutes),
      if (log.correct > 0 || log.wrong > 0) 'D ${log.correct} / Y ${log.wrong}',
      if (log.kazanim != null) log.kazanim!,
      if (log.mood != null && log.mood! >= 1 && log.mood! <= 5) moodIcons[log.mood! - 1],
    ];
    final cross = logCrossesMidnight(start, end);
    String hm(DateTime d) => fmtHm(d.hour * 60 + d.minute);
    final time = log.minutes > 0 ? '${cross ? 'dün ' : ''}${hm(start)}–${hm(end)}' : hm(end);
    const amber = Color(0xFFF59E0B);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showLogEditSheet(context, log),
      child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic?.name ?? subject?.fullName ?? 'Serbest çalışma',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                Text(
                  [if (topic != null && subject != null) subject.fullName, ...parts, time].join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
                if (log.note.isNotEmpty)
                  Text('“${log.note}”', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.faint, fontSize: 11.5, fontStyle: FontStyle.italic)),
                if (cross)
                  InkWell(
                    onTap: () => showLogTimeSheet(context, log),
                    child: const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text('Dün başlamış, hepsi bugüne yazılmış • düzelt',
                          style: TextStyle(color: amber, fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Düzenle (saat, konu, soru)',
            icon: Icon(Icons.edit_rounded, size: 18, color: p.accent),
            onPressed: () => showLogEditSheet(context, log),
          ),
          IconButton(
            tooltip: 'Kaydı sil',
            icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
            onPressed: () {
              s.removeLog(log.id);
              toast(context, 'Kayıt silindi');
            },
          ),
        ],
      ),
      ),
    );
  }
}

/// Plandan bağımsız çalışma kaydı: ders (+ isteğe bağlı konu), soru, süre, doğru/yanlış.
/// [edit] verilirse kayıt eklenmez; düzenlenen değerler o nesneye yazılır (dikte önizlemesi için).
/// Kaydedilirse true döner. [subjectId]/[topicId]/[minutes]: ön dolum (kronometre, seçim).
Future<bool?> showFreeLogSheet(
  BuildContext context, {
  required DateTime day,
  DictEntry? edit,
  String? subjectId,
  String? topicId,
  int minutes = 0,
  String? title,
  String? place,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(
    state: AppScope.read(context),
    child: _FreeLogSheet(day: day, edit: edit, subjectId: subjectId, topicId: topicId, minutes: minutes, title: title, place: place),
  ),
);

class _FreeLogSheet extends StatefulWidget {
  const _FreeLogSheet({required this.day, this.edit, this.subjectId, this.topicId, this.minutes = 0, this.title, this.place});
  final DateTime day;
  final DictEntry? edit;
  final String? subjectId, topicId, title, place;
  final int minutes;

  @override
  State<_FreeLogSheet> createState() => _FreeLogSheetState();
}

class _FreeLogSheetState extends State<_FreeLogSheet> {
  late final e = widget.edit;
  late String? subjectId = e?.subjectId ?? widget.subjectId;
  late String? topicId = e?.topicId ?? widget.topicId;
  late int q = e?.questions ?? 0, m = e?.minutes ?? widget.minutes, c = e?.correct ?? 0, w = e?.wrong ?? 0;
  late bool finished = e?.finished ?? false;
  late String place = e?.place ?? widget.place ?? (sameDay(widget.day, today()) ? guessPlace(DateTime.now()) : '');

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final subjects = [for (final e in s.curriculum.exams) ...s.visibleSubjects(e)];
    final subject = subjectId == null ? null : s.curriculum.subjectById[subjectId];
    final topics = subject == null ? const <Topic>[] : subject.topics.toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title ?? (sameDay(widget.day, today()) ? 'Bugün ne çalıştın?' : '${relativeDay(widget.day)} ne çalıştın?'),
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Kaç soru, kaç doğru/yanlış? Girdiğin her şey o günün saatine ve toplamına yazılır.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Text('Nerede?', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
              const SizedBox(height: 6),
              PlaceChips(value: place, onChanged: (v) => setState(() => place = v)),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: subjectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ders'),
                items: [
                  for (final sb in subjects)
                    DropdownMenuItem(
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
                    const DropdownMenuItem<String?>(value: null, child: Text('Karışık / genel')),
                    for (final t in topics)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text('${t.code}  ${t.name}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => topicId = v),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Stepper2(label: 'Soru', value: q, step: 5, onChanged: (v) => setState(() => q = v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stepper2(label: 'Süre', value: m, step: 5, onChanged: (v) => setState(() => m = v)),
                  ),
                ],
              ),
              if (place == 'okul') ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  for (final n in [1, 2, 3, 4])
                    ActionChip(
                      label: Text('$n ders'),
                      onPressed: () => setState(() => m = n * s.settings.lessonMin),
                    ),
                ]),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Stepper2(
                      label: 'Doğru',
                      value: c,
                      color: p.success,
                      max: q - w,
                      onChanged: (v) => setState(() => c = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stepper2(
                      label: 'Yanlış',
                      value: w,
                      color: p.danger,
                      max: q - c,
                      onChanged: (v) => setState(() => w = v),
                    ),
                  ),
                ],
              ),
              if (topicId != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bu konuyu bitirdim'),
                  value: finished,
                  onChanged: (v) => setState(() => finished = v),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: (q == 0 && m == 0 && !(finished && topicId != null))
                    ? null
                    : () {
                        if (e != null) {
                          e!
                            ..subjectId = subjectId
                            ..topicId = topicId
                            ..questions = q
                            ..minutes = m
                            ..correct = c
                            ..wrong = w
                            ..finished = finished
                            ..place = place;
                          Navigator.pop(context, true);
                          return;
                        }
                        final now = DateTime.now();
                        final when = sameDay(widget.day, now)
                            ? now
                            : DateTime(widget.day.year, widget.day.month, widget.day.day, 20);
                        final created = <StudyLog>[];
                        if (q > 0 || m > 0) {
                          final log = StudyLog(
                            id: newId(),
                            date: when,
                            topicId: topicId,
                            subjectId: subjectId,
                            minutes: m,
                            questions: q,
                            correct: c.clamp(0, q),
                            wrong: w.clamp(0, q),
                            place: place,
                          );
                          created.add(log);
                          s.addLog(log);
                        }
                        if (topicId != null && finished) {
                          s.setStatus(topicId!, TopicStatus.done);
                        } else if (topicId != null && s.statusOf(topicId!) == TopicStatus.none) {
                          s.setStatus(topicId!, TopicStatus.studying);
                        }
                        final edit = created.isEmpty ? null : editLaterAction(context, created);
                        Navigator.pop(context, true);
                        final nSub = subjectsOn(s, widget.day).length;
                        toast(
                          context,
                          nSub > s.settings.maxSubjects
                              ? 'Kaydedildi • Dikkat: bu gün $nSub farklı ders oldu, kuralın en fazla ${s.settings.maxSubjects}'
                              : (sameDay(widget.day, now) ? 'Bugüne kaydedildi' : '${relativeDay(widget.day)} kaydedildi'),
                          action: edit == null ? null : 'Düzenle',
                          onAction: edit,
                        );
                      },
                icon: const Icon(Icons.check_rounded),
                label: Text(e != null ? 'Tamam' : 'Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sesle anlat (dikte)
// ---------------------------------------------------------------------------

/// Sesle anlat. [plan]: "Sesle planla" — fiilsiz cümleler plan sayılır; [day]: gün söylenmezse bu gün.
/// Tek ekran ikisini de anlar: "yarın 2 saat kimya çalışacağım" plan, "30 soru çözdüm" kayıt olur.
/// [done]: "Neler yaptın?" — anlattıkların kayda geçer, plandaki uyan maddelere tik atılır.
Future<void> showDictationSheet(BuildContext context, {bool plan = false, DateTime? day, bool done = false, String? place}) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(
    state: AppScope.read(context),
    child: _DictationSheet(plan: plan, day: day, done: done, place: place),
  ),
);

class _DictationSheet extends StatefulWidget {
  const _DictationSheet({this.plan = false, this.day, this.done = false, this.place});
  final String? place;
  final bool plan;
  final bool done;
  final DateTime? day;

  @override
  State<_DictationSheet> createState() => _DictationSheetState();
}

class _DictationSheetState extends State<_DictationSheet> {
  final ctrl = TextEditingController();
  DictResult? result;
  bool listening = false;
  String? error;
  String base = '';

  void _parse() {
    final t = ctrl.text.trim();
    setState(
      () => result = t.isEmpty ? null : parseDictation(t, AppScope.read(context), planDefault: widget.plan, day: widget.day, place: widget.place),
    );
  }

  void _toggleMic() {
    if (listening) {
      speechStop();
      setState(() => listening = false);
      return;
    }
    base = ctrl.text.trim();
    final ok = speechStart(
      (text) {
        if (!mounted) return;
        ctrl.text = base.isEmpty ? text : '$base $text';
        _parse();
      },
      (err) {
        if (!mounted) return;
        setState(() {
          listening = false;
          if (err.isNotEmpty && err != 'no-speech' && err != 'aborted') {
            error = 'Mikrofon açılamadı ($err). Klavyedeki 🎤 tuşuyla söyleyebilirsin.';
          }
        });
      },
    );
    setState(() {
      listening = ok;
      error = ok ? null : 'Bu tarayıcıda sesli giriş yok. Klavyedeki 🎤 tuşuna basıp konuş.';
    });
  }

  @override
  void dispose() {
    speechStop();
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = result;
    final canMic = speechSupported();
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
                widget.place == 'okul'
                    ? 'Okulda ne yaptın?'
                    : widget.done
                    ? 'Neler yaptın? Anlat'
                    : widget.plan
                    ? 'Bugün ne yapmayı planlıyorsun?'
                    : 'Ne yaptın, ne yapacaksın? Anlat',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                widget.place == 'okul'
                    ? 'Hangi derste ne çözdüğünü anlat. "2 ders" dersen ${s.settings.lessonMin} dk\'lık dersten süreyi ben hesaplarım; test sayısından soruyu tahmin ederim.'
                    : widget.done
                    ? 'Ne yaptığını, kaç soru çözdüğünü söyle. Planındaki uyan maddelere tik atarım, hepsi kayda geçer.'
                    : widget.plan
                    ? 'Rahat rahat konuş: süre, ders, konu, ne izleyeceğin, kaç soru çözeceğin. Her şeyi maddelere ayırıp not alırım.'
                    : 'Yaptıkların kayda, "çalışacağım" dediklerin plana yazılır. Kaydetmeden önce kontrol et.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 14),
              Center(
                child: GestureDetector(
                  onTap: _toggleMic,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: listening ? 84 : 72,
                    height: listening ? 84 : 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: listening ? p.danger : p.accent,
                      boxShadow: [
                        if (listening)
                          BoxShadow(color: p.danger.withValues(alpha: 0.45), blurRadius: 24, spreadRadius: 4),
                      ],
                    ),
                    child: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, size: 36, color: p.bg),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                listening
                    ? 'Dinliyorum… bitince durdur'
                    : canMic
                    ? 'Dokun ve anlat'
                    : 'Klavyedeki 🎤 ile de söyleyebilirsin',
                textAlign: TextAlign.center,
                style: TextStyle(color: listening ? p.danger : p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.danger, fontSize: 12.5),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                minLines: 3,
                maxLines: 8,
                onChanged: (_) => _parse(),
                decoration: InputDecoration(
                  hintText: widget.place == 'okul'
                      ? 'Örn: Okulda 2 ders geometri çözdüm. Din dersinde 30 paragraf, boş derste 2 test kimya. Akşam evde 1 saat fizik.'
                      : widget.done
                      ? 'Örn: Üçgenler videosunu izledim. Paragraftan 30 soru çözdüm, 24 doğru 6 yanlış. Kimyaya vakit kalmadı, yapamadım.'
                      : widget.plan
                      ? 'Örn: 25 dakika geometri, üçgenler konusunda hocanın videosunu izleyeceğim. '
                            'Sonra 40 dakika paragraf, 30 soru çözeceğim. Yarın 2 saat organik kimya.'
                      : 'Örn: Trigonometriden 30 soru çözdüm, 18 doğru 12 yanlış, 1 saat sürdü. '
                            'Yarın 2 saat kimya çalışacağım.',
                ),
              ),
              const SizedBox(height: 12),
              if (r != null && r.entries.isEmpty)
                Text(
                  widget.plan
                      ? 'Henüz bir şey çıkaramadım. Ders/konu ve süre söyle: "yarın 2 saat kimya" gibi.'
                      : 'Henüz bir şey çıkaramadım. Konu adı ve sayı söyle: "türevden 20 soru çözdüm" gibi.',
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              if (r != null && r.entries.isNotEmpty) ...[
                Text(
                  'Anladığım (dokunup düzeltebilirsin)'
                  '${r.sessionMinutes != null ? ' • masada ${fmtMinutes(r.sessionMinutes!)}' : ''}',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                for (final e in r.entries)
                  _DictRow(
                    entry: e,
                    onEdit: () async {
                      if (e.plan) {
                        await showPickSheet(context, day: e.day ?? today(), edit: e);
                      } else {
                        await showFreeLogSheet(context, day: e.day ?? today(), edit: e);
                      }
                      if (mounted) setState(() {});
                    },
                    onRemove: () => setState(() => r.entries.remove(e)),
                  ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: r == null || r.entries.isEmpty
                    ? null
                    : () {
                        speechStop();
                        final before = {for (final l in s.logs) l.id};
                        applyDictation(s, r);
                        final created = [for (final l in s.logs) if (!before.contains(l.id)) l];
                        final edit = created.isEmpty ? null : editLaterAction(context, created);
                        Navigator.pop(context);
                        final pl = r.plans.length, dn = r.done.length;
                        toast(
                          context,
                          '${[
                            if (pl > 0) '$pl çalışma plana (${fmtMinutes(r.plannedMinutes)})',
                            if (dn > 0) '${r.questions} soru • ${fmtMinutes(r.minutes)} kayda',
                            if (r.done.any((e) => e.pickId != null)) '${r.done.where((e) => e.pickId != null).length} maddeye tik',
                          ].join(', ')} yazıldı',
                          action: edit == null ? null : 'Düzenle',
                          onAction: edit,
                        );
                      },
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  r == null || r.entries.isEmpty
                      ? 'Kaydet'
                      : 'Kaydet (${[if (r.plans.isNotEmpty) '${r.plans.length} plan', if (r.done.isNotEmpty) '${r.done.length} kayıt'].join(' + ')})',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DictRow extends StatelessWidget {
  const _DictRow({required this.entry, required this.onEdit, required this.onRemove});
  final DictEntry entry;
  final VoidCallback onEdit, onRemove;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final e = entry;
    final topic = e.topicId == null ? null : s.curriculum.topicById[e.topicId];
    final subject = topic?.unit.subject ?? (e.subjectId == null ? null : s.curriculum.subjectById[e.subjectId]);
    final parts = e.plan
        ? [
            '📅 ${relativeDay(e.day ?? today())}',
            '${fmtMinutes(e.minutes)}${e.minutesGiven ? '' : ' (boş saatten)'}',
          ]
        : [
            if (e.day != null && !sameDay(e.day!, today())) relativeDay(e.day!),
            if (e.place.isNotEmpty) placeLabel(e.place),
            if (e.questions > 0) '${e.questionsEstimated ? '~' : ''}${e.questions} soru${e.tests > 0 ? ' (${e.tests} test)' : ''}',
            if (e.correct > 0 || e.wrong > 0) 'D ${e.correct} / Y ${e.wrong}',
            if (e.minutes > 0) e.lessons > 0 && e.minutesEstimated ? '${e.lessons} ders ≈ ${fmtMinutes(e.minutes)}' : '${e.minutesEstimated ? '~' : ''}${fmtMinutes(e.minutes)}',
            if (e.finished) '✓ konu bitti' else if (topic != null && !e.hasNumbers) 'çalışılıyor',
            if (e.pickId != null) '☑ planına tik',
          ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        radius: 14,
        onTap: onEdit,
        child: Row(
          children: [
            Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(color: subject?.color ?? p.muted, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: (e.plan ? p.accent : p.success).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          e.plan ? 'PLAN' : 'YAPTIM',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: e.plan ? p.accent : p.success,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          topic?.name ??
                              (e.note.isNotEmpty ? e.note : null) ??
                              subject?.fullName ??
                              (e.plan ? 'Serbest çalışma' : 'Ders seçilmedi (dokun)'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: subject == null && !e.plan ? p.danger : p.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    [if ((topic != null || e.note.isNotEmpty) && subject != null) subject.fullName, ...parts].join(' • '),
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                  if (e.plan && e.detail.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '${activityOf(e.detail)?.icon ?? '📌'} ${e.detail}',
                        style: TextStyle(color: p.text.withValues(alpha: 0.85), fontSize: 12.5, height: 1.3),
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.edit_rounded, size: 16, color: p.faint),
            IconButton(
              icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}
