import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../exam_analysis.dart' show scheduleGaps;
import '../goal.dart';
import '../roadmap.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/topic_video.dart';
import 'rank_sim_screen.dart';
import 'report_actions.dart';
import 'today_log.dart' show showFreeLogSheet;

void openRoadmap(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoadmapScreen()));
}

/// Kısa kart: şimdi » eksikler kapanınca, sıradaki konu. Dokununca tam yol haritası.
class RoadmapCard extends StatelessWidget {
  const RoadmapCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = roadmap(s);
    if (r == null) return const SizedBox.shrink();
    final next = r.steps.firstOrNull;
    return Panel(
      onTap: () => openRoadmap(context),
      borderColor: p.success.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.route_rounded, color: p.success, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Nereye gidiyorsun?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
          const SizedBox(height: 10),
          _NowAfter(r: r, compact: true),
          if (next != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.success.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Sıradaki: ',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(text: '${next.gap.topic.name} (${fmtH(next.gap.hours)})'),
                    TextSpan(
                      text: '  »  ~${fmtRank(next.rank)}.',
                      style: TextStyle(color: p.success, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            r.steps.isEmpty
                ? 'Denemelerde işaretlediğin eksiklerin hepsini kapatmışsın. Yeni deneme gir, yolu güncelleyeyim.'
                : '${r.steps.length} konu • ${fmtH(r.openHours)} • günde ${r.focusMinutes} dk ile ${fmtDateShort(r.finish!)}\'a kadar biter'
                      '${r.closed.isEmpty ? '' : ' • ${r.closed.length} konuyu kapattın'}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _NowAfter extends StatelessWidget {
  const _NowAfter({required this.r, this.compact = false});
  final Roadmap r;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget col(String title, ({int rank, double score}) x, double tyt, double ayt, Color c) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '~${fmtRank(x.rank)}.',
              style: TextStyle(fontSize: compact ? 22 : 26, fontWeight: FontWeight.w800, color: c, letterSpacing: -0.5),
            ),
          ),
          Text('${r.type} • ${x.score.round()} puan', style: TextStyle(color: p.muted, fontSize: 12)),
          if (!compact) Text('TYT ${fmtNet(tyt)} • AYT ${fmtNet(ayt)}', style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        col('ŞİMDİ', r.now, r.tytNow, r.aytNow, p.text),
        Padding(
          padding: const EdgeInsets.only(top: 18, left: 2, right: 8),
          child: Icon(Icons.keyboard_double_arrow_right_rounded, color: p.success),
        ),
        col('EKSİKLER KAPANINCA', r.after, r.tytAfter, r.aytAfter, p.success),
      ],
    );
  }
}

