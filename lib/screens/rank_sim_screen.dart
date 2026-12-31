// Sıralama simülatörü ekranı: OBP, 1 netin değeri, A/B/C senaryoları (aralıkla), konu kazançları ve veri kaynakları.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../goal.dart' show fmtRank;
import '../rank_model.dart';
import '../rank_sim.dart';
import '../theme.dart';
import '../widgets/common.dart';

void openRankSim(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RankSimScreen()));
}

String _n1(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
String _n2(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

/// Kısa kart: A senaryosunun aralığı + OBP uyarısı. Dokununca simülatör.
class RankSimCard extends StatelessWidget {
  const RankSimCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = simulate(s);
    if (r == null) return const SizedBox.shrink();
    final a = r.a.range;
    return Panel(
      onTap: () => openRankSim(context),
      borderColor: p.info.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.leaderboard_rounded, color: p.info, size: 20),
              const SizedBox(width: 8),
              const Expanded(child: Text('Sıralama simülatörü', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
          const SizedBox(height: 8),
          Text('Şu anki netlerinle büyük ihtimalle ${fmtRank(a.best)} – ${fmtRank(a.worst)} arası',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text('En olası ~${fmtRank(a.mid)}. sıra • ${_n1(a.scoreMid)} puan (OBP dahil) • YÖK Atlas 2024–2025 gerçek verisi',
              style: TextStyle(color: p.muted, fontSize: 12)),
          if (r.obpAssumed) ...[
            const SizedBox(height: 8),
            Text('Diploma notunu girmedin: OBP tahmini kullanıldı. Dokun, gir.', style: TextStyle(color: p.danger, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ],
      ),
    );
  }
}

class RankSimScreen extends StatefulWidget {
  const RankSimScreen({super.key});

  @override
  State<RankSimScreen> createState() => _RankSimScreenState();
}

class _RankSimScreenState extends State<RankSimScreen> {
  static int view = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = simulate(s);
    return Scaffold(
      appBar: AppBar(title: const Text('Sıralama simülatörü')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Senaryolar')),
              ButtonSegment(value: 1, label: Text('Konular')),
              ButtonSegment(value: 2, label: Text('Veri')),
            ],
            selected: {view},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => view = v.first),
          ),
          const SizedBox(height: 12),
          if (r == null)
            const Panel(child: Text('İlk TYT ya da AYT denemeni girince simülatör çalışır.'))
          else if (view == 0) ...[
            _ObpPanel(r: r),
            const SizedBox(height: 12),
            _OneNetPanel(r: r),
            const SectionTitle('Senaryolar'),
            _ScenarioCard(sc: r.a, color: Palette.of(context).accent),
            if (r.bDone != null) ...[const SizedBox(height: 10), _ScenarioCard(sc: r.bDone!, color: Palette.of(context).success, base: r.a)],
            if (r.bPlan != null) ...[const SizedBox(height: 10), _ScenarioCard(sc: r.bPlan!, color: Palette.of(context).success, base: r.a)],
            if (r.bDone == null && r.bPlan == null) ...[
              const SizedBox(height: 10),
              const Panel(child: Text('B: Son denemenden sonra bitirdiğin ya da planladığın konu yok. Konuyu bitirince (durum: bitti + kayıt) burada görünür.')),
            ],
            const SizedBox(height: 10),
            if (r.c != null) _ScenarioCard(sc: r.c!, color: Palette.of(context).info, base: r.a) else const _NoGoal(),
            const SizedBox(height: 8),
            _TargetButton(r: r),
            const SizedBox(height: 14),
            _HowToRead(r: r),
          ] else if (view == 1)
            _TopicsView(r: r)
          else
            _DataView(r: r),
        ],
      ),
    );
  }
}

