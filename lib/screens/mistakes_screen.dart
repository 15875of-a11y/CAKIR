import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../mistakes.dart';
import '../models.dart';
import '../state.dart';
import '../sw_split.dart' show dayWord;
import '../theme.dart';
import '../util.dart';
import '../widgets/celebrate.dart';
import '../widgets/common.dart';
import 'log_edit.dart' show logSpan, showLogEditSheet;

/// "Yanlış kontrolü": girdiğin kayıtların ve denemelerin yanlış + boşlarından kaçını kontrol ettin.
/// Ekranda tek bölüm görünür: Bekleyen, Kontrol edilen, D/Y girilmemiş, Dersler, Nedenler.
class MistakesScreen extends StatefulWidget {
  const MistakesScreen({super.key, this.initial = 0});
  final int initial;

  @override
  State<MistakesScreen> createState() => _MistakesScreenState();
}

const mistakeSections = ['Bekleyen', 'Kontrol edilen', 'D/Y girilmemiş', 'Dersler', 'Nedenler'];

Future<void> openMistakes(BuildContext context, {int initial = 0}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MistakesScreen(initial: initial)));

class _MistakesScreenState extends State<MistakesScreen> {
  late int tab = widget.initial;

  /// Bekleyenler tek bir derse süzülmüş (Dersler'den dokununca).
  String? subject;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildMistakes(s);
    return Scaffold(
      appBar: AppBar(title: const Text('Yanlış kontrolü')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < mistakeSections.length; i++)
                      ChoiceChip(
                        label: Text(switch (i) {
                          0 when r.pending.isNotEmpty => '${mistakeSections[i]} (${r.pending.length})',
                          2 when r.ungraded.isNotEmpty => '${mistakeSections[i]} (${r.ungraded.length})',
                          _ => mistakeSections[i],
                        }),
                        selected: tab == i,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => tab = i),
                      ),
                  ],
                ),
              ),
              Divider(height: 10, color: p.border),
              Expanded(
                child: ListView(
                  key: ValueKey('mistakes-$tab-$subject'),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
                  children: switch (tab) {
                    0 => _pending(context, s, r),
                    1 => _reviewed(context, s, r),
                    2 => _ungraded(context, s, r),
                    3 => _subjects(context, r),
                    _ => _reasons(context, r),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _pending(BuildContext context, AppState s, MistakeReport r) {
    final p = Palette.of(context);
    var list = r.pending;
    final sub = subject == null ? null : r.subjects[subject];
    if (sub != null) list = [for (final x in list) if (x.subjectId == sub.id) x];
    return [
      MistakeSummary(report: r),
      if (sub != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              avatar: CircleAvatar(backgroundColor: sub.color, radius: 6),
              label: Text(sub.name),
              onDeleted: () => setState(() => subject = null),
            ),
          ),
        ),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: EmptyState(
            icon: r.items.isEmpty ? Icons.fact_check_outlined : Icons.verified_rounded,
            title: r.items.isEmpty ? 'Henüz yanlış yok' : 'Bekleyen yanlış yok',
            message: r.items.isEmpty
                ? 'Soru çözüp doğru / yanlış girdikçe yanlışların burada birikir; her birini kontrol edip işaretlersin.'
                : 'Girdiğin bütün yanlışları kontrol etmişsin. Yeni soru çözünce burada görünür.',
            action: r.ungraded.isEmpty
                ? null
                : OutlinedButton(onPressed: () => setState(() => tab = 2), child: Text('${r.ungraded.length} kayıtta D/Y eksik')),
          ),
        )
      else
        ..._byDay(context, s, list, p),
    ];
  }

  List<Widget> _byDay(BuildContext context, AppState s, List<MistakeItem> list, Palette p) {
    final out = <Widget>[];
    DateTime? cur;
    for (final x in list) {
      final d = dayOf(x.date);
      if (d != cur) {
        cur = d;
        final left = list.where((y) => dayOf(y.date) == d).fold(0, (a, y) => a + y.left);
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Row(children: [
            Expanded(child: Text(dayWord(d), style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 13))),
            Text('$left soru bekliyor', style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ));
      }
      out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: MistakeRow(item: x)));
    }
    return out;
  }

  List<Widget> _reviewed(BuildContext context, AppState s, MistakeReport r) {
    final list = r.reviewed;
    if (list.isEmpty) {
      return [
        const EmptyState(
          icon: Icons.task_alt_rounded,
          title: 'Henüz kontrol yok',
          message: 'Bekleyen sekmesinde bir kayda dokun, yanlışlarından kaçını kontrol ettiğini yaz. Bitenler buraya gelir.',
        ),
      ];
    }
    return [
      for (final x in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: MistakeRow(item: x, showReason: true)),
    ];
  }

  List<Widget> _ungraded(BuildContext context, AppState s, MistakeReport r) {
    final p = Palette.of(context);
    if (r.ungraded.isEmpty) {
      return [
        const EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: 'Hepsi tamam',
          message: 'Soru çözdüğün her kayıtta doğru / yanlış girilmiş.',
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
        child: Text(
          'Bu kayıtlarda soru çözmüşsün ama doğru / yanlış girmemişsin. Girince yanlışlarını da kontrol edebilirsin.',
          style: TextStyle(color: p.muted, height: 1.4),
        ),
      ),
      for (final l in r.ungraded.take(120))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            onTap: () => showLogEditSheet(context, l),
            child: Row(children: [
              _Dot(color: _logColor(s, l)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_logTitle(s, l), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${dayWord(dayOf(l.date))} • ${l.questions} soru', style: TextStyle(color: p.muted, fontSize: 12.5)),
                ]),
              ),
              TextButton(onPressed: () => showLogEditSheet(context, l), child: const Text('D/Y gir')),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _subjects(BuildContext context, MistakeReport r) {
    final p = Palette.of(context);
    final list = r.subjects.values.toList()..sort((a, b) => b.todo.compareTo(a.todo));
    if (list.isEmpty) {
      return [
        const EmptyState(icon: Icons.menu_book_rounded, title: 'Ders verisi yok', message: 'Konu seçip soru girdikçe derslere göre yanlışların çıkar.'),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
        child: Text('Çalışma kayıtlarından (denemeler hariç). Derse dokun: o dersin bekleyenleri açılır.', style: TextStyle(color: p.muted, height: 1.4)),
      ),
      for (final x in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            onTap: x.left <= 0 ? null : () => setState(() {
              subject = x.id;
              tab = 0;
            }),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _Dot(color: x.color),
                const SizedBox(width: 10),
                Expanded(child: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                if (x.acc != null)
                  Text('%${(x.acc! * 100).round()} doğru', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 6),
              Text(
                '${fmtInt(x.questions)} soru • ${fmtInt(x.correct)} D • ${fmtInt(x.wrong)} Y • ${fmtInt(x.blank)} B',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
              if (x.todo > 0) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Bar(value: x.done / x.todo, color: x.left == 0 ? p.success : x.color)),
                  const SizedBox(width: 10),
                  Text(
                    x.left == 0 ? 'Hepsi kontrol edildi' : '${x.left} bekliyor',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: x.left == 0 ? p.success : p.text),
                  ),
                ]),
              ],
            ]),
          ),
        ),
    ];
  }

  List<Widget> _reasons(BuildContext context, MistakeReport r) {
    final p = Palette.of(context);
    final total = r.reasonTotal;
    final notes = [
      for (final x in r.items)
        if ((x.review?.note ?? '').trim().isNotEmpty) x,
    ]..sort((a, b) => b.review!.at.compareTo(a.review!.at));
    if (total == 0 && notes.isEmpty) {
      return [
        const EmptyState(
          icon: Icons.psychology_alt_rounded,
          title: 'Henüz neden yok',
          message: 'Yanlışı kontrol ederken nedenini seç: bilgi eksiği, işlem hatası, dikkatsizlik ya da süre. Burada hangisinin çok olduğu çıkar.',
        ),
      ];
    }
    final top = r.topReason;
    return [
      if (total > 0)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$total yanlışın nedeni', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            for (final e in mistakeReasons.entries) ...[
              Row(children: [
                Icon(_reasonIcon(e.key), size: 18, color: _reasonColor(e.key)),
                const SizedBox(width: 8),
                Expanded(child: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700))),
                Text('${r.reasons[e.key] ?? 0} • %${((r.reasons[e.key] ?? 0) * 100 / total).round()}',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ]),
              const SizedBox(height: 6),
              Bar(value: (r.reasons[e.key] ?? 0) / total, color: _reasonColor(e.key), height: 8),
              const SizedBox(height: 12),
            ],
            if (top != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: _reasonColor(top).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.tips_and_updates_rounded, color: _reasonColor(top), size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(mistakeReasonTips[top]!, style: const TextStyle(height: 1.4))),
                ]),
              ),
          ]),
        ),
      if (notes.isNotEmpty) ...[
        const SectionTitle('Öğrendiklerin'),
        for (final x in notes.take(30))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              onTap: () => showMistakeReview(context, x),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _Dot(color: x.color),
                  const SizedBox(width: 8),
                  Expanded(child: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                  Text(fmtDateShort(x.date), style: TextStyle(color: p.faint, fontSize: 12)),
                ]),
                const SizedBox(height: 6),
                Text(x.review!.note, style: TextStyle(color: p.text, height: 1.4)),
              ]),
            ),
          ),
      ],
    ];
  }
}

