import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../exam_analysis.dart';
import '../fx/files.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'topics.dart' show showTopicSheet;
import 'exam_analysis_screen.dart';
import 'pdf_mark.dart';
import 'report_actions.dart';

/// "22 Ara 14:05"
String fmtStamp(DateTime d) =>
    '${d.day} ${trMonths[d.month - 1].substring(0, 3)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String examTitle(MockExam m) => m.name.isEmpty ? '${m.kind} Denemesi' : m.name;

// ---------------------------------------------------------------------------
// Silme (onaylı, geri alınabilir)
// ---------------------------------------------------------------------------

/// Denemeyi sorar, siler; alttaki "Geri al" ile geri gelir. [pop]: açık ekranı kapat.
Future<bool> confirmDeleteExam(BuildContext context, MockExam m, {bool pop = false}) async {
  final s = AppScope.read(context);
  final p = Palette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Denemeyi sil'),
      content: Text(
        '${m.kind} • ${examTitle(m)}\n${fmtDate(m.date)} • ${fmtNet(m.net)} net\n\n'
        'Netlerin ve işaretlediğin eksik konular bu denemeden çıkar. Yanlış girdiysen silip yeniden ekleyebilirsin.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: p.danger),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Sil'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final copy = MockExam.fromJson(m.toJson()..['id'] = newId());
  final messenger = ScaffoldMessenger.of(context);
  s.removeMockExam(m.id);
  HapticFeedback.mediumImpact();
  if (pop) Navigator.of(context).pop();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('${examTitle(m)} silindi'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Geri al', onPressed: () => s.restoreMockExam(copy)),
      ),
    );
  return true;
}

/// Kartın "⋮" menüsü: düzenle, dosyalar, sil.
class ExamMenuButton extends StatelessWidget {
  const ExamMenuButton({super.key, required this.exam, required this.onEdit});
  final MockExam exam;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Seçenekler',
      icon: Icon(Icons.more_vert_rounded, color: p.muted),
      onSelected: (v) {
        switch (v) {
          case 'edit':
            onEdit();
          case 'files':
            showExamFilesSheet(context, exam);
          case 'mark':
            openPdfMark(context, key: exam.fileKey);
          case 'pdf':
            shareExamReport(context, exam: exam);
          case 'del':
            confirmDeleteExam(context, exam);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_rounded), title: Text('Düzenle'))),
        const PopupMenuItem(
          value: 'files',
          child: ListTile(leading: Icon(Icons.attach_file_rounded), title: Text('PDF / video çözüm')),
        ),
        if (examPdfMarkable(exam))
          const PopupMenuItem(
            value: 'mark',
            child: ListTile(leading: Icon(Icons.border_color_rounded), title: Text('Kitapçığı işaretle')),
          ),
        const PopupMenuItem(
          value: 'pdf',
          child: ListTile(leading: Icon(Icons.picture_as_pdf_rounded), title: Text('Analiz kâğıdı (PDF)')),
        ),
        PopupMenuItem(
          value: 'del',
          child: ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: p.danger),
            title: Text('Sil', style: TextStyle(color: p.danger)),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tarihçe
// ---------------------------------------------------------------------------

Future<void> showExamHistory(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(state: AppScope.read(context), child: const _HistorySheet()),
);

