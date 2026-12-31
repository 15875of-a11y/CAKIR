import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../oys.dart';
import '../plotter.dart';
import 'plotter_sheet.dart';
import '../school.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'topics.dart';

void openSchoolScreen(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SchoolScreen()));

Color scoreColor(Palette p, double? v) => v == null
    ? p.faint
    : v >= 85
        ? p.success
        : v >= 70
            ? p.info
            : v >= 50
                ? p.accent
                : p.danger;

class SchoolScreen extends StatefulWidget {
  const SchoolScreen({super.key});

  @override
  State<SchoolScreen> createState() => _SchoolScreenState();
}

class _SchoolScreenState extends State<SchoolScreen> {
  int term = currentTerm();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final list = termSummaries(s, term);
    final avg = termAverage(s, term);
    final upcoming = upcomingSchoolExams(s, days: 30).where((x) => x.term == term).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Okul notları'),
        actions: [
          IconButton(
            tooltip: 'OYS raporu (Excel) yükle',
            icon: const Icon(Icons.upload_file_rounded),
            onPressed: () => importOysFiles(context),
          ),
          IconButton(
            tooltip: 'Metinden aktar',
            icon: const Icon(Icons.content_paste_rounded),
            onPressed: () => showImportSchoolDialog(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openSchoolExamEditor(context, term: term),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Sınav / not ekle'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 100),
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1. Dönem')),
                    ButtonSegment(value: 2, label: Text('2. Dönem')),
                  ],
                  selected: {term},
                  onSelectionChanged: (v) => setState(() => term = v.first),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Dönem ortalaması',
                      value: avg == null ? '—' : fmtScore(double.parse(avg.toStringAsFixed(2))),
                      icon: Icons.school_rounded,
                      color: scoreColor(p, avg),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Yaklaşan sınav',
                      value: '${upcoming.length}',
                      icon: Icons.event_rounded,
                      color: p.info,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const _AttendanceCard(),
              const SizedBox(height: 10),
              const DiplomaCard(),
              if (upcoming.isNotEmpty) ...[
                const SectionTitle('Yaklaşan (30 gün)'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [for (final x in upcoming) _ExamRow(exam: x, showCourse: true)]),
                ),
              ],
              const SectionTitle('Dersler'),
              if (list.isEmpty)
                Panel(
                  child: EmptyState(
                    icon: Icons.assignment_rounded,
                    title: 'Bu dönem not yok',
                    message: 'Yazılı ve performans notlarını, sınav tarihlerini ve sınav konularını ekle. '
                        'Ortalamanı, hedefe ulaşmak için kaç alman gerektiğini ve sınava hazırlık önerilerini hesaplarım.\n\n'
                        'e-Okul ekranının görüntüsünü yapay zekâya atarsan sana yapıştırılacak metni hazırlar.',
                    action: FilledButton.tonal(
                      onPressed: () => openSchoolExamEditor(context, term: term),
                      child: const Text('İlk notu ekle'),
                    ),
                  ),
                )
              else
                for (final c in list) _CourseCard(summary: c),
              const SizedBox(height: 12),
              Text(
                'Ders ortalaması: o dönemdeki bütün yazılı ve performans notlarının ortalaması. '
                'Dönem ortalaması ders saatleriyle ağırlıklıdır; ders saatini kartın üstündeki saat etiketine basarak değiştirebilirsin.',
                style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.summary});
  final CourseSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final c = summary;
    final perf100 = s.settings.hasPlotter;
    final avg = c.average;
    final sub = c.course.subjectId == null ? null : s.curriculum.subjectById[c.course.subjectId];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (sub != null) ...[
                  SubjectBadge(label: sub.short, color: sub.color, size: 34),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Text(c.course.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _editHours(context, c.course),
                  child: Tag('${c.course.hours} saat', icon: Icons.edit_rounded),
                ),
                const SizedBox(width: 10),
                Text(avg == null ? '—' : fmtScore(double.parse(avg.toStringAsFixed(1))),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: scoreColor(p, avg))),
              ],
            ),
            const SizedBox(height: 6),
            for (final x in c.exams) _ExamRow(exam: x),
            if (c.pending.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final target in const [50.0, 70.0, 85.0])
                    if (c.needed(target, perf100: perf100) case final n?)
                      Tag(
                        n > 100
                            ? '${target.round()} ort. ulaşılamaz'
                            : '${target.round()} ort. için ${perf100 && c.hasPendingPerf ? 'yazılıda ' : ''}${fmtScore(n.ceilToDouble())} al',
                        color: n > 100 ? p.faint : scoreColor(p, target),
                      ),
                  if (perf100 && c.hasPendingPerf)
                    Tag('performans 100 sayıldı (plotter)', color: p.muted, icon: Icons.draw_rounded),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }

  void _editHours(BuildContext context, SchoolCourse course) {
    final s = AppScope.read(context);
    var h = course.hours;
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: Text(course.name),
          content: Stepper2(label: 'Haftalık saat', value: h, min: 1, max: 12, onChanged: (v) => set(() => h = v)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                s.setCourseHours(course.name, h);
                Navigator.pop(c);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.exam, this.showCourse = false});
  final SchoolExam exam;
  final bool showCourse;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final x = exam;
    final left = daysBetween(today(), dayOf(x.date));
    return InkWell(
      onTap: () => openSchoolExamEditor(context, term: x.term, existing: x),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 7, horizontal: showCourse ? 14 : 0),
        child: Row(
          children: [
            Icon(x.kind == 'Yazılı' ? Icons.description_rounded : Icons.star_rounded, size: 18, color: p.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(showCourse ? '${x.course} • ${x.label}' : x.label,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  Text(
                    [
                      fmtDateShort(x.date),
                      if (x.outcomes.isNotEmpty) '${x.outcomes.length} kazanım',
                      if (x.outcomes.isEmpty && x.topicIds.isNotEmpty) '${x.topicIds.length} konu',
                      if (x.note.isNotEmpty) x.note,
                    ].join(' • '),
                    style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  if (x.outcomes.any((o) => o.ratio < 0.6))
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Tag('${x.outcomes.where((o) => o.ratio < 0.6).length} zayıf kazanım',
                          color: p.danger, icon: Icons.trending_down_rounded),
                    ),
                ],
              ),
            ),
            if (x.pending)
              Tag(left < 0 ? 'not girilmedi' : left == 0 ? 'bugün' : '$left gün', color: left <= 3 && left >= 0 ? p.danger : p.info)
            else
              Text(fmtScore(x.score!),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: scoreColor(p, x.score))),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Okul sınavı ekle / düzenle