class RoadmapScreen extends StatelessWidget {
  const RoadmapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = roadmap(s);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yol haritası'),
        actions: [
          IconButton(tooltip: 'Bugüne kadar (PDF)', icon: const Icon(Icons.picture_as_pdf_rounded), onPressed: () => shareExamReport(context)),
        ],
      ),
      body: r == null
          ? const Center(
              child: Padding(padding: EdgeInsets.all(24), child: Text('İlk denemeni girince yol haritan burada çıkar.')),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const RankSimCard(),
                const SizedBox(height: 12),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Nereye gelirsin?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      const SizedBox(height: 2),
                      Text('Tüm denemelerin tam YKS olsaydı (en olası sıra; aralık simülatörde)', style: TextStyle(color: p.muted, fontSize: 12)),
                      const SizedBox(height: 12),
                      _NowAfter(r: r),
                      if (r.now.rank > r.after.rank) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: p.success.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            '${fmtH(r.openHours)} çalışmayla yaklaşık ${fmtRank(r.now.rank - r.after.rank)} kişinin önüne geçersin '
                            '(+${(r.after.score - r.now.score).round()} puan).',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.4),
                          ),
                        ),
                      ],
                      if (r.banked > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Kapattığın ${r.closed.length} konu YKS\'de yaklaşık +${fmtNet(r.banked)} net demek: '
                          'bir sonraki denemede ~${fmtRank(r.withBanked.rank)}. sıraya yakın görmen lazım.',
                          style: TextStyle(color: p.success, fontSize: 13, fontWeight: FontWeight.w700, height: 1.4),
                        ),
                      ],
                      if (r.goal != null) ...[const SizedBox(height: 10), _GoalLine(r: r)],
                      const SizedBox(height: 10),
                      Text(
                        '${r.notes.join(' • ')}. Denemeler bölüm bölüm tam sınava oranlandı. Sıralama ve puanlar YÖK Atlas 2024–2025 gerçek verisiyle, OBP dahil (tahmin aralığı simülatörde). OBP ${r.obp.toStringAsFixed(0)}${r.obpAssumed ? ' (girilmedi, o sıradakilerin medyanı)' : ''}.',
                        style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
                if (r.history.length > 1) ...[const SectionTitle('Denemeden denemeye'), Panel(child: _History(r: r))],
                if (r.steps.isNotEmpty) ...[
                  SectionTitle(
                    'Hangi konuyu çalışırsan ne olur?',
                    trailing: s.selfPlan ? null : TextButton.icon(
                      onPressed: () {
                        final n = scheduleGaps(s, [for (final x in r.steps) x.gap.topic]);
                        toast(context, '$n konu ajandaya kondu (günlük saat hedefin kadar).');
                      },
                      icon: const Icon(Icons.event_available_rounded, size: 18),
                      label: const Text('Ajandaya koy'),
                    ),
                  ),
                  Text(
                    'Tüm denemelerinde kaçan, henüz kapatmadığın konular. YKS\'de en az sürede en çok net getirenden başlar; '
                    'birden çok denemede kaçanlar öne alınır. Günde ${r.focusMinutes} dakika ayırırsan:',
                    style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  _VideoHelp(r: r),
                  const SizedBox(height: 10),
                  Panel(
                    child: Column(
                      children: [for (var i = 0; i < r.steps.length; i++) _StepRow(r: r, i: i)],
                    ),
                  ),
                ],
                if (r.closed.isNotEmpty) ...[
                  const SectionTitle('Kapattıkların'),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final g in r.closed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Icon(Icons.check_circle_rounded, color: p.success, size: 20),
                                const SizedBox(width: 8),
                                Expanded(child: Text('${g.topic.name}  •  ${g.topic.subject.fullName}', style: const TextStyle(fontSize: 13.5))),
                                Text(
                                  '+${fmtNet(g.gain)} net',
                                  style: TextStyle(color: p.success, fontWeight: FontWeight.w800, fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _GoalLine extends StatelessWidget {
  const _GoalLine({required this.r});
  final Roadmap r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final g = r.goal!;
    final step = r.goalStep;
    final need = r.goalNeed!;
    final name = g.program.isEmpty ? '${fmtRank(g.rank)}. sıra' : '${g.program} (${fmtRank(g.rank)}. sıra)';
    final String text;
    if (step == 0) {
      text = 'Hedefin $name: şu anki netlerinle hedef aralığındasın. Bırakma.';
    } else if (step != null) {
      text = 'Hedefin $name: listedeki $step. konuyu bitirdiğinde (${fmtDateShort(r.steps[step - 1].finish)}) hedef aralığına girersin.';
    } else {
      text =
          'Hedefin $name: bu eksikler kapandıktan sonra da '
          '${[if (need.tyt > 0) 'TYT +${fmtNet(need.tyt)}', if (need.ayt > 0) 'AYT +${fmtNet(need.ayt)}'].join(', ')} net lazım. '
          'Yeni konular ve deneme pratiğiyle gelecek.';
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.flag_rounded, color: p.accent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.r});
  final Roadmap r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < r.history.length; i++) {
      final h = r.history[i];
      final prev = i == 0 ? null : r.history[i - 1];
      final diff = prev == null ? 0 : prev.rank - h.rank;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(fmtDateShort(h.exam.date), style: TextStyle(color: p.muted, fontSize: 12.5)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (h.exam.kind == 'TYT' ? p.info : const Color(0xFFA78BFA)).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(h.exam.kind, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('${fmtNet(h.exam.net)} net', style: const TextStyle(fontSize: 13))),
              Text('~${fmtRank(h.rank)}.', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              SizedBox(
                width: 82,
                child: Text(
                  prev == null ? '' : '${diff >= 0 ? '▲' : '▼'} ${fmtRank(diff.abs())}',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: diff >= 0 ? p.success : p.danger, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...rows,
        Text(
          'Her denemede o güne kadarki son TYT ve son AYT netinle tahmini sıralaman. Okul denemeleri daha az soruluk; tam sınava oranlandı.',
          style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.r, required this.i});
  final Roadmap r;
  final int i;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final st = r.steps[i];
    final g = st.gap;
    final color = g.topic.subject.color;
    final hitsGoal = r.goalStep == i + 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.2), shape: BoxShape.circle),
            child: Text(
              '${i + 1}',
              style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.topic.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text(
                  '${g.topic.subject.fullName} • ${fmtH(g.hours)} • ${g.count} soru kaçtı'
                  '${g.exams > 1 ? ' • ${g.exams} denemede' : ''}',
                  style: TextStyle(color: g.exams > 1 ? p.danger : p.muted, fontSize: 12, fontWeight: g.exams > 1 ? FontWeight.w700 : null),
                ),
                const SizedBox(height: 2),
                Text(
                  '${fmtDateShort(st.finish)}\'a kadar • YKS\'de toplam +${fmtNet(st.gain)} net » ~${fmtRank(st.rank)}. (${st.score.round()} puan)',
                  style: TextStyle(color: p.success, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniButton(
                      icon: Icons.smart_display_rounded,
                      label: () {
                        final v = s.videoFor(g.topic);
                        return v.pinned ? (v.minutes == null ? 'Videoyu izle' : 'İzle • ${v.minutes} dk') : 'Video bul';
                      }(),
                      onTap: () => openTopicVideo(context, g.topic),
                    ),
                    _MiniButton(
                      icon: Icons.edit_note_rounded,
                      label: () {
                        final x = s.statsOf(g.topic.id);
                        return x.questions == 0 ? 'Soru gir' : '${x.questions} soru • ${x.correct}D ${x.wrong}Y';
                      }(),
                      onTap: () => showFreeLogSheet(context, day: today(), subjectId: g.topic.subject.id, topicId: g.topic.id),
                    ),
                  ],
                ),
                if (hitsGoal)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '🎯 Burada hedef aralığına giriyorsun',
                      style: TextStyle(color: p.accent, fontSize: 12.5, fontWeight: FontWeight.w800),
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

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: p.muted),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// Videoları Gemini'ye seçtirme: istek kopyala → cevabı yapıştır.
class _VideoHelp extends StatelessWidget {
  const _VideoHelp({required this.r});
  final Roadmap r;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final pinned = r.steps.where((x) => s.videoFor(x.gap.topic).pinned).length;
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.smart_display_rounded, color: Color(0xFFFF4E45)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Konu videoları: $pinned / ${r.steps.length} hazır', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '1) "Gemini\'ye sor"a bas, istek kopyalanır. 2) Gemini\'ye yapıştır; YouTube\'dan videoları seçsin. '
            '3) Cevabı kopyala, "Videoları yapıştır"a bas. Linkler ve süreler konulara ve analiz kâğıdına yerleşir.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: videoPrompt(s, r)));
                    if (context.mounted) toast(context, 'İstek kopyalandı. Gemini\'ye yapıştır.');
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Gemini\'ye sor'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pasteVideos(context),
                  icon: const Icon(Icons.content_paste_rounded, size: 18),
                  label: const Text('Videoları yapıştır'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _pasteVideos(BuildContext context) async {
  final s = AppScope.read(context);
  final ctrl = TextEditingController();
  try {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text?.contains('|') ?? false) ctrl.text = clip!.text!;
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Videoları yapıştır'),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: ctrl,
          minLines: 6,
          maxLines: 12,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(hintText: '#ÇAKIR-VİDEO\nayt-mat-11-… | https://youtu.be/… | 32 | Kanal – Video adı'),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            final n = importVideos(s, ctrl.text);
            Navigator.pop(c);
            toast(context, n == 0 ? 'Okunacak satır bulunamadı. Biçim: konu-kodu | link | dakika | ad' : '$n konuya video eklendi.');
          },
          child: const Text('Ekle'),
        ),
      ],
    ),
  );
}

/// Bugün: günlük saat hedefini yol haritasının ilk konularıyla doldurur. Görev değil, öneri.
class TodayFocusCard extends StatelessWidget {
  const TodayFocusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = roadmap(s);
    if (r == null) return const SizedBox.shrink();
    final target = s.hourTargets.target;
    final picks = <(RoadStep, int)>[];
    var left = target;
    for (final st in r.steps) {
      if (left < 20) break;
      final need = ((st.gap.hours * 60) / 15).ceil() * 15;
      final m = math.min(need, left);
      picks.add((st, m));
      left -= m;
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      borderColor: p.success.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.schedule_rounded, color: p.success, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Bugünkü ${fmtMinutes(target)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ]),
          const SizedBox(height: 2),
          Text(
            picks.isEmpty ? 'Açık eksik konu kalmadı. Saatini istediğin derse ver.' : 'Denemelerine göre en çok sıra kazandıranlar. Sıra şart değil, saat şart.',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
          for (final (st, m) in picks)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                SizedBox(
                  width: 64,
                  child: Text(fmtMinutes(m), maxLines: 1, style: TextStyle(color: p.success, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(st.gap.topic.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text(
                      '${st.gap.isTyt ? 'TYT' : 'AYT'} ${st.gap.topic.subject.name} • ${st.gap.count} soru kaçtı',
                      style: TextStyle(color: p.muted, fontSize: 11.5),
                    ),
                  ]),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Video',
                  onPressed: () => openTopicVideo(context, st.gap.topic),
                  icon: Icon(Icons.smart_display_rounded, size: 20, color: p.muted),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Soru gir',
                  onPressed: () => showFreeLogSheet(context, day: today(), subjectId: st.gap.topic.subject.id, topicId: st.gap.topic.id),
                  icon: Icon(Icons.edit_note_rounded, size: 22, color: p.muted),
                ),
              ]),
            ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => openRoadmap(context),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Text('Yol haritası: ~${fmtRank(r.now.rank)} » ', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text('~${fmtRank(r.after.rank)}', style: TextStyle(color: p.success, fontSize: 12.5, fontWeight: FontWeight.w800)),
                const Spacer(),
                Icon(Icons.chevron_right_rounded, color: p.muted, size: 20),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