class _HistorySheet extends StatelessWidget {
  const _HistorySheet();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    DateTime when(MockExam m) => m.addedAt ?? m.date;
    final list = [...s.mockExams]..sort((a, b) => when(b).compareTo(when(a)));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, ctrl) => ListView(
        controller: ctrl,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Deneme tarihçesi', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Ne zaman ne girdin: en yeni üstte. Yanlış girdiğini buradan silebilirsin.',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          if (list.isEmpty)
            Text('Henüz deneme girmedin.', style: TextStyle(color: p.muted))
          else
            for (final m in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  radius: 14,
                  onTap: () {
                    Navigator.pop(context);
                    openExamAnalysis(context, m.id);
                  },
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: (m.kind == 'TYT' ? p.info : const Color(0xFFA78BFA)).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          m.kind,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                            color: m.kind == 'TYT' ? p.info : const Color(0xFFA78BFA),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              examTitle(m),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              [
                                'Sınav ${fmtDateShort(m.date)}',
                                m.addedAt == null ? 'giriş tarihi yok' : 'girildi ${fmtStamp(m.addedAt!)}',
                                if (m.editedAt != null) 'düzenlendi ${fmtStamp(m.editedAt!)}',
                              ].join(' • '),
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text('${fmtNet(m.net)} net', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                      IconButton(
                        tooltip: 'Sil',
                        icon: Icon(Icons.delete_outline_rounded, color: p.danger, size: 20),
                        onPressed: () => confirmDeleteExam(context, m),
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
// Sınav PDF'i ve video çözüm
// ---------------------------------------------------------------------------

Future<void> _openLink(BuildContext context, String url) async {
  var u = url.trim();
  if (!u.contains('://')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  final ok = uri != null && await launchUrl(uri, webOnlyWindowName: '_blank');
  if (!ok && context.mounted) toast(context, 'Bağlantı açılamadı');
}

Future<void> openExamPdf(BuildContext context, MockExam m) async {
  if (m.fileKey != null) {
    final ok = await fileOpen(m.fileKey!);
    if (ok || !context.mounted) return;
    if (m.pdfUrl.isEmpty) {
      toast(context, 'Dosya bu cihazda yok (başka cihazda eklenmiş olabilir). Yeniden ekleyebilirsin.');
      return;
    }
  }
  if (m.pdfUrl.isNotEmpty && context.mounted) await _openLink(context, m.pdfUrl);
}

/// Analiz ekranındaki "Sınav dosyaları" kutusu.
class ExamFilesPanel extends StatelessWidget {
  const ExamFilesPanel({super.key, required this.exam});
  final MockExam exam;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = exam;
    final hasPdf = m.fileKey != null || m.pdfUrl.isNotEmpty;
    final hasVideo = m.videoUrl.isNotEmpty;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Sınav kitapçığı ve çözüm', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              TextButton.icon(
                onPressed: () => showExamFilesSheet(context, m),
                icon: Icon(hasPdf || hasVideo ? Icons.edit_rounded : Icons.add_rounded, size: 18),
                label: Text(hasPdf || hasVideo ? 'Değiştir' : 'Ekle'),
              ),
            ],
          ),
          if (!hasPdf && !hasVideo)
            Text(
              'Sınavın PDF\'ini ve video çözümünü ekle; yanlışlarına dönerken tek dokunuşla aç.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasPdf)
                  FilledButton.tonalIcon(
                    onPressed: () => openExamPdf(context, m),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text(m.fileName ?? 'Sınav PDF\'i'),
                  ),
                if (examPdfMarkable(m))
                  FilledButton.tonalIcon(
                    onPressed: () => openPdfMark(context, key: m.fileKey),
                    icon: const Icon(Icons.border_color_rounded, size: 18),
                    label: const Text('Vurgula, altını çiz'),
                  ),
                if (hasVideo)
                  FilledButton.tonalIcon(
                    onPressed: () => _openLink(context, m.videoUrl),
                    icon: const Icon(Icons.play_circle_rounded, size: 18),
                    label: const Text('Video çözüm'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

Future<void> showExamFilesSheet(BuildContext context, MockExam m) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (_) => AppScope(
    state: AppScope.read(context),
    child: _FilesSheet(exam: m),
  ),
);

class _FilesSheet extends StatefulWidget {
  const _FilesSheet({required this.exam});
  final MockExam exam;

  @override
  State<_FilesSheet> createState() => _FilesSheetState();
}

class _FilesSheetState extends State<_FilesSheet> {
  late final pdf = TextEditingController(text: widget.exam.pdfUrl);
  late final video = TextEditingController(text: widget.exam.videoUrl);
  bool busy = false;

  @override
  void dispose() {
    pdf.dispose();
    video.dispose();
    super.dispose();
  }

  Future<void> _pick(AppState s) async {
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'heic']);
    } catch (e) {
      if (mounted) toast(context, 'Dosya seçilemedi: $e');
      return;
    }
    if (files.isEmpty || !mounted) return;
    setState(() => busy = true);
    final f = files.first;
    final m = widget.exam;
    final key = 'exam-${newId()}';
    var ok = false;
    try {
      ok = await filePut(key, await f.readAsBytes(), f.name);
    } catch (_) {}
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      toast(context, 'Dosya kaydedilemedi. Bağlantı (link) olarak ekleyebilirsin.');
      return;
    }
    final old = m.fileKey;
    m
      ..fileKey = key
      ..fileName = f.name;
    s.updateMockExam(m);
    if (old != null) fileRemove(old);
    toast(context, '${f.name} eklendi');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final m = widget.exam;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Sınav PDF\'i ve video çözüm', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                '${m.kind} • ${examTitle(m)}',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Text('Sınav kitapçığı', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              if (m.fileKey != null)
                Panel(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  radius: 14,
                  child: Row(
                    children: [
                      Icon(Icons.picture_as_pdf_rounded, color: p.danger),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(m.fileName ?? 'Dosya', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (examPdfMarkable(m))
                        IconButton(
                          tooltip: 'Vurgula, altını çiz',
                          icon: const Icon(Icons.border_color_rounded, size: 20),
                          onPressed: () => openPdfMark(context, key: m.fileKey),
                        ),
                      IconButton(
                        tooltip: 'Aç',
                        icon: const Icon(Icons.open_in_new_rounded, size: 20),
                        onPressed: () => openExamPdf(context, m),
                      ),
                      IconButton(
                        tooltip: 'Kaldır',
                        icon: Icon(Icons.close_rounded, size: 20, color: p.faint),
                        onPressed: () {
                          fileRemove(m.fileKey!);
                          m
                            ..fileKey = null
                            ..fileName = null;
                          s.updateMockExam(m);
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              if (filesSupported()) ...[
                if (m.fileKey != null) const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _pick(s),
                  icon: busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text(m.fileKey == null ? 'Cihazdan PDF / fotoğraf seç' : 'Başka dosya seç'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Dosya bu cihazda saklanır. Diğer cihazında da açılsın istiyorsan aşağıya link ekle (Drive, kurum sitesi).',
                  style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.35),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: pdf,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Sınav PDF linki (isteğe bağlı)',
                  hintText: 'https://drive.google.com/…',
                  prefixIcon: Icon(Icons.link_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Text('Video çözüm', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              TextField(
                controller: video,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Video çözüm linki',
                  hintText: 'https://youtube.com/…',
                  prefixIcon: Icon(Icons.play_circle_outline_rounded),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  m
                    ..pdfUrl = pdf.text.trim()
                    ..videoUrl = video.text.trim();
                  s.updateMockExam(m);
                  Navigator.pop(context);
                  toast(context, 'Kaydedildi');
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

// ---------------------------------------------------------------------------
// Sert uyarılar (denemeleri kıyaslar)
// ---------------------------------------------------------------------------

class ExamWarningsPanel extends StatelessWidget {
  const ExamWarningsPanel({super.key, required this.exam, this.limit});
  final MockExam exam;

  /// Verilirse her grupta en fazla bu kadar konu gösterilir (özet görünüm).
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final all = examWarnings(s, exam);
    if (all.isEmpty) return const SizedBox.shrink();
    const orange = Color(0xFFF59E0B);
    final by = <WarnGroup, List<ExamWarning>>{};
    for (final w in all) {
      by.putIfAbsent(w.group == WarnGroup.recovered ? WarnGroup.closed : w.group, () => []).add(w);
    }
    final open = all.where((w) => w.topicId != null && w.level != WarnLevel.good).length;
    final harsh = all.any((w) => w.level == WarnLevel.harsh);
    final tone = harsh ? p.danger : open > 0 ? orange : p.success;
    final idleDays = (by[WarnGroup.idle] ?? const []).fold<int>(0, (a, w) => w.days > a ? w.days : a);
    final groups = <(WarnGroup, String, String, Color)>[
      (WarnGroup.repeatIdle, 'Yine kaçtı, arada hiç çalışmadın', 'Tesadüf değil: önce bunlar.', p.danger),
      (WarnGroup.idle, 'Denemeden beri hiç dokunmadın', idleDays > 0 ? '$idleDays gündür bekliyor.' : '', p.danger),
      (WarnGroup.repeatStudied, 'Çalıştın ama yine kaçtı', 'Konu tekrarı + en az 40 soru.', orange),
      (WarnGroup.fresh, 'Yeni kaçanlar', 'Bu hafta kapatırsan bir dahakine gitmez.', orange),
      (WarnGroup.studying, 'Başladın, bitirmen lazım', '', p.info),
      (WarnGroup.closed, 'Toparladıkların', '', p.success),
    ];
    final na = by[WarnGroup.noAnalysis]?.first;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      color: tone.withValues(alpha: 0.07),
      borderColor: tone.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(harsh ? Icons.report_rounded : open > 0 ? Icons.warning_amber_rounded : Icons.verified_rounded, color: tone, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                open > 0 ? '$open konu hâlâ açık' : 'Toparlamışsın',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: tone),
              ),
            ),
            Text(fmtDateShort(exam.date), style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
          if (na != null) ...[
            const SizedBox(height: 8),
            Text(
              'Analiz yapılmamış: ${na.count} soru kaçtı ama konuları işaretlenmemiş. Düzenle\'den işaretle.',
              style: TextStyle(color: p.danger, fontSize: 13, fontWeight: FontWeight.w700, height: 1.35),
            ),
          ],
          for (final (g, title, hint, c) in groups)
            if (by[g] != null) _WarnGroupRow(items: by[g]!, title: title, hint: hint, color: c, limit: limit),
        ],
      ),
    );
  }
}

class _WarnGroupRow extends StatelessWidget {
  const _WarnGroupRow({required this.items, required this.title, required this.hint, required this.color, this.limit});
  final List<ExamWarning> items;
  final String title, hint;
  final Color color;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final shown = limit == null ? items : items.take(limit!).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Flexible(child: Text('$title (${items.length})', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: color))),
        ]),
        if (hint.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 15, top: 1),
            child: Text(hint, style: TextStyle(color: p.muted, fontSize: 12)),
          ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final w in shown)
            if (s.curriculum.topicById[w.topicId] case final t?)
              InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => showTopicSheet(context, t),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    w.count > 0 ? '${t.name} · ${w.count}' : t.name,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.text),
                  ),
                ),
              ),
          if (shown.length < items.length)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Text('+${items.length - shown.length}', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
        ]),
      ]),
    );
  }
}

