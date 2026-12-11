import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../pace.dart';
import '../session.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';

void openSession(BuildContext context, PlanTask task) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(task: task)));

({IconData icon, String label}) stepStyle(StepKind k) => switch (k) {
      StepKind.warmup => (icon: Icons.self_improvement_rounded, label: 'Hazırlık'),
      StepKind.learn => (icon: Icons.ondemand_video_rounded, label: 'Öğren'),
      StepKind.examples => (icon: Icons.lightbulb_rounded, label: 'Örnek'),
      StepKind.test => (icon: Icons.edit_note_rounded, label: 'Soru'),
      StepKind.review => (icon: Icons.replay_rounded, label: 'Tekrar'),
      StepKind.analyze => (icon: Icons.manage_search_rounded, label: 'Analiz'),
      StepKind.summary => (icon: Icons.task_alt_rounded, label: 'Kapanış'),
      StepKind.rest => (icon: Icons.local_cafe_rounded, label: 'Mola'),
      StepKind.exam => (icon: Icons.timer_rounded, label: 'Deneme'),
    };

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.task});
  final PlanTask task;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  StudySession? session;
  Timer? ticker;
  PlanTask get t => widget.task;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (session == null) {
      session = buildSession(AppScope.read(context), t);
      final n = session!.steps.length;
      if (t.stepSec.length != n) {
        t.stepSec = [for (var i = 0; i < n; i++) i < t.stepSec.length ? t.stepSec[i] : 0];
      }
      t.stepIndex = t.stepIndex.clamp(0, n - 1);
      if (t.running) _startTicker();
    }
  }

  @override
  void dispose() {
    // Kronometre çalışıyorsa çalışmaya devam eder (başlangıç zamanı kayıtlı).
    ticker?.cancel();
    super.dispose();
  }

  void _startTicker() {
    ticker?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  /// Çalışan süreyi o anki adıma yazar.
  void _commit() {
    if (t.runStart == null) return;
    t.stepSec[t.stepIndex] += DateTime.now().difference(t.runStart!).inSeconds;
    t.runStart = DateTime.now();
  }

  void _save() => AppScope.read(context).updateTask(t);

  int _stepElapsed(int i) =>
      (i < t.stepSec.length ? t.stepSec[i] : 0) +
      (t.running && i == t.stepIndex ? DateTime.now().difference(t.runStart!).inSeconds : 0);

  void _toggle() {
    setState(() {
      if (t.running) {
        _commit();
        t.runStart = null;
        ticker?.cancel();
      } else {
        t.runStart = DateTime.now();
        _startTicker();
      }
    });
    _save();
  }

  void _go(int i) {
    final n = session!.steps.length;
    if (i >= n) {
      _finish();
      return;
    }
    setState(() {
      _commit();
      t.stepIndex = i;
    });
    _save();
  }

  void _stepDone() {
    HapticFeedback.mediumImpact();
    _go(t.stepIndex + 1);
  }

  void _addSolved(int d) {
    setState(() => t.solved = (t.solved + d).clamp(0, 999));
    _save();
  }

  void _finish() {
    _commit();
    t.runStart = null;
    ticker?.cancel();
    _save();
    final outer = Navigator.of(context);
    outer.pop();
    if (!t.done) showCompleteSheet(outer.context, t);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final ses = session!;
    final index = t.stepIndex;
    final step = ses.steps[index];
    final st = stepStyle(step.kind);
    final subject = t.subjectId == null ? null : s.curriculum.subjectById[t.subjectId];
    final c = step.kind == StepKind.rest ? p.success : (subject?.color ?? p.accent);
    final last = index == ses.steps.length - 1;
    final elapsed = _stepElapsed(index);
    final r = stepRange(step.minutes);
    final verdict = stepVerdict(elapsed, step.minutes, p);
    final total = t.spentSec;
    final pace = paceFactor(s);
    final isTest = step.kind == StepKind.test || step.kind == StepKind.exam;

    return Scaffold(
      appBar: AppBar(title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
            children: [
              Text(
                '${ses.steps.length} adım • ideal ~${fmtMinutes(ses.total)} • şu ana kadar ${fmtMinutes(total ~/ 60)}\n'
                'Hedef işi bitirmek; süre sadece ölçülür. ${ses.style}',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
              ),
              if (pace >= 1.1 || pace <= 0.9)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    pace > 1
                        ? 'Senin temponda işler planın ~%${((pace - 1) * 100).round()} fazlası sürüyor; planlar buna göre kuruluyor.'
                        : 'Planın ~%${((1 - pace) * 100).round()} hızlı bitiriyorsun; planlar buna göre kuruluyor.',
                    style: TextStyle(color: p.info, fontSize: 12, height: 1.35),
                  ),
                ),
              const SizedBox(height: 12),
              Panel(
                borderColor: c.withValues(alpha: 0.45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Tag('${index + 1}/${ses.steps.length} • ${st.label}', color: c, icon: st.icon),
                        const Spacer(),
                        if (elapsed > 0) Tag(verdict.label, color: verdict.color),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(step.title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        fmtClock(elapsed),
                        style: TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w800,
                          color: t.running ? p.text : p.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Bar(value: (elapsed / (r.long * 60)).clamp(0, 1).toDouble(), color: verdict.color, height: 8),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _range('⚡ ≤${r.fast} dk çok iyi', p.success, elapsed <= r.fast * 60),
                        _range('🎯 ~${r.ideal} dk optimum', c, elapsed > r.fast * 60 && elapsed <= r.long * 60),
                        _range('🐢 ${r.long}+ dk fazla, sorun değil', p.muted, elapsed > r.long * 60),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final h in step.how)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(h, style: const TextStyle(fontSize: 14, height: 1.45))),
                          ],
                        ),
                      ),
                    if (isTest) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                        decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(14)),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.questions > 0 ? '${t.solved} / ${t.questions} soru' : '${t.solved} soru',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                  if (t.solved > 0 && elapsed >= 60)
                                    Text(
                                      'soru başı ${(elapsed / 60 / t.solved).toStringAsFixed(1).replaceAll('.', ',')} dk',
                                      style: TextStyle(color: p.muted, fontSize: 12),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(onPressed: t.solved > 0 ? () => _addSolved(-1) : null, icon: const Icon(Icons.remove_rounded)),
                            OutlinedButton(onPressed: () => _addSolved(5), child: const Text('+5')),
                            const SizedBox(width: 6),
                            FilledButton.tonal(onPressed: () => _addSolved(1), child: const Text('+1')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: _toggle,
                            icon: Icon(t.running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                            label: Text(t.running ? 'Durdur' : (total > 0 ? 'Devam' : 'Başla'), maxLines: 1),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 6,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: _stepDone,
                            icon: Icon(last ? Icons.flag_rounded : Icons.check_rounded, size: 18),
                            label: Text(last ? 'Bitti, sonuçları gir' : 'Bu adım bitti', maxLines: 1),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SectionTitle('Adımlar'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (var i = 0; i < ses.steps.length; i++)
                      InkWell(
                        onTap: () => _go(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          child: Row(
                            children: [
                              Icon(
                                i < index ? Icons.check_circle_rounded : stepStyle(ses.steps[i].kind).icon,
                                size: 20,
                                color: i < index ? p.success : (i == index ? c : p.faint),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  ses.steps[i].title,
                                  style: TextStyle(
                                    fontWeight: i == index ? FontWeight.w800 : FontWeight.w600,
                                    color: i < index ? p.muted : p.text,
                                  ),
                                ),
                              ),
                              if (_stepElapsed(i) > 0) ...[
                                Text(
                                  _stepElapsed(i) < 60 ? '<1 dk' : fmtMinutes((_stepElapsed(i) / 60).round()),
                                  style: TextStyle(
                                    color: stepVerdict(_stepElapsed(i), ses.steps[i].minutes, p).color,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(' / ', style: TextStyle(color: p.faint, fontSize: 12.5)),
                              ],
                              Text('~${fmtMinutes(ses.steps[i].minutes)}', style: TextStyle(color: p.muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SectionTitle('Aklına takılanlar'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final f in ses.faq)
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          title: Text(f.q, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          expandedAlignment: Alignment.centerLeft,
                          children: [Text(f.a, style: TextStyle(color: p.muted, height: 1.45))],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: _finish,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Görevi bitirdim: sonuçları gir'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _range(String text, Color color, bool on) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: on ? color.withValues(alpha: 0.16) : Colors.transparent,
          border: Border.all(color: on ? color : color.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
      );
}

/// Adımda geçen süreye göre değerlendirme (alarm yok, sadece bilgi).
({String label, Color color}) stepVerdict(int sec, int minutes, Palette p) {
  final m = sec / 60;
  if (m <= minutes * 0.75) return (label: 'çok iyi tempo', color: p.success);
  if (m <= minutes * 1.15) return (label: 'ideal', color: p.accent);
  if (m <= minutes * 1.5) return (label: 'uzun ama olur', color: p.info);
  return (label: 'acele etme, bitir', color: p.muted);
}
