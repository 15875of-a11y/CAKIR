import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fx/soru.dart';
import '../models.dart';
import '../quiz.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/celebrate.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'solve_screen.dart' show showGeminiKeySheet;

/// Konu testini başlatır: soruları Gemini'den alır (anahtar yoksa kopyala-yapıştır), testi açar.
/// [only]: yalnızca o kontrol listesi maddesini ölç.
Future<void> openTopicQuiz(BuildContext context, Topic t, {int? only}) async {
  final s = AppScope.read(context);
  final items = s.checklistOf(t.id);
  if (!soruSupported()) {
    toast(context, 'Konu testi tarayıcıda çalışır (Safari / Chrome).');
    return;
  }
  String? text;
  if (!soruHasKey()) {
    final how = await showGeminiKeySheet(context, purpose: 'Konu testi');
    if (how == null || !context.mounted) return;
    if (how == 'paste') {
      text = await _pasteQuizSheet(context, t, items, only);
      if (text == null || !context.mounted) return;
    }
  }
  if (text == null) {
    final res = await _busy(context, only == null ? 'Sorular hazırlanıyor… (${items.length} madde)' : 'Bu madde için sorular hazırlanıyor…',
        soruGemini(quizPrompt(t, items, only: only), ''));
    if (!context.mounted) return;
    final j = jsonDecode(res) as Map<String, dynamic>;
    if (j['error'] != null) {
      final e = j['error'];
      if (e == 'badkey') soruClearKey();
      toast(
        context,
        switch (e) {
          'badkey' => 'Gemini anahtarı geçersiz görünüyor. Yeniden gir.',
          'quota' => 'Gemini\'nin ücretsiz kotası doldu. Biraz sonra tekrar dene.',
          'net' => 'İnternet bağlantısı yok gibi.',
          _ => 'Sorular alınamadı (${j['status'] ?? e}).',
        },
      );
      return;
    }
    text = j['text'] as String;
  }
  var qs = parseQuiz(text, items.length);
  if (only != null) qs = [for (final q in qs) QuizQuestion(item: only, text: q.text, options: q.options, answer: q.answer, explain: q.explain, level: q.level)];
  if (qs.isEmpty) {
    toast(context, 'Soruları okuyamadım. Bir kez daha dene.');
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TopicQuizScreen(topic: t, questions: qs, only: only)));
}

Future<T> _busy<T>(BuildContext context, String text, Future<T> job) async {
  var open = true;
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: Text(text)),
        ]),
      ),
    ),
  ).then((_) => open = false);
  try {
    return await job;
  } finally {
    if (open && context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

Future<String?> _pasteQuizSheet(BuildContext context, Topic t, List<String> items, int? only) {
  final ctrl = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      final p = Palette.of(c);
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${t.name} testi', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text('1) İstemi kopyala  2) Gemini\'ye yapıştır  3) Gelen cevabın tamamını buraya yapıştır.', style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: quizPrompt(t, items, only: only, forPaste: true)));
                if (c.mounted) toast(c, 'İstem kopyalandı');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('İstemi kopyala'),
            ),
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/app'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Gemini\'yi aç'),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(controller: ctrl, minLines: 5, maxLines: 12, decoration: const InputDecoration(hintText: '{ "sorular": [ … ] }')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              if (parseQuiz(ctrl.text, items.length).isEmpty) {
                toast(c, 'Bu metinde soru bulamadım. Gemini\'nin cevabının tamamını yapıştır.');
                return;
              }
              Navigator.pop(c, ctrl.text);
            },
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Teste başla'),
          ),
        ])),
      );
    },
  );
}

// ---------------------------------------------------------------------------

class TopicQuizScreen extends StatefulWidget {
  const TopicQuizScreen({super.key, required this.topic, required this.questions, this.only});
  final Topic topic;
  final List<QuizQuestion> questions;
  final int? only;

  @override
  State<TopicQuizScreen> createState() => _TopicQuizScreenState();
}