class _ObpPanel extends StatelessWidget {
  const _ObpPanel({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final d = s.settings.diplomaEstimate;
    return Panel(
      borderColor: r.obpAssumed ? p.danger.withValues(alpha: .5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('OBP (diploma notun)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              TextButton.icon(onPressed: () => editObp(context), icon: const Icon(Icons.edit_rounded, size: 18), label: Text(d == null ? 'Gir' : 'Düzenle')),
            ],
          ),
          Text(
            d == null
                ? 'Girmedin. Şu an o sıradaki yerleşenlerin medyan OBP\'si (${r.obp.toStringAsFixed(0)}) varsayılıyor.'
                : 'Diploma ${_n1(d.$1)}${d.$2 ? ' (eksik yıllar tahmin)' : ''} → OBP ${r.obp.toStringAsFixed(0)} × ${r.broken ? '0,06 (kırık)' : '0,12'} = +${_n1(r.a.range.obpPoints)} puan',
            style: TextStyle(color: r.obpAssumed ? p.danger : p.text, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.35),
          ),
          const SizedBox(height: 4),
          Text('Yerleştirme puanı = sınav puanı + OBP × 0,12 (geçen yıl bir programa yerleştiysen 0,06). OBP = diploma × 5.',
              style: TextStyle(color: p.muted, fontSize: 12, height: 1.35)),
        ],
      ),
    );
  }
}

/// Diploma / sınıf ortalamaları / kırık OBP düzenleme.
Future<void> editObp(BuildContext context) async {
  final s = AppScope.read(context);
  final st = s.settings;
  final ctrl = {for (final y in [9, 10, 11, 12]) y: TextEditingController(text: st.grades[y]?.toStringAsFixed(st.grades[y]! % 1 == 0 ? 0 : 1) ?? '')};
  final dip = TextEditingController(text: st.diploma?.toStringAsFixed(1) ?? '');
  var broken = st.obpBroken;
  double? parse(String t) {
    final v = double.tryParse(t.trim().replaceAll(',', '.'));
    return v == null || v < 50 || v > 100 ? null : v;
  }

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final p = Palette.of(ctx);
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Diploma notu ve OBP', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 4),
              Text('Sınıf yıl sonu ortalamalarını gir (50–100). Henüz bitmeyen yıllar son bildiğin ortalamayla tahmin edilir.',
                  style: TextStyle(color: p.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final y in [9, 10, 11, 12])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: TextField(
                          controller: ctrl[y],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                          decoration: InputDecoration(labelText: '$y. sınıf', isDense: true, border: const OutlineInputBorder()),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dip,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Ya da diploma notunu doğrudan yaz (isteğe bağlı)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: broken,
                onChanged: (v) => set(() => broken = v),
                title: const Text('Geçen yıl bir programa yerleştim (kırık OBP, × 0,06)'),
              ),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
            ],
          )),
        );
      },
    ),
  );
  if (ok != true) return;
  s.updateSettings((x) {
    x.grades.clear();
    for (final e in ctrl.entries) {
      final v = parse(e.value.text);
      if (v != null) x.grades[e.key] = v;
    }
    x.diploma = parse(dip.text);
    x.obpBroken = broken;
  });
}

/// "1 net" vurgusu: her bölümde 1 net kaç puan, kaç kişi; diploma ile kıyas.
class _OneNetPanel extends StatelessWidget {
  const _OneNetPanel({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tm = r.model;
    final rows = [
      for (final k in tm.keys)
        if ((sectionMax[k] ?? 0) - (r.a.nets[k] ?? 0) >= 1) (k, oneNet(tm, r.a.nets, r.obp, k, broken: r.broken)),
    ]..sort((a, b) => b.$2.people.compareTo(a.$2.people));
    if (rows.isEmpty) return const SizedBox.shrink();
    final top = rows.first;
    final dipPts = 5 * obpCoef(r.broken); // 1 diploma puanı
    final perNetDip = top.$2.points / dipPts;
    return Panel(
      color: p.success.withValues(alpha: 0.08),
      borderColor: p.success.withValues(alpha: .45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: p.success),
              const SizedBox(width: 6),
              const Expanded(child: Text('1 net bile çok şey değiştirir', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5))),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Şu an bulunduğun yerde '),
              TextSpan(text: '${sectionLabel[top.$1]}\'te 1 net = +${_n2(top.$2.points)} puan ≈ ${fmtRank(top.$2.people)} kişinin önüne geçmek. ',
                  style: TextStyle(fontWeight: FontWeight.w900, color: p.success)),
              TextSpan(
                  text: 'Diploma notunu 1 puan artırmak ise yalnızca +${_n2(dipPts)} puan: 1 net, diplomada ~${perNetDip.round()} puana bedel. '
                      'OBP\'n düşük olsa bile netle kapatırsın.'),
            ]),
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(sectionLabel[row.$1] ?? row.$1, style: const TextStyle(fontSize: 13))),
                  Text('+${_n2(row.$2.points)} puan', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  SizedBox(
                    width: 104,
                    child: Text('≈ ${fmtRank(row.$2.people)} kişi',
                        textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: p.success)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Text('Puan değerleri YÖK Atlas 2024–2025 gerçek verisinden: o yıl 1 netin ortalama puan karşılığı. Kişi sayısı senin şu anki puanına göre.',
              style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.35)),
        ],
      ),
    );
  }
}