// ---------------------------------------------------------------------------

void openSchoolExamEditor(BuildContext context, {required int term, SchoolExam? existing}) {
  Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => SchoolExamEditor(term: term, existing: existing),
  ));
}

class SchoolExamEditor extends StatefulWidget {
  const SchoolExamEditor({super.key, required this.term, this.existing});
  final int term;
  final SchoolExam? existing;

  @override
  State<SchoolExamEditor> createState() => _SchoolExamEditorState();
}

class _SchoolExamEditorState extends State<SchoolExamEditor> {
  late String course = widget.existing?.course ?? defaultCourses[1].name;
  late int term = widget.existing?.term ?? widget.term;
  late String kind = widget.existing?.kind ?? 'Yazılı';
  late int no = widget.existing?.no ?? 1;
  late DateTime date = widget.existing?.date ?? DateTime.now();
  late final score = TextEditingController(
      text: widget.existing?.score == null ? '' : fmtScore(widget.existing!.score!).replaceAll(',', '.'));
  late final note = TextEditingController(text: widget.existing?.note ?? '');
  late final Set<String> topics = {...?widget.existing?.topicIds};
  int grade = 11;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final names = courseNames(s);
    final c = courseOf(s, course);
    final sub = c.subjectId == null ? null : s.curriculum.subjectById[c.subjectId];
    final grades = sub == null ? <int>[] : ({for (final u in sub.units) if (u.grade > 0) u.grade}.toList()..sort());
    if (grades.isNotEmpty && !grades.contains(grade)) grade = grades.last;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Sınav / not ekle' : 'Sınavı düzenle'),
        actions: [
          if (widget.existing != null)
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              onPressed: () {
                s.removeSchoolExam(widget.existing!.id);
                Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
            children: [
              DropdownButtonFormField<String>(
                initialValue: course,
                decoration: const InputDecoration(labelText: 'Ders'),
                items: [
                  for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
                  const DropdownMenuItem(value: '__new', child: Text('+ Başka ders…')),
                ],
                onChanged: (v) async {
                  if (v == '__new') {
                    final n = await _askName(context);
                    if (n != null && n.trim().isNotEmpty) setState(() => course = n.trim());
                    return;
                  }
                  if (v != null) setState(() => course = v);
                },
              ),
              const SizedBox(height: 14),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 1, label: Text('1. Dönem')),
                  ButtonSegment(value: 2, label: Text('2. Dönem')),
                ],
                selected: {term},
                onSelectionChanged: (v) => setState(() => term = v.first),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in schoolExamKinds)
                    ChoiceChip(label: Text(k), selected: kind == k, onSelected: (_) => setState(() => kind = k)),
                ],
              ),
              if (s.settings.hasPlotter && isPlotterKind(kind)) ...[
                const SizedBox(height: 12),
                Panel(
                  radius: 14,
                  color: p.accent.withValues(alpha: 0.08),
                  borderColor: p.accent.withValues(alpha: 0.35),
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  onTap: () => showPlotterSheet(context, name: '$course $kind $no', text: note.text),
                  child: Row(
                    children: [
                      Icon(Icons.draw_rounded, color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Plotter\'la yaz: metni hazırla, Plotter Studio\'da el yazısıyla aç ve çizdir.',
                          style: TextStyle(fontSize: 13, height: 1.35, color: p.text),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.faint),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: Stepper2(label: 'Sıra', value: no, min: 1, max: 9, onChanged: (v) => setState(() => no = v))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Panel(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      radius: 14,
                      color: p.cardHi,
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2032),
                        );
                        if (d != null) setState(() => date = d);
                      },
                      child: Row(
                        children: [
                          Icon(Icons.event_rounded, color: p.muted, size: 18),
                          const SizedBox(width: 8),
                          Text(fmtDate(date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: score,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(5)],
                decoration: const InputDecoration(
                  labelText: 'Not (0-100)',
                  hintText: 'Sınav henüz olmadıysa boş bırak',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (widget.existing?.outcomes.isNotEmpty ?? false) ...[
                const SectionTitle('Kazanım bazlı puanlar (OYS)'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(children: [for (final o in widget.existing!.outcomes) OutcomeRow(outcome: o)]),
                ),
              ],
              if (sub != null) ...[
                SectionTitle(
                  'Sınav konuları',
                  trailing: Text('${topics.length} seçili',
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
                if (grades.length > 1)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final g in grades)
                        ChoiceChip(label: Text('$g. Sınıf'), selected: grade == g, onSelected: (_) => setState(() => grade = g)),
                    ],
                  ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.border),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final u in sub.units.where((u) => u.grade == grade)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                          child: Text(u.name.toUpperCase(),
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.faint)),
                        ),
                        for (final t in u.topics)
                          InkWell(
                            onTap: () => setState(() => topics.contains(t.id) ? topics.remove(t.id) : topics.add(t.id)),
                            onLongPress: () => showTopicSheet(context, t),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
                              child: Row(
                                children: [
                                  Icon(
                                    topics.contains(t.id) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                    color: topics.contains(t.id) ? p.accent : p.faint,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 46,
                                    child: Text(t.code,
                                        style: TextStyle(color: sub.color, fontWeight: FontWeight.w800, fontSize: 12)),
                                  ),
                                  Expanded(child: Text(t.name, style: const TextStyle(fontSize: 13.5))),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text('Konuya basılı tutarsan rehberi açılır.', style: TextStyle(color: p.faint, fontSize: 11.5)),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: note,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Not', hintText: 'Hoca ne dedi, hangi sorularda zorlandın…'),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: FilledButton(
            onPressed: () {
              final v = double.tryParse(score.text.replaceAll(',', '.'));
              s.saveSchoolExam(SchoolExam(
                id: widget.existing?.id ?? newId(),
                course: course,
                term: term,
                kind: kind,
                no: no,
                date: date,
                score: v?.clamp(0, 100).toDouble(),
                topicIds: topics.toList(),
                note: note.text.trim(),
                outcomes: widget.existing?.outcomes ?? const [],
              ));
              HapticFeedback.mediumImpact();
              Navigator.pop(context);
            },
            child: const Text('Kaydet'),
          ),
        ),
      ),
    );
  }

  Future<String?> _askName(BuildContext context) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Ders adı'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'ör. Sağlık Bilgisi')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Ekle')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Metinden içe aktarma
// ---------------------------------------------------------------------------

const _sample = '''#ÇAKIR-OKUL
dönem: 1
Matematik | Yazılı 1 | 05.11.2026 | 78 | ayt-mat-11-1-1; ayt-mat-11-1-2
Fizik | Yazılı 1 | 18.12.2026 | - | ayt-fiz-11-1-1; ayt-fiz-11-1-2
Fizik | Performans 1 | 20.11.2026 | 90''';

Future<void> showImportSchoolDialog(BuildContext context) async {
  final ctrl = TextEditingController();
  String? error;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        scrollable: true,
        title: const Text('Notları metinden aktar'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'e-Okul / EBA not ekranının görüntüsünü yapay zekâya gönder; sana bu biçimde metin hazırlasın. '
                'Not yerine "-" yazılan satırlar yaklaşan sınav olarak eklenir.',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                minLines: 6,
                maxLines: 12,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                decoration: InputDecoration(hintText: _sample, errorText: error, errorMaxLines: 3),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              final s = AppScope.read(context);
              try {
                final list = parseSchoolText(s, ctrl.text);
                for (final x in list) {
                  s.mergeSchoolExam(x);
                }
                Navigator.pop(c);
                toast(context, list.isEmpty ? 'Bilgiler güncellendi' : '${list.length} sınav eklendi / güncellendi');
              } on FormatException catch (e) {
                set(() => error = e.message);
              }
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    ),
  );
}