class _TopicQuizScreenState extends State<TopicQuizScreen> {
  int i = 0;
  final answers = <int, int?>{}; // soru → seçilen şık (null: bilmiyorum)
  final started = DateTime.now();
  bool finished = false;
  double before = 0, after = 0;
  Map<int, ({int correct, int asked})> result = const {};

  List<QuizQuestion> get qs => widget.questions;
  bool get revealed => answers.containsKey(i);

  @override
  void initState() {
    super.initState();
    before = AppScope.read(context).masteryOf(widget.topic);
  }

  int streak = 0;

  void _answer(int? choice) {
    if (revealed) return;
    final ok = choice != null && choice == qs[i].answer;
    setState(() => answers[i] = choice);
    if (ok) {
      streak++;
      HapticFeedback.mediumImpact();
      celebrate(
        context,
        title: streak >= 3 ? '$streak doğru üst üste!' : 'Doğru!',
        subtitle: streak >= 3 ? 'Seri devam ediyor' : null,
        chip: '+2 XP',
      );
    } else {
      streak = 0;
      HapticFeedback.selectionClick();
    }
  }

  void _next() {
    if (i + 1 < qs.length) {
      setState(() => i++);
    } else {
      _finish();
    }
  }

  void _finish() {
    if (finished) return;
    final s = AppScope.read(context);
    result = quizResult(qs, answers);
    final mins = (DateTime.now().difference(started).inSeconds / 60).ceil().clamp(1, 180);
    s.recordQuiz(widget.topic, result, minutes: mins);
    after = s.masteryOf(widget.topic);
    setState(() => finished = true);
    final c = result.values.fold<int>(0, (a, r) => a + r.correct);
    final n = result.values.fold<int>(0, (a, r) => a + r.asked);
    if (n > 0 && c / n >= 0.8) {
      celebrate(context, title: 'Harika test: $c/$n', subtitle: '${widget.topic.name} oturuyor.', big: true, icon: Icons.workspace_premium_rounded, chip: '+${n + c} XP');
    } else if (n > 0 && c / n >= 0.5) {
      celebrate(context, title: 'Test bitti: $c/$n', subtitle: 'Eksik maddeler aşağıda.', chip: '+${n + c} XP');
    }
  }

