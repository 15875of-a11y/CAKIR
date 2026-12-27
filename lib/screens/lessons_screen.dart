import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../lessons.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

void openLessonsScreen(BuildContext context, {DateTime? day}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LessonsScreen(day: day)));

String _dayLabel(DateTime d) {
  final t0 = today();
  if (sameDay(d, t0)) return 'Bugün';
  if (sameDay(d, addDays(t0, -1))) return 'Dün';
  return '${d.day} ${trMonthsShort[d.month - 1]} ${trWeekdaysShort[d.weekday - 1]}';
}

Color _ratingColor(Palette p, int r) => switch (r) {
      3 => p.success,
      2 => const Color(0xFFF59E0B),
      1 => p.danger,
      _ => p.faint,
    };

// ---------------------------------------------------------------------------
// Bugün kartı
// ---------------------------------------------------------------------------

class LessonsTodayCard extends StatelessWidget {
  const LessonsTodayCard({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final list = s.lessonsOn(day);
    final mins = list.fold<int>(0, (a, l) => a + l.minutes);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty)
          Text(
            'Okulda ve dershanede hangi dersleri gördün? Gemini\'ye sesle anlat, çıktıyı yapıştır. '
            'Derste geçen süre günlük hedefine sayılmaz; ay sonunda "derste ne kadar gördüm, kendim ne kadar çalıştım" diye bakarsın.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
          )
        else ...[
          Text('${list.length} ders • ${fmtMinutes(mins)}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final l in list) _LessonRow(lesson: l, dense: true),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => showLessonImport(context, day: day),
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: const Text('Gemini ile ekle'),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: () => openLessonsScreen(context, day: day), child: const Text('Özet')),
        ]),
      ]),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, this.dense = false});
  final ClassLesson lesson;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final l = lesson;
    final topic = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: _ratingColor(p, l.rating), shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              '${l.subject} • ${l.count} ders${l.place == 'dershane' ? ' • dershane' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            if (l.topic.isNotEmpty || l.questions > 0 || l.note.isNotEmpty)
              Text(
                [
                  if (l.topic.isNotEmpty) topic != null ? '${l.topic} → ${topic.name}' : l.topic,
                  if (l.questions > 0) '${l.questions} soru',
                  if (l.note.isNotEmpty) l.note,
                ].join(' • '),
                maxLines: dense ? 1 : 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            if (!dense)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 6, children: [
                  for (final r in [3, 2, 1])
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(ratingNames[r], style: const TextStyle(fontSize: 11.5)),
                      selected: l.rating == r,
                      selectedColor: _ratingColor(p, r).withValues(alpha: .25),
                      onSelected: (_) => s.rateLesson(l, r),
                    ),
                ]),
              ),
          ]),
        ),
        if (!dense)
          IconButton(
            tooltip: 'Sil',
            visualDensity: VisualDensity.compact,
            onPressed: () => s.removeLesson(l.id),
            icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Ekran: gün gün + ay özeti
// ---------------------------------------------------------------------------

class LessonsScreen extends StatefulWidget {
  const LessonsScreen({super.key, this.day});
  final DateTime? day;

  @override
  State<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends State<LessonsScreen> {
  late DateTime day = dayOf(widget.day ?? DateTime.now());
  int range = 30;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final list = s.lessonsOn(day);
    final t0 = today();
    final hours = hoursBetween(s, addDays(t0, -(range - 1)), t0);
    final classTotal = hours.fold<int>(0, (a, h) => a + h.classMin);
    final selfTotal = hours.fold<int>(0, (a, h) => a + h.selfMin);
    final rated = hours.fold<int>(0, (a, h) => a + h.ratedMin);
    final good = hours.fold<int>(0, (a, h) => a + h.goodMin);
    final wasted = hours.fold<int>(0, (a, h) => a + h.wastedMin);
    final maxMin = hours.fold<int>(1, (a, h) => a > h.classMin + h.selfMin ? a : h.classMin + h.selfMin);
    const classColor = Color(0xFFF59E0B);

    return Scaffold(
      appBar: AppBar(title: const Text('Okul ve dershane dersleri')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showLessonImport(context, day: day),
        icon: const Icon(Icons.content_paste_rounded),
        label: const Text('Gemini ile ekle'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              Row(children: [
                IconButton(onPressed: () => setState(() => day = addDays(day, -1)), icon: const Icon(Icons.chevron_left_rounded)),
                Expanded(
                  child: Text(_dayLabel(day), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                IconButton(
                  onPressed: day.isBefore(t0) ? () => setState(() => day = addDays(day, 1)) : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ]),
              Panel(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: list.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text('Bu güne ders girilmemiş.', style: TextStyle(color: p.muted)),
                      )
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final l in list) _LessonRow(lesson: l),
                      ]),
              ),
              const SizedBox(height: 18),
              Row(children: [
                const Expanded(child: Text('Derste vs kendin', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 7, label: Text('7 gün')),
                    ButtonSegment(value: 30, label: Text('30 gün')),
                    ButtonSegment(value: 90, label: Text('90 gün')),
                  ],
                  selected: {range},
                  onSelectionChanged: (v) => setState(() => range = v.first),
                ),
              ]),
              const SizedBox(height: 8),
              Panel(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    _stat(fmtMinutes(classTotal), 'derste', classColor, p),
                    _stat(fmtMinutes(selfTotal), 'kendi çalışman', p.accent, p),
                    _stat(rated == 0 ? '—' : '%${(good * 100 / rated).round()}', 'verimli ders', p.success, p),
                  ]),
                  if (wasted > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${fmtMinutes(wasted)} ders boşa geçti: o saatlerde kendi sorunu çözebilirsin (okulda çözdüklerin "Okulda yaptıkların"a işlenir).',
                        style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (hours.isEmpty) Text('Henüz veri yok.', style: TextStyle(color: p.muted)),
                  for (final h in hours)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(child: Text(h.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                          Text(
                            'derste ${fmtMinutes(h.classMin)} • kendin ${fmtMinutes(h.selfMin)}',
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 8,
                            child: Row(children: [
                              if (h.classMin > 0) Expanded(flex: h.classMin, child: Container(color: classColor)),
                              if (h.selfMin > 0) Expanded(flex: h.selfMin, child: Container(color: p.accent)),
                              Expanded(flex: maxMin - h.classMin - h.selfMin + 1, child: Container(color: p.border)),
                            ]),
                          ),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Container(width: 10, height: 10, color: classColor),
                    const SizedBox(width: 4),
                    Text('derste', style: TextStyle(color: p.muted, fontSize: 11.5)),
                    const SizedBox(width: 12),
                    Container(width: 10, height: 10, color: p.accent),
                    const SizedBox(width: 4),
                    Text('kendi çalışman (kronometre / kayıt)', style: TextStyle(color: p.muted, fontSize: 11.5)),
                  ]),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String v, String label, Color c, Palette p) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: c))),
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        ]),
      );
}