String _logTitle(AppState s, StudyLog l) =>
    s.curriculum.topicById[l.topicId]?.name ?? s.curriculum.subjectById[l.subjectId]?.fullName ?? 'Serbest çalışma';

Color _logColor(AppState s, StudyLog l) =>
    (s.curriculum.topicById[l.topicId]?.subject ?? s.curriculum.subjectById[l.subjectId])?.color ?? const Color(0xFF94A3B8);

IconData _reasonIcon(String k) => switch (k) {
      'bilgi' => Icons.menu_book_rounded,
      'islem' => Icons.calculate_rounded,
      'dikkat' => Icons.visibility_rounded,
      _ => Icons.timer_rounded,
    };

Color _reasonColor(String k) => switch (k) {
      'bilgi' => const Color(0xFF60A5FA),
      'islem' => const Color(0xFFF59E0B),
      'dikkat' => const Color(0xFFF472B6),
      _ => const Color(0xFF2DD4BF),
    };

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) =>
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// Üstteki özet: kaç soru bekliyor, ne kadarı kontrol edildi, bu hafta / bugün.
class MistakeSummary extends StatelessWidget {
  const MistakeSummary({super.key, required this.report, this.compact = false});
  final MistakeReport report;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = report;
    final pct = r.todo == 0 ? 0.0 : r.done / r.todo;
    return Panel(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.accent.withValues(alpha: 0.16), p.card],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AnimatedCount(
            value: r.left,
            style: TextStyle(fontSize: compact ? 30 : 38, fontWeight: FontWeight.w900, height: 1, color: r.left == 0 ? p.success : p.text),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                r.todo == 0 ? 'kontrol edilecek soru yok' : (r.left == 0 ? 'bekleyen yok, hepsi kontrol edildi' : 'soru kontrol bekliyor'),
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ]),
        if (r.todo > 0) ...[
          const SizedBox(height: 12),
          Bar(value: pct, color: pct >= 1 ? p.success : p.accent, height: 10),
          const SizedBox(height: 8),
          Text(
            '${fmtInt(r.done)} / ${fmtInt(r.todo)} kontrol edildi (%${(pct * 100).round()}) • ${fmtInt(r.wrong)} yanlış + ${fmtInt(r.blank)} boş',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
        ],
        if (!compact && (r.weekTodo > 0 || r.todayTodo > 0)) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _MiniStat(label: 'Bugün', done: r.todayDone, todo: r.todayTodo)),
            const SizedBox(width: 10),
            Expanded(child: _MiniStat(label: 'Bu hafta', done: r.weekDone, todo: r.weekTodo)),
          ]),
        ],
        if (!compact && r.todo > 0 && r.done == 0) ...[
          const SizedBox(height: 12),
          Text(
            'Süreye odaklanınca yanlışlar bakılmadan kalıyor. Her çalışmanın sonunda 5 dakika ayır: yanlışı bul, nedenini seç, doğrusunu not al.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
          ),
        ],
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.done, required this.todo});
  final String label;
  final int done, todo;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ok = todo > 0 && done >= todo;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(todo == 0 ? '—' : '$done / $todo', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: ok ? p.success : p.text)),
      ]),
    );
  }
}

