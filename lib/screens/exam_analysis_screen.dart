import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'report_actions.dart';
import 'fresh_start.dart' show confirmResetBacklog;
import '../exam_analysis.dart';
import '../goal.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'exam_files.dart';
import 'exams.dart';
import 'topics.dart';

void openExamAnalysis(BuildContext context, String examId) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExamAnalysisScreen(examId: examId)));
}

Color levelColor(Palette p, SectionLevel l) => switch (l) {
  SectionLevel.base => p.danger,
  SectionLevel.mid => p.accent,
  SectionLevel.good => p.info,
  SectionLevel.top => p.success,
};

String _h(double h) => h < 1 ? '${(h * 60).round()} dk' : '${h.toStringAsFixed(1).replaceAll('.', ',')} sa';

/// Tek bir denemenin analizi: bölümler, kaynak önerisi, eksik konular, yorum.
class ExamAnalysisScreen extends StatelessWidget {
  const ExamAnalysisScreen({super.key, required this.examId});
  final String examId;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final exam = s.mockExams.where((m) => m.id == examId).firstOrNull;
    if (exam == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Deneme bulunamadı')),
      );
    }
    final a = analyzeExam(s, exam);
    final color = exam.kind == 'TYT' ? p.info : const Color(0xFFA78BFA);

    return Scaffold(
      appBar: AppBar(
        title: Text(exam.name.isEmpty ? '${exam.kind} Denemesi' : exam.name),
        actions: [
          TextButton.icon(
            onPressed: () => openExamEditor(context, kind: exam.kind, existing: exam),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Düzenle'),
          ),
          IconButton(
            tooltip: 'Sil',
            icon: Icon(Icons.delete_outline_rounded, color: p.danger),
            onPressed: () => confirmDeleteExam(context, exam, pop: true),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              // Özet
              Panel(
                gradient: LinearGradient(
                  colors: [color.withValues(alpha: 0.18), p.card],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${exam.kind} • ${fmtDate(exam.date)}',
                            style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                          ),
                          Text(
                            fmtNet(exam.net),
                            style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, letterSpacing: -1.5),
                          ),
                          Text('net / ${a.total} soru', style: TextStyle(color: p.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    if (a.prevNet != null)
                      Tag(
                        '${exam.net - a.prevNet! >= 0 ? '+' : ''}${fmtNet(exam.net - a.prevNet!)} önceki',
                        color: exam.net >= a.prevNet! ? p.success : p.danger,
                        icon: exam.net >= a.prevNet! ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              ReportButtons(exam: exam),
              const SizedBox(height: 12),
              ExamWarningsPanel(exam: exam),
              const SizedBox(height: 12),
              ExamMasteryImpact(exam: exam),
              const SizedBox(height: 12),
              ExamFilesPanel(exam: exam),

              // Genel yorum
              const SectionTitle('Genel yorum'),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in a.comments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Icon(Icons.circle, size: 6, color: p.accent),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(c, style: const TextStyle(height: 1.5, fontSize: 14))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // Kapatırsan ne kazanırsın
              if (a.gaps.isNotEmpty) ...[
                const SectionTitle('Eksiklerini kapatırsan'),
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                        label: 'Süre',
                        value: _h(a.totalHours),
                        icon: Icons.schedule_rounded,
                        color: p.info,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Kapanış',
                        value: '${a.daysToClose} gün',
                        icon: Icons.event_available_rounded,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Denemede net',
                        value: '+${fmtNet(a.totalGain)}',
                        icon: Icons.trending_up_rounded,
                        color: p.success,
                      ),
                    ),
                  ],
                ),
                if (projectGaps(s, a) case final pr?) ...[
                  const SizedBox(height: 12),
                  _ProjectionPanel(a: a, pr: pr),
                  const SizedBox(height: 12),
                  _StepsPanel(a: a, pr: pr),
                ],
              ],

              // Bölümler
              const SectionTitle('Bölüm bölüm'),
              for (final r in a.sections) _SectionCard(r: r),

              // Eksik konular
              SectionTitle(
                'Eksik konular — yol haritası',
                trailing: a.gaps.isEmpty || s.selfPlan
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () {
                              final n = scheduleGaps(s, [for (final g in a.gaps) g.topic]);
                              HapticFeedback.mediumImpact();
                              toast(context, '$n eksik konu ajandaya dağıtıldı');
                            },
                            child: const Text('Ajandaya dağıt'),
                          ),
                          if (s.tasks.any(s.isGapTask))
                            IconButton(
                              tooltip: 'Dağıtılanları sıfırla',
                              icon: const Icon(Icons.restart_alt_rounded),
                              onPressed: () => confirmResetBacklog(context),
                            ),
                        ],
                      ),
              ),
              if (a.gaps.isEmpty)
                Panel(
                  child: EmptyState(
                    icon: Icons.checklist_rounded,
                    title: 'Eksik konu işaretlenmedi',
                    message:
                        'Düzenle\'ye bas, her dersin altında "Yanlış / boş konuları işaretle" kısmından '
                        'kaçırdığın konuları seç. Yol haritan ona göre çıkar.',
                    action: FilledButton.tonal(
                      onPressed: () => openExamEditor(context, kind: exam.kind, existing: exam),
                      child: const Text('Konuları işaretle'),
                    ),
                  ),
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [for (var i = 0; i < a.gaps.length; i++) _GapRow(index: i + 1, gap: a.gaps[i])],
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'Süre tahmini: bitmemiş konularda hedef süre ve hedef sorudan kalan kısım (soru başına ~1,5 dk); '
                'bitmiş konularda 1 saatlik tekrar. Günlük sürenin %${(gapShare * 100).round()}\'ı eksiklere ayrılır. '
                'Net kazancı, kaçan her soru için ~1,1 net varsayar.',
                style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.r});
  final SectionResult r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = levelColor(p, r.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r.section.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                Tag(levelName(r.level), color: c),
                const SizedBox(width: 8),
                Text('${fmtNet(r.net)}/${r.total}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            Bar(value: r.ratio.clamp(0.0, 1.0), color: c, height: 6),
            const SizedBox(height: 6),
            Text(
              'D ${r.correct} • Y ${r.wrong} • B ${r.blank}',
              style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.menu_book_rounded, size: 16, color: c),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(resourceFor(r.level), style: TextStyle(fontSize: 12.5, height: 1.45, color: p.text)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GapRow extends StatelessWidget {
  const _GapRow({required this.index, required this.gap});
  final int index;
  final GapTopic gap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = gap.topic;
    return InkWell(
      onTap: () => showTopicSheet(context, t),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.danger.withValues(alpha: 0.13), shape: BoxShape.circle),
              child: Text(
                '$index',
                style: TextStyle(color: p.danger, fontWeight: FontWeight.w800, fontSize: 12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    '${t.subject.fullName} • ${gap.count} soru kaçtı • '
                    '${gap.done ? 'bitmiş: tekrar et' : 'henüz bitmedi'}',
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_h(gap.hours), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                Text(
                  '+${fmtNet(gap.netGain)} net',
                  style: TextStyle(color: p.success, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Son denemelerin eksik haritası
// ---------------------------------------------------------------------------

class GapMapCard extends StatelessWidget {
  const GapMapCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final items = gapMap(s);
    if (items.isEmpty) return const SizedBox.shrink();
    final top = items.take(6).toList();
    final hours = items.fold(0.0, (a, g) => a + g.hours);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Eksik haritası (son 5 deneme)',
          trailing: s.selfPlan
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () {
                        final n = scheduleGaps(s, [for (final g in items.take(10)) g.topic]);
                        HapticFeedback.mediumImpact();
                        toast(context, '$n konu ajandaya dağıtıldı');
                      },
                      child: const Text('Ajandaya dağıt'),
                    ),
                    if (s.tasks.any(s.isGapTask))
                      IconButton(
                        tooltip: 'Dağıtılanları sıfırla',
                        icon: const Icon(Icons.restart_alt_rounded),
                        onPressed: () => confirmResetBacklog(context),
                      ),
                  ],
                ),
        ),
        Panel(
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  '${items.length} konuda soru kaçırdın. Hepsini kapatmak yaklaşık ${_h(hours)}.',
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ),
              for (final g in top)
                InkWell(
                  onTap: () => showTopicSheet(context, g.topic),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        SubjectBadge(label: g.topic.subject.short, color: g.topic.subject.color, size: 32),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(g.topic.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(
                                '${g.exams} denemede, toplam ${g.count} soru',
                                style: TextStyle(color: p.faint, fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _h(g.hours),
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Metinden içe aktarma
// ---------------------------------------------------------------------------

const _sample = '''#ÇAKIR-DENEME
ad: 345 TYT-3
sinav: TYT
tarih: 2026-12-06
Türkçe: 40 soru 28 D 7 Y
Sosyal Bilimler: 20 soru 11 D 4 Y
Temel Matematik: 40 soru 18 D 9 Y
Fen Bilimleri: 20 soru 7 D 5 Y
eksik: tyt-mat-9-1-1 x2; tyt-tur-t-1-3''';
const _sampleAyt = '''#ÇAKIR-DENEME
ad: 345 AYT-3
sinav: AYT
tarih: 2026-12-19
Matematik: 40 soru 18 D 9 Y
Fizik: 14 soru 6 D 4 Y
Kimya: 13 soru 7 D 3 Y
Biyoloji: 13 soru 5 D 4 Y
eksik: ayt-fiz-11-newton-hareket-yasalari x2''';

/// Sonuç metnini yapıştır. [kind]: hangi bölümden açıldıysa (TYT/AYT) deneme oraya eklenir;
/// metinde başka tür yazsa da sekme geçerli, istersen pencerede değiştirirsin.
Future<void> showImportExamDialog(BuildContext context, {String kind = 'TYT'}) async {
  final ctrl = TextEditingController();
  String? error;
  var target = kind;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final said = RegExp(
          r'^\s*s[ıi]nav\s*:\s*(TYT|AYT)',
          multiLine: true,
          caseSensitive: false,
        ).firstMatch(ctrl.text)?.group(1)?.toUpperCase();
        return AlertDialog(
          title: const Text('Sonuç metnini yapıştır'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'TYT', label: Text('TYT\'ye ekle')),
                      ButtonSegment(value: 'AYT', label: Text('AYT\'ye ekle')),
                    ],
                    selected: {target},
                    onSelectionChanged: (v) => set(() => target = v.first),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Deneme sonuç PDF\'ini yapay zekâya gönder, sana bu biçimde bir metin hazırlasın. '
                    'Metni buraya yapıştırınca deneme, soru sayıları ve eksik konular birlikte eklenir.',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                  if (said != null && said != target)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Metinde "$said" yazıyor ama deneme $target bölümüne eklenecek.'
                        '${target == 'AYT' ? ' AYT\'de dersleri ayrı yaz (Matematik, Fizik, Kimya, Biyoloji); "Fen Bilimleri" satırı okunmaz.' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: const Color(0xFFF59E0B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    minLines: 6,
                    maxLines: 12,
                    onChanged: (_) => set(() {}),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: target == 'AYT' ? _sampleAyt : _sample,
                      errorText: error,
                      errorMaxLines: 4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                final s = AppScope.read(context);
                final skipped = <String>[];
                try {
                  final exam = parseExamText(s, ctrl.text, kind: target, skipped: skipped);
                  s.saveMockExam(exam);
                  Navigator.pop(c);
                  openExamAnalysis(context, exam.id);
                  if (skipped.isNotEmpty) toast(context, '$target\'de okunmayan satır: ${skipped.join(', ')}');
                } on FormatException catch (e) {
                  set(() => error = e.message);
                }
              },
              child: Text('$target\'ye ekle ve analiz et'),
            ),
          ],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// Eksikleri kapatınca nereye gelirsin
// ---------------------------------------------------------------------------

class _ProjectionPanel extends StatelessWidget {
  const _ProjectionPanel({required this.a, required this.pr});
  final ExamAnalysis a;
  final GapProjection pr;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final passed = pr.now.rank - pr.after.rank;
    Widget col(String title, double tyt, double ayt, ({int rank, double score}) r, Color c) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '~${fmtRank(r.rank)}.',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c, letterSpacing: -0.5),
          ),
          Text('${pr.type} sıralama', style: TextStyle(color: p.muted, fontSize: 11.5)),
          const SizedBox(height: 6),
          Text('${r.score.round()} puan', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          Text('TYT ${fmtNet(tyt)} • AYT ${fmtNet(ayt)}', style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Nereye gelirsin?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          Text('Bu deneme tam YKS olsaydı (en olası sıra)', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              col('ŞİMDİ', pr.tytNow, pr.aytNow, pr.now, p.text),
              Padding(
                padding: const EdgeInsets.only(top: 22, left: 4, right: 10),
                child: Icon(Icons.arrow_forward_rounded, color: p.success),
              ),
              col('EKSİKLER KAPANINCA', pr.tytAfter, pr.aytAfter, pr.after, p.success),
            ],
          ),
          if (passed > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.success.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${fmtH(a.totalHours)} çalışmayla yaklaşık ${fmtRank(passed)} kişinin önüne geçersin '
                '(+${(pr.after.score - pr.now.score).round()} puan).',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.4),
              ),
            ),
          ],
          if (pr.goalRank != null && pr.goalNeed != null) ...[
            const SizedBox(height: 10),
            Text(
              pr.goalNeed!.$1 + pr.goalNeed!.$2 <= 0
                  ? 'Hedefin ${fmtRank(pr.goalRank!)}. sıralama: bu netlerle hedef aralığındasın. 🎯'
                  : 'Hedefin ${fmtRank(pr.goalRank!)}. sıralama için bunlar kapandıktan sonra da '
                        '${[if (pr.goalNeed!.$1 > 0) 'TYT +${fmtNet(pr.goalNeed!.$1)}', if (pr.goalNeed!.$2 > 0) 'AYT +${fmtNet(pr.goalNeed!.$2)}'].join(', ')} net lazım.',
              style: TextStyle(fontSize: 13, height: 1.4, color: p.text),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            [
              if ((pr.scale - 1).abs() > 0.01)
                'Deneme ${a.total} soruluk; tam sınava (×${pr.scale.toStringAsFixed(2).replaceAll('.', ',')}) oranlandı.',
              '${pr.otherNote}.',
              'Sıralama ve puanlar YÖK Atlas 2024–2025 gerçek verisiyle, OBP dahil (tahmin aralığı simülatörde). Konu kazancı: soru sıklığı × hata oranın × öğrenme katsayısı.',
            ].join(' '),
            style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _StepsPanel extends StatelessWidget {
  const _StepsPanel({required this.a, required this.pr});
  final ExamAnalysis a;
  final GapProjection pr;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final focus = a.dailyFocusMinutes;
    var dayCursor = 0.0;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Hangi konuyu çalışırsan ne olur?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          Text(
            'YKS\'de en az sürede en çok net getirenden başlayarak, üst üste eklenmiş hâli. '
            'Bir konudan YKS\'de genelde 1–2 soru çıkar; okul denemesindeki kadar değil. Günde $focus dakika ayırırsan:',
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < pr.steps.length; i++)
            Builder(
              builder: (context) {
                final st = pr.steps[i];
                final from = dayCursor;
                dayCursor += st.gap.hours * 60 / focus;
                final d1 = from.floor() + 1, d2 = dayCursor.ceil();
                final color = st.gap.topic.unit.subject.color;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.18), shape: BoxShape.circle),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              st.gap.topic.name,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            Text(
                              '${st.gap.topic.unit.subject.fullName} • ${fmtH(st.gap.hours)} • ${st.gap.count} soru kaçmıştı'
                              '${st.gap.done ? ' • bitmiş, tekrar yeter' : ''}',
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${d1 == d2 ? '$d1. gün' : '$d1–$d2. gün'} • YKS\'de toplam +${fmtNet(st.gain)} net → ~${fmtRank(st.rank)}. (${st.score.round()} puan)',
                              style: TextStyle(color: p.success, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