/// Bu denemenin konu yüzdelerine etkisi: kaçan konular ne kadar düştü, TYT/AYT geneli ne oldu.
class ExamMasteryImpact extends StatelessWidget {
  const ExamMasteryImpact({super.key, required this.exam});
  final MockExam exam;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final rows = <(Topic, double, double, double)>[];
    for (final id in exam.missed.keys) {
      final t = s.curriculum.topicById[id];
      if (t == null) continue;
      final hit = s.examHit(id);
      rows.add((t, s.baseMasteryOf(t), s.masteryOf(t), hit.byExam[exam.id] ?? 0));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    rows.sort((a, b) => (b.$2 - b.$3).compareTo(a.$2 - a.$3));
    final et = s.curriculum.exams.where((e) => e.id.toUpperCase() == exam.kind).firstOrNull;
    double? base, now;
    if (et != null) {
      var b = 0.0, n = 0.0, c = 0;
      for (final sb in s.visibleSubjects(et)) {
        for (final t in sb.topics) {
          b += s.baseMasteryOf(t);
          n += s.masteryOf(t);
          c++;
        }
      }
      if (c > 0) {
        base = b / c;
        now = n / c;
      }
    }
    final zero = rows.where((r) => r.$2 == 0).length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.trending_down_rounded, color: p.danger, size: 20),
            const SizedBox(width: 8),
            const Expanded(child: Text('Konu yüzdelerin güncellendi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          ]),
          const SizedBox(height: 4),
          Text(
            'Kendini iyi saydığın konu denemede kaçınca yüzdesi kademeli düşer. Konuya soru ve süre girdikçe geri yükselir.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
          ),
          if (base != null && now != null && base - now >= 0.001) ...[
            const SizedBox(height: 10),
            Text(
              '${exam.kind} geneli: %${(base * 100).toStringAsFixed(1).replaceAll('.', ',')} → %${(now * 100).toStringAsFixed(1).replaceAll('.', ',')}',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: p.danger),
            ),
          ],
          const SizedBox(height: 8),
          for (final (t, b, n, pen) in rows)
            if (b > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Expanded(child: Text(t.name, style: const TextStyle(fontSize: 13.5))),
                  Text('%${(b * 100).round()}', style: TextStyle(color: p.muted, fontSize: 13, decoration: TextDecoration.lineThrough)),
                  const SizedBox(width: 6),
                  Text('%${(n * 100).round()}', style: TextStyle(color: masteryColorOf(n, p), fontWeight: FontWeight.w800, fontSize: 13.5)),
                  if (pen > 0)
                    SizedBox(
                      width: 54,
                      child: Text('bu: −%${(pen * 100).round()}', textAlign: TextAlign.right, style: TextStyle(color: p.danger, fontSize: 11.5)),
                    ),
                ]),
              ),
          if (zero > 0)
            Text(
              '$zero konu zaten %0\'dı (hiç çalışılmamış): düşecek yüzde yok, önce konuyu çalış.',
              style: TextStyle(color: p.faint, fontSize: 12, height: 1.35),
            ),
        ],
      ),
    );
  }
}

Color masteryColorOf(double m, Palette p) => m >= 0.7
    ? p.success
    : m >= 0.4
        ? const Color(0xFFF59E0B)
        : p.danger;