  Future<bool> _confirmLeave() async {
    if (finished || answers.isEmpty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Testi bitir?'),
        content: Text('${answers.length} soru çözdün. Bunlar sayılsın mı?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'cancel'), child: const Text('Devam et')),
          TextButton(onPressed: () => Navigator.pop(c, 'drop'), child: const Text('Sayma, çık')),
          FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Say ve bitir')),
        ],
      ),
    );
    if (r == 'save') {
      _finish();
      return false; // sonuç ekranını göster
    }
    return r == 'drop';
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PopScope(
      canPop: finished || answers.isEmpty,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (await _confirmLeave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(finished ? 'Sonuç' : 'Konu testi • ${i + 1}/${qs.length}'),
          bottom: finished
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(value: (i + (revealed ? 1 : 0)) / qs.length, color: widget.topic.subject.color, backgroundColor: p.border),
                ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: finished ? _result(context) : _question(context),
          ),
        ),
      ),
    );
  }

  Widget _question(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final q = qs[i];
    final items = s.checklistOf(widget.topic.id);
    final chosen = answers[i];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
      children: [
        Row(children: [
          Flexible(child: Tag(widget.topic.name, color: widget.topic.subject.color)),
          const SizedBox(width: 6),
          Tag(q.level.isEmpty ? 'orta' : q.level),
        ]),
        const SizedBox(height: 8),
        Text('Ölçülen: ${q.item < items.length ? items[q.item] : ''}', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        SelectableText(q.text, style: const TextStyle(fontSize: 17, height: 1.45, fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        for (var k = 0; k < q.options.length; k++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Option(
              letter: 'ABCDE'[k],
              text: q.options[k],
              state: !revealed
                  ? 0
                  : k == q.answer
                      ? 1
                      : k == chosen
                          ? 2
                          : 3,
              onTap: () => _answer(k),
            ),
          ),
        const SizedBox(height: 6),
        if (!revealed)
          TextButton.icon(
            onPressed: () => _answer(null),
            icon: const Icon(Icons.help_outline_rounded),
            label: const Text('Bilmiyorum (tahmin etme)'),
          )
        else ...[
          Reveal(
            key: ValueKey('fb-$i'),
            child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (chosen == q.answer ? p.success : (chosen == null ? p.info : p.warn)).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: (chosen == q.answer ? p.success : (chosen == null ? p.info : p.warn)).withValues(alpha: 0.5)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                chosen == q.answer
                    ? '✓ Doğru'
                    : chosen == null
                        ? 'Cevap: ${'ABCDE'[q.answer]} • bilmediğini söylemen de bir bilgi'
                        : 'Bu sefer olmadı, sorun değil • doğru cevap ${'ABCDE'[q.answer]}',
                style: TextStyle(fontWeight: FontWeight.w800, color: chosen == q.answer ? p.success : (chosen == null ? p.info : p.warn)),
              ),
              if (q.explain.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(q.explain, style: const TextStyle(height: 1.4)),
              ],
            ]),
          ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _next,
            icon: Icon(i + 1 < qs.length ? Icons.arrow_forward_rounded : Icons.flag_rounded),
            label: Text(i + 1 < qs.length ? 'Sonraki soru' : 'Testi bitir'),
          ),
        ],
      ],
    );
  }

  Widget _result(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final t = widget.topic;
    final items = s.checklistOf(t.id);
    final pr = s.progressOf(t.id);
    final c = result.values.fold<int>(0, (a, r) => a + r.correct);
    final n = result.values.fold<int>(0, (a, r) => a + r.asked);
    final weak = [for (var k = 0; k < items.length; k++) if (!itemMastered(pr.qz[k] ?? 0)) k];
    final lv = pr.level ?? levelFromMastery(after);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
      children: [
        Text(t.name, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('$n sorudan $c doğru', style: TextStyle(color: p.muted)),
        const SizedBox(height: 14),
        Panel(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ne kadar biliyorum?', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('%${(before * 100).round()}', style: TextStyle(color: p.faint, fontSize: 20, fontWeight: FontWeight.w800)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Icon(Icons.arrow_forward_rounded, size: 18, color: p.muted)),
                    AnimatedCount(
                      value: (after * 100).round(),
                      format: (v) => '%$v',
                      style: TextStyle(color: masteryColor(after), fontSize: 34, fontWeight: FontWeight.w800, height: 1),
                    ),
                  ]),
                ),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('Seviye', style: TextStyle(color: p.muted, fontSize: 12)),
              Text(levelNames[lv], style: TextStyle(color: levelColor(lv), fontWeight: FontWeight.w800)),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        Text('MADDELER', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
        const SizedBox(height: 6),
        for (var k = 0; k < items.length; k++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ItemMark(score: pr.qz[k]),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(items[k], style: const TextStyle(fontSize: 13.5, height: 1.3)),
                  if (result[k] != null)
                    Text('Bu testte ${result[k]!.correct}/${result[k]!.asked}', style: TextStyle(color: p.muted, fontSize: 12))
                  else if (pr.qz[k] == null)
                    Text('Henüz ölçülmedi', style: TextStyle(color: p.faint, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 10),
        Text(
          weak.isEmpty
              ? 'Tüm maddeleri yapabiliyorsun. Bu konuyu tekrar takvimine koy, haftaya bir test daha çöz.'
              : '${weak.length} madde henüz oturmadı. Onların konu anlatımına dön, sonra sadece o maddeyi test et.',
          style: TextStyle(color: p.muted, height: 1.4),
        ),
        const SizedBox(height: 14),
        if (weak.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              openTopicQuiz(context, t, only: weak.first);
            },
            icon: const Icon(Icons.replay_rounded),
            label: Text('"${_short(items[weak.first])}" maddesini test et'),
          ),
        const SizedBox(height: 8),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tamam')),
      ],
    );
  }

  String _short(String x) => x.length > 34 ? '${x.substring(0, 32)}…' : x;
}