class _RangeBar extends StatelessWidget {
  const _RangeBar({required this.range, required this.color});
  final RankRange range;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('İyi gün', style: TextStyle(color: p.muted, fontSize: 11)),
              Text('${fmtRank(range.best)}.', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: Column(
            children: [
              Text('En olası', style: TextStyle(color: p.muted, fontSize: 11)),
              Text('${fmtRank(range.mid)}.', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: color)),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Kötü gün', style: TextStyle(color: p.muted, fontSize: 11)),
              Text('${fmtRank(range.worst)}.', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard({required this.sc, required this.color, this.base});
  final Scenario sc;
  final Color color;
  final Scenario? base;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rg = sc.range;
    double tot(bool tyt) => sc.nets.entries.where((e) => e.key.startsWith('tyt') == tyt).fold(0.0, (a, e) => a + e.value);
    final diff = base == null ? null : base!.range.mid - rg.mid;
    return Panel(
      borderColor: color.withValues(alpha: .45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                child: Text(sc.code, style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(sc.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
              if (diff != null && diff > 0) Tag('${fmtRank(diff)} kişi önde', color: p.success),
            ],
          ),
          const SizedBox(height: 12),
          _RangeBar(range: rg, color: color),
          const SizedBox(height: 10),
          Text(
            'TYT ${_n1(tot(true))} + AYT ${_n1(tot(false))} net • puan ${_n1(rg.scoreLo)}–${_n1(rg.scoreHi)} (OBP +${_n1(rg.obpPoints)} dahil)',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            [for (final e in rg.byYear.entries) '${e.key} verisiyle ${_n1(e.value.$1)} puan → ${fmtRank(e.value.$2)}.'].join('  •  '),
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          if (sc.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sc.note, style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.35)),
          ],
          if (sc.gains.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Konu kazancı (model): +${_n2(sc.gains.fold(0.0, (a, g) => a + g.mean))} net (aralık ${_n2(sc.gains.fold(0.0, (a, g) => a + g.lo))}–${_n2(sc.gains.fold(0.0, (a, g) => a + g.hi))})',
              style: TextStyle(color: p.success, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoGoal extends StatelessWidget {
  const _NoGoal();

  @override
  Widget build(BuildContext context) => const Panel(
        child: Text('C: Hedef bölüm seçmedin ve hedef net girmedin. Aşağıdan hedef netlerini gir ya da Hedef ekranından bölüm seç.'),
      );
}

class _TargetButton extends StatelessWidget {
  const _TargetButton({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _editTargets(context, r),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(s.settings.targetNets.isEmpty ? 'C için hedef netlerimi gir' : 'Hedef netlerimi düzenle'),
          ),
        ),
        if (s.settings.targetNets.isNotEmpty) ...[
          const SizedBox(width: 8),
          TextButton(onPressed: () => s.updateSettings((x) => x.targetNets.clear()), child: const Text('Sıfırla')),
        ],
      ],
    );
  }
}

Future<void> _editTargets(BuildContext context, SimResult r) async {
  final s = AppScope.read(context);
  final start = r.c?.nets ?? r.a.nets;
  final ctrl = {for (final k in r.model.keys) k: TextEditingController(text: (s.settings.targetNets[k] ?? start[k] ?? 0).toStringAsFixed(1))};
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Hedef netlerin (C senaryosu)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final k in r.model.keys)
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: ctrl[k],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: '${sectionLabel[k]} (/${sectionMax[k]})', isDense: true, border: const OutlineInputBorder()),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hesapla')),
        ],
      )),
    ),
  );
  if (ok != true) return;
  s.updateSettings((x) {
    x.targetNets.clear();
    for (final e in ctrl.entries) {
      final v = double.tryParse(e.value.text.trim().replaceAll(',', '.'));
      if (v != null) x.targetNets[e.key] = v.clamp(-10, (sectionMax[e.key] ?? 120).toDouble()).toDouble();
    }
  });
}