/// Bir kalem: ders rengi, konu / deneme adı, soru D/Y/B, kontrol durumu ve tek dokunuşla "hepsini kontrol ettim".
class MistakeRow extends StatelessWidget {
  const MistakeRow({super.key, required this.item, this.showReason = false});
  final MistakeItem item;
  final bool showReason;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.read(context);
    final x = item;
    String when() {
      final l = x.log;
      if (l == null) return fmtDateShort(x.date);
      final (a, b) = logSpan(s, l);
      return '${fmtHm(a.hour * 60 + a.minute)}–${fmtHm(b.hour * 60 + b.minute)}';
    }

    final why = x.review?.why ?? const {};
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      onTap: () => showMistakeReview(context, x),
      child: Row(children: [
        Container(width: 4, height: 44, decoration: BoxDecoration(color: x.color, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (x.isExam) ...[
                Tag('Deneme', color: x.color),
                const SizedBox(width: 6),
              ],
              Expanded(child: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 3),
            Text(
              '${x.subtitle.isEmpty ? '' : '${x.subtitle} • '}${when()}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            const SizedBox(height: 5),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${x.questions} soru', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
              Text('${x.correct} D', style: TextStyle(color: p.success, fontSize: 12, fontWeight: FontWeight.w800)),
              Text('${x.wrong} Y', style: TextStyle(color: p.danger, fontSize: 12, fontWeight: FontWeight.w800)),
              if (x.blank > 0) Text('${x.blank} B', style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w800)),
              if (showReason)
                for (final e in mistakeReasons.entries)
                  if ((why[e.key] ?? 0) > 0) Tag('${e.value} ${why[e.key]}', color: _reasonColor(e.key)),
            ]),
          ]),
        ),
        const SizedBox(width: 6),
        if (x.complete)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.verified_rounded, color: p.success),
          )
        else
          Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Hepsini kontrol ettim',
              onPressed: () => quickCheckAll(context, x),
              icon: Icon(x.started ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded, color: x.started ? p.accent : p.muted),
            ),
            Text('${x.done}/${x.todo}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: x.started ? p.accent : p.faint)),
          ]),
      ]),
    );
  }
}