// ---------------------------------------------------------------------------
// OYS raporu (Excel) yükleme
// ---------------------------------------------------------------------------

Future<void> importOysFiles(BuildContext context) async {
  final s = AppScope.read(context);
  List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
  } catch (e) {
    if (context.mounted) toast(context, 'Dosya seçilemedi: $e');
    return;
  }
  if (files.isEmpty || !context.mounted) return;
  final ok = <String>[], bad = <String>[];
  for (final f in files) {
    try {
      final bytes = await f.readAsBytes();
      final x = s.mergeSchoolExam(parseOysReport(s, bytes, fileName: f.name), keepScore: true);
      ok.add('${x.course} ${x.label}');
    } catch (_) {
      bad.add(f.name);
    }
  }
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('${ok.length} rapor okundu'),
      content: Text([
        if (ok.isNotEmpty) ok.join('\n'),
        if (bad.isNotEmpty) '\nOkunamayan: ${bad.join(', ')}',
        '\nKazanım puanları sınavlara eklendi. Zayıf kazanımlar Koç önerilerine düşer.',
      ].join('\n')),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
    ),
  );
}

class OutcomeRow extends StatelessWidget {
  const OutcomeRow({super.key, required this.outcome});
  final Outcome outcome;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final o = outcome;
    final pct = (o.ratio * 100).round();
    final c = o.ratio >= 0.85 ? p.success : (o.ratio >= 0.6 ? p.info : p.danger);
    final topic = o.topicId == null ? null : s.curriculum.topicById[o.topicId!];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(o.name, style: const TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600))),
              const SizedBox(width: 10),
              Text('%$pct', style: TextStyle(color: c, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(child: Bar(value: o.ratio, color: c)),
              const SizedBox(width: 10),
              Text('${fmtScore(o.got)}/${fmtScore(o.max)}', style: TextStyle(color: p.muted, fontSize: 11.5)),
            ],
          ),
          if (topic != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: InkWell(
                onTap: () => showTopicSheet(context, topic),
                child: Tag('Konu: ${topic.name}', color: p.muted, icon: Icons.link_rounded),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Devamsızlık ve diploma notu
// ---------------------------------------------------------------------------

String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final un = s.absentUnexcused, total = s.absentExcused + s.absentUnexcused;
    final unC = un >= 8 ? p.danger : (un >= 5 ? p.accent : p.success);
    final totC = total >= 24 ? p.danger : (total >= 15 ? p.accent : p.success);
    return Panel(
      onTap: () => _editAttendance(context),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_busy_rounded, color: p.muted, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Devamsızlık', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              Icon(Icons.edit_rounded, color: p.faint, size: 16),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _Meter(label: 'Özürsüz', value: un, max: absentUnexcusedLimit, color: unC)),
              const SizedBox(width: 16),
              Expanded(child: _Meter(label: 'Toplam', value: total, max: absentTotalLimit, color: totC)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Özürsüz ${_num((absentUnexcusedLimit - un).clamp(0, 99))} gün, toplam ${_num((absentTotalLimit - total).clamp(0, 99))} gün hakkın kaldı. '
            'Sınırı aşan sınıfta kalır.',
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }

  Future<void> _editAttendance(BuildContext context) async {
    final s = AppScope.read(context);
    final a = TextEditingController(text: _num(s.absentExcused).replaceAll(',', '.'));
    final b = TextEditingController(text: _num(s.absentUnexcused).replaceAll(',', '.'));
    double v(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Devamsızlık (gün)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: a, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Özürlü')),
            const SizedBox(height: 10),
            TextField(controller: b, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Özürsüz')),
            const SizedBox(height: 8),
            const Text('Yarım gün = 0,5', style: TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              s.setAttendance(v(a), v(b));
              Navigator.pop(c);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.label, required this.value, required this.max, required this.color});
  final String label;
  final double value, max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: _num(value), style: TextStyle(color: color)),
            TextSpan(text: ' / ${_num(max)} gün', style: TextStyle(color: p.muted, fontSize: 12.5)),
          ]),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        Text(label, style: TextStyle(color: p.muted, fontSize: 11.5)),
        const SizedBox(height: 5),
        Bar(value: (value / max).clamp(0, 1).toDouble(), color: color),
      ],
    );
  }
}

