import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fx/soru.dart';
import '../sheet.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart' show planWeekStart;
import '../widgets/common.dart';
import 'solve_screen.dart' show showGeminiKeySheet;

void openSheetScreen(BuildContext context, {DateTime? week}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SheetScreen(week: week)));

String _range(DateTime start) {
  final e = addDays(start, 6);
  return start.month == e.month
      ? '${start.day}–${e.day} ${trMonthsShort[e.month - 1]}'
      : '${start.day} ${trMonthsShort[start.month - 1]} – ${e.day} ${trMonthsShort[e.month - 1]}';
}

/// Dershane çizelgesi: hafta hafta "fiş", gün gün işaretleme, ekstralar.
class SheetScreen extends StatefulWidget {
  const SheetScreen({super.key, this.week});
  final DateTime? week;

  @override
  State<SheetScreen> createState() => _SheetScreenState();
}

class _SheetScreenState extends State<SheetScreen> {
  late DateTime week;
  late final TextEditingController note;
  late final AppState st;
  Timer? _noteTimer;

  @override
  void initState() {
    super.initState();
    st = AppScope.read(context);
    week = widget.week ?? st.currentSheet?.start ?? defaultSheetWeek(null, st.settings.planDay);
    note = TextEditingController(text: st.sheetFor(week)?.note ?? '');
  }

  @override
  void dispose() {
    // Kapanırken ağaç kilitli: kaydı bir sonraki tura bırak.
    if (_noteTimer?.isActive ?? false) {
      _noteTimer!.cancel();
      final w = st.sheetFor(week), text = note.text;
      if (w != null && w.note != text) {
        Future.microtask(() {
          w.note = text;
          st.saveSheet(w);
        });
      }
    }
    note.dispose();
    super.dispose();
  }