WrongReview _copy(WrongReview? r) => r == null ? WrongReview() : WrongReview.fromJson(r.toJson());

/// Tek dokunuş: bu kaydın bütün yanlış + boşlarını kontrol edildi yapar; "Geri al" ile döner.
void quickCheckAll(BuildContext context, MistakeItem x) {
  final s = AppScope.read(context);
  HapticFeedback.mediumImpact();
  final before = _copy(s.reviews[x.id]);
  final leftBefore = buildMistakes(s).left;
  final r = _copy(s.reviews[x.id])..done = x.todo;
  s.setReview(x.id, r);
  final leftNow = leftBefore - x.left;
  if (leftNow <= 0 && leftBefore > 0) {
    celebrate(context, title: 'Bütün yanlışlar kontrol edildi', subtitle: 'Bekleyen kalmadı. Aynı hataları bir daha yapmazsın.', big: true);
  } else {
    celebrate(context, title: '${x.todo} soru kontrol edildi', subtitle: leftNow > 0 ? '${fmtInt(leftNow)} soru kaldı' : null);
  }
  toast(context, '${x.title}: kontrol edildi', action: 'Geri al', onAction: () => s.setReview(x.id, before));
}

/// Kontrol sayfası: kaçını kontrol ettin, neden yanlış yaptın, ne öğrendin.
Future<void> showMistakeReview(BuildContext context, MistakeItem item) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ReviewSheet(item: item),
  );
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.item});
  final MistakeItem item;
  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final WrongReview r = _copy(AppScope.read(context).reviews[widget.item.id]);
  late final note = TextEditingController(text: r.note);
  late int done = math.min(r.done, widget.item.todo);

  int get todo => widget.item.todo;
  int get whySum => mistakeReasons.keys.fold(0, (a, k) => a + (r.why[k] ?? 0));

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void save() {
    final s = AppScope.read(context);
    final leftBefore = buildMistakes(s).left;
    final wasLeft = widget.item.left;
    r
      ..done = done
      ..note = note.text.trim();
    r.why.removeWhere((k, v) => v <= 0);
    s.setReview(widget.item.id, r);
    final nav = Navigator.of(context);
    final gained = wasLeft - (todo - done);
    nav.pop();
    if (gained > 0) {
      final leftNow = leftBefore - gained;
      if (leftNow <= 0) {
        celebrate(context, title: 'Bütün yanlışlar kontrol edildi', subtitle: 'Bekleyen kalmadı.', big: true);
      } else if (done >= todo) {
        celebrate(context, title: 'Bu kayıt tamam', subtitle: '${fmtInt(leftNow)} soru kaldı');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final x = widget.item;
    final s = AppScope.read(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(width: 4, height: 40, decoration: BoxDecoration(color: x.color, borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                Text('${x.subtitle.isEmpty ? '' : '${x.subtitle} • '}${dayWord(dayOf(x.date))}', style: TextStyle(color: p.muted, fontSize: 12.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _Num(label: 'Soru', value: x.questions, color: p.text)),
            Expanded(child: _Num(label: 'Doğru', value: x.correct, color: p.success)),
            Expanded(child: _Num(label: 'Yanlış', value: x.wrong, color: p.danger)),
            Expanded(child: _Num(label: 'Boş', value: x.blank, color: p.muted)),
          ]),
          const SizedBox(height: 18),
          Text('Kaç tanesini kontrol ettin?', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 4),
          Text('Yanlış ve boş soruların toplamı $todo. Çözümüne baktığın, doğrusunu anladığın soruları say.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 10),
          Row(children: [
            _StepBtn(icon: Icons.remove_rounded, onTap: done > 0 ? () => setState(() => done--) : null),
            Expanded(
              child: Column(children: [
                Text('$done / $todo', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: done >= todo ? p.success : p.text)),
                const SizedBox(height: 6),
                Bar(value: todo == 0 ? 0 : done / todo, color: done >= todo ? p.success : p.accent, height: 8),
              ]),
            ),
            _StepBtn(icon: Icons.add_rounded, onTap: done < todo ? () => setState(() => done++) : null),
          ]),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: done >= todo ? null : () => setState(() => done = todo),
            icon: const Icon(Icons.done_all_rounded, size: 18),
            label: const Text('Hepsini kontrol ettim'),
          ),
          const SizedBox(height: 20),
          Text('Neden yanlış yaptın? (isteğe bağlı)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 4),
          Text('Her yanlış için bir neden seç. Zamanla en çok neyden puan kaybettiğin çıkar.', style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 8),
          for (final e in mistakeReasons.entries)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                decoration: BoxDecoration(
                  color: (r.why[e.key] ?? 0) > 0 ? _reasonColor(e.key).withValues(alpha: 0.12) : p.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: (r.why[e.key] ?? 0) > 0 ? _reasonColor(e.key).withValues(alpha: 0.5) : p.border),
                ),
                child: Row(children: [
                  Icon(_reasonIcon(e.key), size: 20, color: _reasonColor(e.key)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.value, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(mistakeReasonHints[e.key]!, style: TextStyle(color: p.muted, fontSize: 11.5)),
                    ]),
                  ),
                  _StepBtn(
                    small: true,
                    icon: Icons.remove_rounded,
                    onTap: (r.why[e.key] ?? 0) > 0 ? () => setState(() => r.why[e.key] = (r.why[e.key] ?? 0) - 1) : null,
                  ),
                  SizedBox(
                    width: 28,
                    child: Text('${r.why[e.key] ?? 0}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
                  _StepBtn(
                    small: true,
                    icon: Icons.add_rounded,
                    onTap: whySum < todo
                        ? () => setState(() {
                              r.why[e.key] = (r.why[e.key] ?? 0) + 1;
                              done = math.max(done, whySum);
                            })
                        : null,
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 18),
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Ne öğrendin? (isteğe bağlı)',
              hintText: 'Örn. türevde zincir kuralını unuttum; işaret hatası yaptım',
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            if (x.log != null)
              TextButton.icon(
                onPressed: () {
                  final l = x.log!;
                  Navigator.of(context).pop();
                  showLogEditSheet(context, l, state: s);
                },
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('D/Y düzelt'),
              ),
            const Spacer(),
            FilledButton.icon(onPressed: save, icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Kaydet')),
          ]),
        ],
      ),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(children: [
      Text('$value', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
      Text(label, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
    ]);
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap, this.small = false});
  final IconData icon;
  final VoidCallback? onTap;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final d = small ? 34.0 : 48.0;
    return Material(
      color: onTap == null ? p.surface : p.accent.withValues(alpha: 0.16),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: SizedBox(width: d, height: d, child: Icon(icon, size: small ? 18 : 24, color: onTap == null ? p.faint : p.accent)),
      ),
    );
  }
}