class _HowToRead extends StatelessWidget {
  const _HowToRead({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Nasıl okunur?', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            '• "İyi gün – kötü gün": senin deneme dalgalanman, yıllar arası fark (2024 ↔ 2025) ve modelin hatası birlikte '
            '1.200 kez denendi; sonuçların %80\'i bu aralıkta.\n'
            '• ${r.profile.sigmaNote}\n'
            '• Sıralama, YÖK Atlas\'taki gerçek "puan → başarı sırası" eşleşmelerinden; 1 netin puan değeri yerleşenlerin gerçek netlerinden. '
            'Elle girilmiş eğri ya da konu başına sabit net yok.\n'
            '• 2028 YKS\'de soru tipi, zorluk ve aday sayısı değişebilir: bu bir tahmin, garanti değil.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _TopicsView extends StatelessWidget {
  const _TopicsView({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final done = r.bDone?.gains ?? const <TopicGain>[];
    final plan = r.bPlan?.gains ?? const <TopicGain>[];
    Widget row(TopicGain g) {
      final alone = quickRank(r.model, addGains(r.a.nets, [g.item]), r.obp, broken: r.broken).rank;
      final now = quickRank(r.model, r.a.nets, r.obp, broken: r.broken).rank;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(g.topic.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                Text('+${_n2(g.mean)} net', style: TextStyle(color: p.success, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 2),
            Text('Aralık ${_n2(g.lo)}–${_n2(g.hi)} net • tek başına ~${fmtRank((now - alone).clamp(0, 1 << 30))} kişi öne',
                style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Tag(g.freq.compiled ? 'Resmî değil – derleme' : 'Model varsayımı', color: g.freq.compiled ? p.info : p.muted),
                Tag('yılda ~${_n2(g.freq.perExam)} soru'),
                Tag('hata oranın %${(g.p * 100).round()}'),
                Tag('öğrenme ×${_n1(learnK)} (${_n1(learnLo)}–${_n1(learnHi)})'),
              ],
            ),
            const SizedBox(height: 3),
            Text('${g.freq.label}. Hata oranı: ${g.pNote}.', style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.35)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Text(
            'Konu kazancı = yılda gelen soru × senin hata oranın × öğrenme katsayısı × (yanlış→doğru 1,25 / boş→doğru 1). '
            'Her YKS sorusu tek konuya yazılır; bir bölümün toplam kazancı boş kalan neti geçemez. Sabit "+1/+2 net" yok.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.45),
          ),
        ),
        if (done.isNotEmpty) ...[
          const SectionTitle('Tamamladıkların (son denemeden sonra)'),
          Panel(child: Column(children: [for (final g in done) row(g)])),
        ],
        if (plan.isNotEmpty) ...[
          const SectionTitle('Planladıkların (açık eksikler ve bu hafta)'),
          Panel(child: Column(children: [for (final g in plan) row(g)])),
        ],
        if (done.isEmpty && plan.isEmpty) const Panel(child: Text('Henüz tamamlanan ya da planlanan konu yok.')),
      ],
    );
  }
}

class _DataView extends StatelessWidget {
  const _DataView({required this.r});
  final SimResult r;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final d = YksData.instance!;
    final tm = r.model;
    final bt = tm.backtest;
    TextStyle small = TextStyle(color: p.muted, fontSize: 12, height: 1.4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Kaynaklar'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in d.sources.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• ${e.value}', style: const TextStyle(fontSize: 12.5, height: 1.35)),
                ),
              Text('Veri indirme tarihi: ${d.fetched}. Model: ${tm.type}.', style: small),
            ],
          ),
        ),
        const SectionTitle('Model doğruluğu (resmî veriyle)'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final y in tm.yearList)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '$y: ${tm.years[y]!.n} program • net→puan R² ${tm.years[y]!.r2.toStringAsFixed(4)}, ortalama hata ${_n2(tm.years[y]!.mae)} puan • '
                    'puan→sıra ${tm.years[y]!.curveN} eşleşme, medyan sapma %${_n2(tm.years[y]!.curveErr ?? 0)}',
                    style: const TextStyle(fontSize: 12.5, height: 1.35),
                  ),
                ),
              if (bt != null)
                Text(
                  'Yıllar arası test: ${bt.label}. Puan hatası ortalama ${_n2(bt.scoreMAE)}; aynı puan 2025\'te medyan %${_n1(bt.rankMedianAbsPct)} '
                  'farklı sıraya denk geldi. Bu yüzden sonuç tek sayı değil aralık.',
                  style: small,
                ),
            ],
          ),
        ),
        const SectionTitle('Gerçek programlarla karşılaştırma'),
        for (final y in tm.yearList)
          for (final c in tm.years[y]!.checks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: () {
                  final ym = tm.years[y]!;
                  final pred = ym.examScore(c.nets) + c.obp * 0.12;
                  final rank = ym.rankAt(pred).round();
                  final dr = (rank / c.rank - 1) * 100;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('$y • ${c.university} – ${c.program}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      const SizedBox(height: 3),
                      Text(
                        'Yerleşen son aday: TYT ${_n1(c.nets.entries.where((e) => e.key.startsWith('tyt')).fold(0.0, (a, e) => a + e.value))} + '
                        'AYT ${_n1(c.nets.entries.where((e) => !e.key.startsWith('tyt')).fold(0.0, (a, e) => a + e.value))} net, OBP ${c.obp.toStringAsFixed(0)}',
                        style: small,
                      ),
                      Text(
                        'Gerçek: ${_n2(c.score)} puan, ${fmtRank(c.rank)}.  •  Model: ${_n2(pred)} puan, ${fmtRank(rank)}.  •  '
                        'Sapma ${pred - c.score >= 0 ? '+' : ''}${_n2(pred - c.score)} puan, ${dr >= 0 ? '+' : ''}${_n1(dr)}%',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  );
                }(),
              ),
            ),
        const SectionTitle('ÖSYM 2026 (bilgi)'),
        Panel(
          child: Text(
            '${d.osym['source']}: TYT\'ye giren geçerli aday ${fmtRank(d.osym['candidates']['TYT'] as int)}, AYT ${fmtRank(d.osym['candidates']['AYT'] as int)}. '
            'TYT Temel Matematik ortalaması 40 soruda ${d.osym['tests']['tyt-mat'][1]} net, AYT Matematik ${d.osym['tests']['ayt-mat'][1]} net. '
            'YÖK Atlas\'ta 2026 yerleşen netleri henüz yok; bu yüzden model 2024 ve 2025 ile kuruldu.',
            style: small,
          ),
        ),
        const SectionTitle('Açıkça bilinmesi gerekenler'),
        Panel(
          child: Text(
            '• Konu soru sıklığı resmî değildir: ÖSYM konu sınıflandırması yayımlamaz. Derleme (2018–2026) kullanıldı; derlemede adı geçmeyen konular "model varsayımı" etiketlidir.\n'
            '• ÖSYM 2024 ve 2025 sayısal bilgiler PDF\'lerinin adresine ulaşılamadı; çapraz kontrol 2026 PDF\'iyle yapıldı.\n'
            '• Doğrulamadaki programlar modelin kurulduğu veriden; yıllar arası test ise dışarıdan bir sınamadır.',
            style: small,
          ),
        ),
      ],
    );
  }
}