  void _noteChanged(String _) {
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(milliseconds: 700), _saveNote);
  }

  void _saveNote() {
    _noteTimer?.cancel();
    final w = st.sheetFor(week);
    if (w != null && w.note != note.text) {
      w.note = note.text;
      st.saveSheet(w);
    }
  }

  void _setWeek(DateTime w) {
    _saveNote();
    setState(() {
      week = w;
      note.text = st.sheetFor(w)?.note ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = s.sheetFor(week);
    final thisMon = planWeekStart(s, today()); // bu haftanın ilk günü (hafta başı ayarı)
    final weeks = <DateTime>{
      addDays(thisMon, -7),
      thisMon,
      addDays(thisMon, 7),
      for (final x in s.sheets) x.start,
    }.toList()..sort();
    final rep = w == null ? null : sheetReport(s, w);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Haftalık çizelge'),
        actions: [
          if (w != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') _edit(context, w);
                if (v == 'photo') _edit(context, w, photo: true);
                if (v == 'del') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Bu haftanın çizelgesi silinsin mi?'),
                      content: const Text('Çalışma kayıtların silinmez.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
                      ],
                    ),
                  );
                  if (ok == true) s.removeSheet(w.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Yazarak düzenle')),
                PopupMenuItem(value: 'photo', child: Text('Fotoğraftan yeniden oku')),
                PopupMenuItem(value: 'del', child: Text('Çizelgeyi sil')),
              ],
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final x in weeks)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(
                            '${sameDay(x, thisMon)
                                ? 'Bu hafta'
                                : sameDay(x, addDays(thisMon, 7))
                                ? 'Gelecek hafta'
                                : _range(x)}'
                            '${s.sheetFor(x) != null ? ' ✓' : ''}',
                          ),
                          selected: sameDay(x, week),
                          onSelected: (_) => _setWeek(x),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (w == null)
                _empty(context)
              else ...[
                _Summary(sheet: w, report: rep!, onEdit: () => _edit(context, w)),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, box) {
                    final cols = box.maxWidth >= 900 ? 3 : (box.maxWidth >= 540 ? 2 : 1);
                    final days = [
                      for (var d = 0; d < 7; d++)
                        if (cols > 1 || w.itemsOn(d).isNotEmpty || sameDay(addDays(w.start, d), today())) d,
                    ];
                    final cw = (box.maxWidth - 10 * (cols - 1)) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final d in days)
                          SizedBox(
                            width: cw,
                            child: _DayCard(sheet: w, day: d, report: rep),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                const SizedBox(height: 4),
                _ExtraPanel(report: rep),
                const SectionTitle('Değerlendirmeler ve notlar', padding: EdgeInsets.fromLTRB(0, 18, 0, 8)),
                TextField(
                  controller: note,
                  minLines: 2,
                  maxLines: 6,
                  onChanged: _noteChanged,
                  onEditingComplete: _saveNote,
                  decoration: const InputDecoration(hintText: 'Hocanın notu, zorlandığın yerler, gelecek hafta için…'),
                ),
                const SizedBox(height: 10),
                Text(
                  'Çizelgedeki işler kronometre ve günlük kayıtlarından kendiliğinden ilerler (1 test ≈ $questionsPerTest soru). '
                  'Dokunarak elle de "yaptım" diyebilirsin. Çizelgede olmayan ya da hedefin üstünde yaptıkların "ekstra" sayılır.',
                  style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.fact_check_rounded, size: 40, color: p.accent),
          const SizedBox(height: 8),
          Text(
            '${_range(week)} için çizelge yok',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          const SizedBox(height: 6),
          Text(
            'Dershanenin verdiği haftalık plan kağıdının fotoğrafını yükle ya da yazarak gir. '
            'Çizelge senin "fişin" olur: her gün ne yapacağını görürsün, yaptıkça işaretlenir; fazlası ekstra sayılır.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => _edit(context, null, photo: true),
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('Fotoğrafını yükle'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Yazarak gir'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WeekSheet? w, {bool photo = false}) async {
    final saved = await showSheetEditor(context, start: week, old: w, readPhoto: photo);
    if (saved != null && mounted) setState(() {});
  }
}

// ---------------------------------------------------------------------------

class _Summary extends StatelessWidget {
  const _Summary({required this.sheet, required this.report, required this.onEdit});
  final WeekSheet sheet;
  final SheetReport report;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final pct = (report.pct * 100).round();
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _range(sheet.start),
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                    Text(
                      'Plan %$pct • ${report.doneCount}/${sheet.items.length} iş',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 5; i++)
                        Icon(
                          i < report.stars ? Icons.star_rounded : Icons.star_outline_rounded,
                          size: 20,
                          color: i < report.stars ? const Color(0xFFF59E0B) : p.faint,
                        ),
                    ],
                  ),
                  Text('Haftalık performans', style: TextStyle(color: p.muted, fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Bar(value: report.pct, color: p.accent),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.add_circle_rounded, size: 16, color: p.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  report.extras.isEmpty
                      ? 'Henüz ekstra yok'
                      : 'Ekstra: ${fmtMinutes(report.extraMinutes)}${report.extraQuestions > 0 ? ' • ${report.extraQuestions} soru' : ''}',
                  style: TextStyle(color: p.success, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Düzenle'),
              ),
            ],
          ),
          if (sheet.goals.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('Hedefler: ${sheet.goals}', style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          ],
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.sheet, required this.day, required this.report});
  final WeekSheet sheet;
  final int day;
  final SheetReport report;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final date = addDays(sheet.start, day);
    final isToday = sameDay(date, today());
    final past = date.isBefore(today());
    final items = sheet.itemsOn(day);
    final done = items.where((x) => report.items[x.id]?.done ?? false).length;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isToday ? p.accent : p.border, width: isToday ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                sheetDayName(sheet, day),
                style: TextStyle(fontWeight: FontWeight.w800, color: isToday ? p.accent : p.text),
              ),
              const SizedBox(width: 6),
              Text(
                '${date.day} ${trMonthsShort[date.month - 1]}${isToday ? ' • bugün' : ''}',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
              const Spacer(),
              if (items.isNotEmpty)
                Text(
                  '$done/${items.length}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: done == items.length ? p.success : (past ? p.danger : p.muted),
                  ),
                ),
            ],
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Bu güne iş yazılmamış', style: TextStyle(color: p.faint, fontSize: 12.5)),
            ),
          for (final x in items)
            _ItemRow(
              sheet: sheet,
              item: x,
              prog: report.items[x.id]!,
              past: past,
              onToggle: () {
                HapticFeedback.selectionClick();
                s.toggleSheetItem(sheet, x);
              },
            ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.sheet,
    required this.item,
    required this.prog,
    required this.past,
    required this.onToggle,
  });
  final WeekSheet sheet;
  final SheetItem item;
  final ItemProgress prog;
  final bool past;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final sub = item.subjectId == null ? null : s.curriculum.subjectById[item.subjectId];
    final c = sub?.color ?? p.accent;
    final done = prog.done;
    final topic = item.topicId == null ? null : s.curriculum.topicById[item.topicId];
    final detail = prog.manual
        ? 'Elle işaretledin'
        : prog.byMinutes
        ? (prog.minutes > 0
              ? '${prog.minutes}/${prog.targetMin} dk'
              : (item.kind == SheetKind.other ? 'Dokun: yaptım' : 'Kayıt bekleniyor'))
        : (prog.got > 0 ? '${prog.got}/${prog.target} soru' : '${prog.target} soru • kayıt bekleniyor');
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: prog.frac,
                    strokeWidth: 3,
                    color: done ? p.success : c,
                    backgroundColor: p.border,
                  ),
                  if (done) Icon(Icons.check_rounded, size: 16, color: p.success),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: done ? p.muted : p.text,
                      decoration: done ? TextDecoration.lineThrough : null,
                      decorationColor: p.faint,
                    ),
                  ),
                  Text(
                    [if (topic != null) topic.name, detail].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: !done && past ? p.danger : p.faint, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtraPanel extends StatelessWidget {
  const _ExtraPanel({required this.report});
  final SheetReport report;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    if (report.extras.isEmpty) return const SizedBox.shrink();
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.add_circle_rounded, color: p.success, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Ekstra yaptıkların', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              Text(
                '${fmtMinutes(report.extraMinutes)} • ${report.extraQuestions} soru',
                style: TextStyle(color: p.success, fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final e in report.extras)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 28,
                    decoration: BoxDecoration(
                      color: s.curriculum.subjectById[e.subjectId]?.color ?? p.muted,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        Text(
                          e.inSheet ? 'Çizelgedeki hedefin üstünde' : 'Çizelgede yoktu',
                          style: TextStyle(color: p.faint, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    [if (e.minutes > 0) fmtMinutes(e.minutes), if (e.questions > 0) '${e.questions} soru'].join(' • '),
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Düzenleyici: metin + fotoğraftan okuma
// ---------------------------------------------------------------------------

Future<WeekSheet?> showSheetEditor(
  BuildContext context, {
  required DateTime start,
  WeekSheet? old,
  bool readPhoto = false,
}) {
  return showModalBottomSheet<WeekSheet>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AppScope(
      state: AppScope.read(context),
      child: _Editor(start: start, old: old, readPhoto: readPhoto),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.start, this.old, this.readPhoto = false});
  final DateTime start;
  final WeekSheet? old;
  final bool readPhoto;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final TextEditingController text;
  late DateTime start = widget.start;
  bool busy = false;
  String info = '';

  @override
  void initState() {
    super.initState();
    text = TextEditingController(
      text: widget.old != null
          ? sheetToText(widget.old!)
          : 'Hedefler: \n\nPazartesi:\n- 20 paragraf\n- \n\nSalı:\n- 20 paragraf\n- ',
    );
    if (widget.readPhoto) WidgetsBinding.instance.addPostFrameCallback((_) => _photo());
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _photo() async {
    if (!soruSupported()) {
      toast(context, 'Fotoğraftan okuma tarayıcıda çalışır (Safari / Chrome).');
      return;
    }
    if (!soruHasKey()) {
      final how = await showGeminiKeySheet(context, purpose: 'Çizelgeyi okumak');
      if (!mounted || how == null) return;
      if (how == 'paste') {
        await Clipboard.setData(ClipboardData(text: sheetPhotoPrompt()));
        if (!mounted) return;
        setState(
          () => info = 'İstem kopyalandı. Gemini\'yi aç, çizelgenin fotoğrafını ekle, istemi yapıştır; gelen metnin tamamını aşağıdaki kutuya yapıştır.',
        );
        launchUrl(Uri.parse('https://gemini.google.com/app'), mode: LaunchMode.externalApplication);
        return;
      }
    }
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(type: FileType.image);
    } catch (e) {
      if (mounted) toast(context, 'Fotoğraf seçilemedi: $e');
      return;
    }
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    final lower = f.name.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
        ? 'image/webp'
        : 'image/jpeg';
    setState(() {
      busy = true;
      info = 'Çizelge okunuyor… (10–30 sn)';
    });
    final bytes = await f.readAsBytes();
    final res = await soruGemini(sheetPhotoPrompt(), 'data:$mime;base64,${base64Encode(bytes)}');
    if (!mounted) return;
    final j = jsonDecode(res) as Map<String, dynamic>;
    setState(() {
      busy = false;
      if (j['error'] != null) {
        if (j['error'] == 'badkey') soruClearKey();
        info = switch (j['error']) {
          'badkey' => 'Gemini anahtarı geçersiz görünüyor. Yeniden dene.',
          'quota' => 'Gemini\'nin ücretsiz kotası doldu. Biraz sonra dene ya da yazarak gir.',
          'net' => 'İnternet bağlantısı yok gibi.',
          _ => 'Okunamadı (${j['status'] ?? j['error']}). Yazarak girebilirsin.',
        };
      } else {
        var t = (j['text'] as String).trim();
        final fence = RegExp(r'```(?:\w+)?\s*([\s\S]*?)```').firstMatch(t);
        if (fence != null) t = fence.group(1)!.trim();
        text.text = t;
        info = 'Okundu. Kontrol et, yanlış okunan yeri düzelt, sonra Kaydet.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final preview = parseSheetText(text.text, s, start: start, old: widget.old);
    final perDay = [for (var d = 0; d < 7; d++) preview.itemsOn(d).length];
    final unmatched = preview.items.where((x) => x.kind == SheetKind.topic && x.topicId == null).length;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Çizelge • ${_range(start)}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                ),
                IconButton(
                  tooltip: 'Önceki hafta',
                  onPressed: () => setState(() => start = addDays(start, -7)),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  tooltip: 'Sonraki hafta',
                  onPressed: () => setState(() => start = addDays(start, 7)),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : _photo,
                      icon: busy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.photo_camera_rounded, size: 18),
                      label: const Text('Fotoğraftan oku'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: sheetPhotoPrompt()));
                        if (context.mounted) {
                          toast(context, 'İstem kopyalandı: Gemini\'ye fotoğrafla birlikte yapıştır');
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Anahtarsız: istemi kopyala'),
                    ),
                  ],
                ),
                if (info.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: p.info.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(info, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: text,
                  minLines: 12,
                  maxLines: 40,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14, height: 1.45),
                  decoration: const InputDecoration(
                    hintText: 'Pazartesi:\n- 20 paragraf\n- Fizik → Newton konu tekrarı, 3 test',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${preview.items.length} iş bulundu: ${[for (var d = 0; d < 7; d++)
                    if (perDay[d] > 0) '${sheetDayName(preview, d).substring(0, 3)} ${perDay[d]}'].join(' • ')}'
                  '${unmatched > 0 ? '\n$unmatched işin konusu tanınmadı (yine de çizelgede durur, elle işaretlersin).' : ''}',
                  style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 6),
                Text(
                  'Biçim: gün adı ve iki nokta, altına her iş ayrı satırda. "3 test", "20 paragraf", "video", "tekrar" yazabilirsin.',
                  style: TextStyle(color: p.faint, fontSize: 12),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
              child: Row(
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: preview.items.isEmpty
                        ? null
                        : () {
                            final old = widget.old != null && sameDay(widget.old!.start, start)
                                ? widget.old
                                : s.sheetFor(start);
                            final w = parseSheetText(text.text, s, start: start, old: old);
                            s.saveSheet(w);
                            Navigator.pop(context, w);
                            toast(context, 'Çizelge kaydedildi • ${w.items.length} iş');
                          },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Kaydet'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bugün kartı
// ---------------------------------------------------------------------------

/// Bugün ekranı: çizelgende bugün ne var, ne kadarı bitti.
class SheetTodayCard extends StatelessWidget {
  const SheetTodayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final w = s.currentSheet;
    if (w == null) {
      return Panel(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Icon(Icons.fact_check_rounded, color: p.accent),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Dershanenin haftalık çizelgesini ekle', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            TextButton(onPressed: () => openSheetScreen(context), child: const Text('Ekle')),
          ],
        ),
      );
    }
    final t0 = today();
    final rep = sheetReport(s, w);
    final started = w.contains(t0);
    final day = started ? daysBetween(w.start, t0) : 0;
    final items = w.itemsOn(day);
    final done = items.where((x) => rep.items[x.id]?.done ?? false).length;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => openSheetScreen(context, week: w.start),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.fact_check_rounded, color: p.accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    started
                        ? 'Çizelgende bugün • $done/${items.length}'
                        : '${sheetDayName(w, 0)} başlıyor • ${items.length} iş',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                Text(
                  'Hafta %${(rep.pct * 100).round()}',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
                Icon(Icons.chevron_right_rounded, color: p.faint),
              ],
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Bugüne çizelgede iş yok; ne yaparsan ekstra.',
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ),
            for (final x in items)
              _ItemRow(
                sheet: w,
                item: x,
                prog: rep.items[x.id]!,
                past: false,
                onToggle: () {
                  HapticFeedback.selectionClick();
                  s.toggleSheetItem(w, x);
                },
              ),
            if (rep.extras.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Text(
                  '+ Bu hafta ekstra: ${fmtMinutes(rep.extraMinutes)}${rep.extraQuestions > 0 ? ' • ${rep.extraQuestions} soru' : ''}',
                  style: TextStyle(color: p.success, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