class _Option extends StatefulWidget {
  const _Option({required this.letter, required this.text, required this.state, required this.onTap});
  final String letter, text;
  final int state; // 0 seçilebilir, 1 doğru, 2 senin yanlışın, 3 soluk
  final VoidCallback onTap;

  @override
  State<_Option> createState() => _OptionState();
}

/// Doğru şık yaylanarak büyür; yanlış seçilen şık hafifçe sallanır (ceza değil, işaret).
class _OptionState extends State<_Option> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void didUpdateWidget(_Option old) {
    super.didUpdateWidget(old);
    if (old.state == 0 && (widget.state == 1 || widget.state == 2) && !calmMotion(context)) c.forward(from: 0);
    if (widget.state == 0 && old.state != 0) c.value = 0;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, child) {
          final t = c.value;
          if (t == 0 || t == 1) return child!;
          if (widget.state == 1) {
            final k = math.sin(t * math.pi) * (1 - t * 0.4);
            return Transform.scale(scale: 1 + 0.045 * k, child: child);
          }
          return Transform.translate(offset: Offset(math.sin(t * math.pi * 5) * 7 * (1 - t), 0), child: child);
        },
        child: _face(context),
      );

  Widget _face(BuildContext context) {
    final state = widget.state, letter = widget.letter, text = widget.text, onTap = widget.onTap;
    final p = Palette.of(context);
    final col = switch (state) { 1 => p.success, 2 => p.warn, _ => p.border };
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: state == 0 ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        decoration: BoxDecoration(
          color: state == 1 || state == 2 ? col.withValues(alpha: 0.12) : p.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: col, width: state == 1 || state == 2 ? 2 : 1),
        ),
        child: Opacity(
          opacity: state == 3 ? 0.55 : 1,
          child: Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: state == 1 || state == 2 ? col : p.cardHi),
              child: Text(letter, style: TextStyle(fontWeight: FontWeight.w800, color: state == 1 || state == 2 ? Colors.white : p.text)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 15, height: 1.35))),
            if (state == 1) Icon(Icons.check_circle_rounded, color: p.success),
            if (state == 2) Icon(Icons.refresh_rounded, color: p.warn),
          ]),
        ),
      ),
    );
  }
}

/// Kontrol listesi maddesinin durumu: ölçülmedi / oturmadı / yarım / yapabiliyorum.
class ItemMark extends StatelessWidget {
  const ItemMark({super.key, required this.score, this.manual = false});
  final double? score;
  final bool manual;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sc = score;
    if (sc == null) {
      return Icon(manual ? Icons.check_box_outlined : Icons.radio_button_unchecked_rounded, size: 22, color: p.faint);
    }
    if (itemMastered(sc)) return Icon(Icons.check_circle_rounded, size: 22, color: p.success);
    if (sc >= 0.4) return Icon(Icons.timelapse_rounded, size: 22, color: levelColor(2));
    return Icon(Icons.cancel_rounded, size: 22, color: p.danger);
  }
}

/// Kısa durum özeti (KnowPanel için).
String quizSummary(AppState s, Topic t) {
  final pr = s.progress[t.id];
  if (pr == null || pr.qz.isEmpty) return '';
  final n = s.checklistOf(t.id).length;
  final ok = [for (var k = 0; k < n; k++) if (itemMastered(pr.qz[k] ?? 0)) k].length;
  return 'Testte $ok/$n madde oturdu${pr.qzAt != null ? ' • son test ${relativeDayShort(pr.qzAt!)}' : ''}';
}

String relativeDayShort(DateTime d) {
  final days = DateTime.now().difference(DateTime(d.year, d.month, d.day)).inDays;
  return days <= 0 ? 'bugün' : days == 1 ? 'dün' : '$days gün önce';
}