// ---------------------------------------------------------------------------
// Gemini'den yapıştırma
// ---------------------------------------------------------------------------

Future<void> showLessonImport(BuildContext context, {required DateTime day, String place = 'okul'}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: _Import(day: dayOf(day), place: place)),
    );

class _Import extends StatefulWidget {
  const _Import({required this.day, required this.place});
  final DateTime day;
  final String place;

  @override
  State<_Import> createState() => _ImportState();
}

class _ImportState extends State<_Import> {
  late String place = widget.place;
  late DateTime day = widget.day;
  final text = TextEditingController();
  bool copied = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final prompt = place == 'okul' ? schoolVoicePrompt(day) : dershanePhotoPrompt(day);
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    setState(() => copied = true);
    toast(context, 'İstem kopyalandı');
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text != null && mounted) setState(() => text.text = d!.text!);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final parsed = parseLessonsText(text.text, s, day: day, place: place);
    final n = parsed.fold<int>(0, (a, d) => a + d.lessons.length);
    Widget step(int i, String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text('$i. $t', style: const TextStyle(fontWeight: FontWeight.w800)),
        );
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            children: [
              const Text('Dersleri Gemini ile ekle', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'okul', icon: Icon(Icons.mic_rounded), label: Text('Okul: sesle anlat')),
                  ButtonSegment(value: 'dershane', icon: Icon(Icons.photo_camera_rounded), label: Text('Dershane: program')),
                ],
                selected: {place},
                onSelectionChanged: (v) => setState(() {
                  place = v.first;
                  copied = false;
                }),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Text('Gün: ${_dayLabel(day)}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => day = addDays(day, -1)),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: day.isBefore(today()) ? () => setState(() => day = addDays(day, 1)) : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ]),
              step(1, 'İstemi kopyala, Gemini\'ye yapıştır'),
              Text(
                place == 'okul'
                    ? 'Gemini\'de istemi yapıştır, altına mikrofonla gününü kendi cümlelerinle anlat: '
                        '"İlk iki ders matematik, trigonometri işledik, verimliydi, 10 soru çözdük. Sonra fizik boş geçti…"'
                    : 'Gemini\'de istemi yapıştır, dershane programının fotoğrafını ekle. İstersen altına "kimya verimliydi, 20 soru çözdük" gibi ekle.',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: _copy,
                  icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded, size: 18),
                  label: Text(copied ? 'Kopyalandı' : 'İstemi kopyala'),
                ),
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/app'), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Gemini\'yi aç'),
                ),
              ]),
              step(2, 'Gemini\'nin cevabını buraya yapıştır'),
              TextField(
                controller: text,
                minLines: 6,
                maxLines: 20,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13.5, height: 1.4),
                decoration: InputDecoration(
                  hintText: 'Tarih: …\nYer: Okul\n- Matematik | 2 ders | Trigonometri | verimli | 10 soru |',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(tooltip: 'Panodan yapıştır', onPressed: _paste, icon: const Icon(Icons.content_paste_rounded)),
                ),
              ),
              if (text.text.trim().isNotEmpty) ...[
                step(3, n == 0 ? 'Ders bulunamadı' : 'Kontrol et: $n ders'),
                if (n == 0)
                  Text('Her ders "- Ders | 2 ders | konu | verim | soru" biçiminde ayrı satırda olmalı.',
                      style: TextStyle(color: p.danger, fontSize: 12.5)),
                for (final d in parsed) ...[
                  Text(
                    '${_dayLabel(d.day)} • ${d.place == 'okul' ? 'Okul' : 'Dershane'} • ${fmtMinutes(d.lessons.fold<int>(0, (a, l) => a + l.minutes))}'
                    '${s.lessonsOn(d.day, place: d.place).isNotEmpty ? ' (o günün eski kaydı değişir)' : ''}',
                    style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                  for (final l in d.lessons)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• ${l.subject} — ${l.count} ders (${l.minutes} dk)'
                        '${l.topic.isNotEmpty ? ' • ${l.topic}' : ''}'
                        '${l.rating > 0 ? ' • ${ratingNames[l.rating]}' : ''}'
                        '${l.questions > 0 ? ' • ${l.questions} soru' : ''}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  const SizedBox(height: 6),
                ],
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Row(children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
              const Spacer(),
              FilledButton.icon(
                onPressed: n == 0
                    ? null
                    : () {
                        for (final d in parsed) {
                          s.saveLessonDay(d.day, d.place, d.lessons);
                        }
                        Navigator.pop(context);
                        toast(context, '$n ders kaydedildi');
                      },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Kaydet'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