/// Diploma notu tahmini ve OBP'nin YKS'ye katkısı.
class DiplomaCard extends StatelessWidget {
  const DiplomaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final d = diplomaEstimate(s);
    if (d == null) {
      return Panel(
        onTap: () => _editYears(context),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            Icon(Icons.workspace_premium_rounded, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text('9. ve 10. sınıf yıl sonu ortalamalarını gir; diploma notunu ve OBP\'nin YKS\'ye katkısını hesaplayayım.',
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.4)),
            ),
          ],
        ),
      );
    }
    final if90 = diplomaEstimate(s, future: 90);
    return Panel(
      onTap: () => _editYears(context),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded, color: p.accent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Diploma notu ve OBP (tahmini)',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              Icon(Icons.edit_rounded, color: p.faint, size: 16),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final g in [9, 10, 11, 12]) ...[
                if (g > 9) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Text(d.years[g] == null ? '—' : _num(double.parse(d.years[g]!.toStringAsFixed(1))),
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: (g == 12 && d.assumed12) || (g == 11 && !s.yearAverages.containsKey(11))
                                    ? p.muted
                                    : scoreColor(p, d.years[g]))),
                        Text('$g. sınıf${g == 12 && d.assumed12 ? '*' : ''}${g == 11 && !s.yearAverages.containsKey(11) ? ' (şu an)' : ''}',
                            style: TextStyle(color: p.faint, fontSize: 10.5)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Diploma '),
              TextSpan(text: _num(double.parse(d.diploma.toStringAsFixed(1))), style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: ' → OBP '),
              TextSpan(text: '${d.obp.round()}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: ' → YKS puanına '),
              TextSpan(text: '+${_num(double.parse(d.yksPoints.toStringAsFixed(1)))}', style: TextStyle(fontWeight: FontWeight.w800, color: p.success)),
            ]),
            style: const TextStyle(fontSize: 14),
          ),
          if (if90 != null && if90.yksPoints - d.yksPoints >= 0.5) ...[
            const SizedBox(height: 6),
            Text(
              '11 ve 12\'de 90 ortalama yaparsan: diploma ${_num(double.parse(if90.diploma.toStringAsFixed(1)))}, '
              'YKS\'ye +${_num(double.parse(if90.yksPoints.toStringAsFixed(1)))} '
              '(${_num(double.parse((if90.yksPoints - d.yksPoints).toStringAsFixed(1)))} puan fazla).',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
            ),
          ],
          if (d.assumed12)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('* 12. sınıf, 11 ile aynı varsayıldı. OBP = diploma × 5; katkı OBP × 0,12.',
                  style: TextStyle(color: p.faint, fontSize: 11)),
            ),
        ],
      ),
    );
  }

  Future<void> _editYears(BuildContext context) async {
    final s = AppScope.read(context);
    final ctrls = {
      for (final g in [9, 10, 11, 12])
        g: TextEditingController(text: s.yearAverages[g] == null ? '' : '${s.yearAverages[g]}'),
    };
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Yıl sonu ortalamaları'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final g in [9, 10, 11, 12])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: ctrls[g],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: '$g. sınıf',
                    hintText: g >= 11 ? 'boş: bu yılın notlarından' : null,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              for (final e in ctrls.entries) {
                s.setYearAverage(e.key, double.tryParse(e.value.text.replaceAll(',', '.')));
              }
              Navigator.pop(c);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }
}