/// Koç ekranındaki giriş kartı.
class MistakesCard extends StatelessWidget {
  const MistakesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildMistakes(s);
    return Panel(
      onTap: () => openMistakes(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.fact_check_rounded, color: p.accent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text('YANLIŞ KONTROLÜ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted)),
          ),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ]),
        const SizedBox(height: 8),
        Text(
          r.todo == 0
              ? 'Soru girip doğru / yanlış yazdıkça yanlışların burada birikir.'
              : r.left == 0
                  ? 'Bütün yanlışlar kontrol edildi'
                  : '${fmtInt(r.left)} soru kontrol bekliyor',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.3),
        ),
        if (r.todo > 0) ...[
          const SizedBox(height: 10),
          Bar(value: r.done / r.todo, color: r.left == 0 ? p.success : p.accent),
          const SizedBox(height: 6),
          Text(
            '${fmtInt(r.done)} / ${fmtInt(r.todo)} kontrol edildi${r.ungraded.isEmpty ? '' : ' • ${r.ungraded.length} kayıtta D/Y eksik'}',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
        ],
      ]),
    );
  }
}

/// Bugün ekranındaki katlanır bölüm: son bekleyen 3 kayıt + "Hepsini gör".
class MistakesPreview extends StatelessWidget {
  const MistakesPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = buildMistakes(s);
    final list = r.pending.take(3).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MistakeSummary(report: r, compact: true),
      const SizedBox(height: 8),
      for (final x in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: MistakeRow(item: x)),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => openMistakes(context),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Hepsini gör'),
        ),
      ),
    ]);
  }
}
