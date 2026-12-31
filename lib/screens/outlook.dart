import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../goal.dart' show fmtRank, fmtH;
import '../models.dart';
import '../projections.dart';
import '../rank_sim.dart' show topicFreq, TopicWeights;
import '../theme.dart';
import '../util.dart' show fmtInt, fmtMinutes, today;
import '../widgets/common.dart';
import 'goal_screen.dart' show atlasNetsFor;

const _amber = Color(0xFFF59E0B);
const _gold = Color(0xFFFBBF24);

Color verdictColor(Palette p, int level) => switch (level) {
      3 => p.success,
      2 => const Color(0xFF84CC16),
      1 => _amber,
      _ => p.danger,
    };

String _pct(double v) => '%${(v * 100).round()}';
String _n(double v) => v.toStringAsFixed(v.abs() >= 10 ? 0 : 1).replaceAll('.', ',');

// ---------------------------------------------------------------------------
// Hız göstergesi (yarım daire)
// ---------------------------------------------------------------------------

class Gauge extends StatelessWidget {
  const Gauge({super.key, required this.value, required this.color, required this.label, this.sub, this.size = 130, this.marks = const [.5, .7, .85]});
  final double value;
  final Color color;
  final String label;
  final String? sub;
  final double size;
  final List<double> marks;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: size,
      height: size * .62,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(
          painter: _GaugePainter(v, color, p.border, p.muted, marks, [p.danger, _amber, const Color(0xFF84CC16), p.success]),
          child: Align(
            alignment: const Alignment(0, 1),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: TextStyle(fontSize: size * .17, fontWeight: FontWeight.w900, color: color, height: 1)),
              if (sub != null) Text(sub!, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.v, this.color, this.track, this.tick, this.marks, this.zones);
  final double v;
  final Color color, track, tick;
  final List<double> marks;
  final List<Color> zones;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width / 2, size.height) - 8;
    final c = Offset(size.width / 2, size.height - 4);
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = r * .16;
    // Bölgeler (soluk)
    final edges = [0.0, ...marks, 1.0];
    for (var i = 0; i < edges.length - 1 && i < zones.length; i++) {
      canvas.drawArc(
        rect,
        math.pi + math.pi * edges[i],
        math.pi * (edges[i + 1] - edges[i]),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = zones[i].withValues(alpha: .22),
      );
    }
    canvas.drawArc(
      rect,
      math.pi,
      math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    // Uçta topuz
    final a = math.pi + math.pi * v;
    final tip = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(tip, stroke * .75, Paint()..color = color);
    canvas.drawCircle(tip, stroke * .35, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _GaugePainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------------------
// Küçük çizgi grafik (oturum oturum doğru oranı)
// ---------------------------------------------------------------------------

class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.target, this.height = 70});
  final List<double> values;
  final Color color;
  final double? target;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: height,
      child: CustomPaint(size: Size.infinite, painter: _SparkPainter(values, color, target, p.border, p.faint)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color, this.target, this.grid, this.faint);
  final List<double> v;
  final Color color, grid, faint;
  final double? target;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 4, w = size.width;
    double y(double x) => 2 + h * (1 - x.clamp(0, 1));
    canvas.drawLine(Offset(0, y(0)), Offset(w, y(0)), Paint()..color = grid);
    if (target != null) {
      final dy = y(target!);
      for (var x = 0.0; x < w; x += 8) {
        canvas.drawLine(Offset(x, dy), Offset(math.min(w, x + 4), dy), Paint()
          ..color = _gold
          ..strokeWidth = 1.2);
      }
    }
    if (v.isEmpty) return;
    final step = v.length == 1 ? 0.0 : w / (v.length - 1);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final o = Offset(v.length == 1 ? w / 2 : step * i, y(v[i]));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = color);
    for (var i = 0; i < v.length; i++) {
      canvas.drawCircle(Offset(v.length == 1 ? w / 2 : step * i, y(v[i])), i == v.length - 1 ? 4 : 2.6, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------------------
// Konu kartı: son N soru + bitirirsen
// ---------------------------------------------------------------------------

/// Konu listesinde küçük renkli etiket: son 25 soruda doğru oranın.
Widget? topicAccTag(BuildContext context, String topicId) {
  final s = AppScope.of(context);
  final a = recentAccuracy(s, topicId, 25);
  if (a.questions < 5) return null;
  final (name, lv) = accVerdict(a.acc!);
  return Tag('${_pct(a.acc!)} $name', color: verdictColor(Palette.of(context), lv));
}

class TopicOutlookCard extends StatefulWidget {
  TopicOutlookCard({super.key, required Topic topic})
      : topics = [topic],
        title = null;

  /// Bir tema ya da dersin tamamı.
  const TopicOutlookCard.group({super.key, required this.topics, required this.title});
  final List<Topic> topics;
  final String? title;

  @override
  State<TopicOutlookCard> createState() => _TopicOutlookCardState();
}

class _TopicOutlookCardState extends State<TopicOutlookCard> {
  int n = 25;
  double target = .85;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final group = widget.topics.length > 1;
    final a = recentAccuracyOf(s, {for (final t in widget.topics) t.id}, n);
    final acc = a.acc;
    final (vName, vLv) = acc == null ? ('Veri yok', -1) : accVerdict(acc);
    final vc = acc == null ? p.faint : verdictColor(p, vLv);
    final o = groupOutlook(s, widget.topics, targetAcc: target);
    final perExam = o.perExam;

    Widget head(String x) => Text(x, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6));

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: acc == null ? null : vc.withValues(alpha: .5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: head(widget.title ?? 'BU KONUDA NE DURUMDASIN')),
          for (final k in const [10, 25, 50])
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ChoiceChip(
                label: Text('son $k'),
                selected: n == k,
                visualDensity: VisualDensity.compact,
                labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                onSelected: (_) => setState(() => n = k),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Gauge(value: acc ?? 0, color: vc, label: acc == null ? '—' : _pct(acc), sub: vName, size: 128),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                acc == null
                    ? 'Soru çözüp doğru/yanlış girdikçe dolar.'
                    : 'Son ${a.questions.round()} soru: ${a.correct.round()} D • ${a.wrong.round()} Y'
                        '${a.questions - a.correct - a.wrong >= 1 ? ' • ${(a.questions - a.correct - a.wrong).round()} B' : ''}',
                style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Sparkline(values: a.sessions, color: vc, target: .85, height: 54),
              Text('oturum oturum • sarı çizgi %85', style: TextStyle(fontSize: 10.5, color: p.faint)),
            ]),
          ),
        ]),
        const Divider(height: 22),
        Row(children: [
          Expanded(child: head(group ? 'HEPSİNİ BİTİRİRSEN (${widget.topics.length} konu)' : 'BİTİRİRSEN')),
          Text('hedef doğru ', style: TextStyle(color: p.muted, fontSize: 12)),
          Text(_pct(target), style: TextStyle(fontWeight: FontWeight.w900, color: p.accent)),
        ]),
        Slider(
          value: target,
          min: .5,
          max: 1,
          divisions: 10,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            setState(() => target = v);
          },
        ),
        // YKS'de bu konudan çıkan sorular: kutular, dolu = doğru yaparsın
        if (group)
          Text('Çıkmış sorular: yılda ~${_n(perExam)} soru (2018–2026)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))
        else
          FreqInfo(topic: widget.topics.first),
        const SizedBox(height: 6),
        _QuestionBoxes(total: perExam, now: o.correctNow, target: o.correctTarget),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Compare(label: 'Bu konudan net', now: _n(o.netNow), then: _n(o.netTarget), up: o.gain >= 0)),
          const SizedBox(width: 8),
          Expanded(
            child: o.rankNow == null
                ? _Compare(label: 'Sıralama', now: '—', then: 'deneme gir', up: true)
                : _Compare(label: 'Sıralama', now: fmtRank(o.rankNow!), then: fmtRank(o.rankTarget!), up: o.people > 0),
          ),
        ]),
        if (o.people > 0) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: p.success.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              Icon(Icons.trending_up_rounded, color: p.success, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Bugün girsen ~${fmtRank(o.people)} kişinin önüne geçersin',
                    style: TextStyle(color: p.success, fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ]),
          ),
        ],
        if (!group) ...[
          const Divider(height: 22),
          TopicBudgetBlock(topic: widget.topics.first),
        ],
        const SizedBox(height: 4),
        Text(
          'Şu an: ${_pct(o.nowAcc)} ${o.nowFromOwn ? '(kendi sorularından)' : '(deneme/ders ortalamandan tahmin)'} • son denemenin netlerine '
          '${group ? 'bu konuların' : 'bu konunun'} farkı eklenip YÖK Atlas 2024–2025 eğrisiyle sıralandı. Her soruyu cevapladığın varsayıldı.',
          style: TextStyle(color: p.faint, fontSize: 10.5),
        ),
      ]),
    );
  }
}

class _QuestionBoxes extends StatelessWidget {
  const _QuestionBoxes({required this.total, required this.now, required this.target});
  final double total, now, target;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = math.max(1, total.ceil());
    final scale = n > 20 ? n / 20 : 1.0; // çok soruluysa kutu başına birden fazla soru
    final boxes = (n / scale).ceil();
    Widget box(double fillNow, double fillT) => Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: p.border)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            FractionallySizedBox(widthFactor: fillT.clamp(0, 1), child: Container(color: p.success.withValues(alpha: .35))),
            FractionallySizedBox(widthFactor: fillNow.clamp(0, 1), child: Container(color: p.success)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (var i = 0; i < boxes; i++) box(now / scale - i, target / scale - i),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Container(width: 10, height: 10, color: p.success),
        Text(' şu an ~${_n(now)} doğru   ', style: TextStyle(fontSize: 11, color: p.muted)),
        Container(width: 10, height: 10, color: p.success.withValues(alpha: .35)),
        Text(' bitirince ~${_n(target)} doğru', style: TextStyle(fontSize: 11, color: p.muted)),
        if (scale > 1) Text('  (1 kutu ≈ ${_n(scale)} soru)', style: TextStyle(fontSize: 11, color: p.faint)),
      ]),
    ]);
  }
}

class _Compare extends StatelessWidget {
  const _Compare({required this.label, required this.now, required this.then, required this.up});
  final String label, now, then;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(children: [
            Text(now, style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 15)),
            Icon(Icons.arrow_forward_rounded, size: 16, color: up ? p.success : p.danger),
            Text(then, style: TextStyle(color: up ? p.success : p.danger, fontWeight: FontWeight.w900, fontSize: 17)),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Günlük saat → hedef sıralaman (çizgi grafik)
// ---------------------------------------------------------------------------

class HoursOutlookPanel extends StatelessWidget {
  const HoursOutlookPanel({super.key, required this.minutes, this.compact = false});
  final int minutes;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = s.settings.goal;
    if (g == null) return const SizedBox.shrink();
    final o = hoursOutlook(s, atlasNets: atlasNetsFor(g));
    if (o == null) return const SizedBox.shrink();
    final d = detailedHours(s);
    final h = minutes / 60;
    final pt = d?.at(h);
    final curve = d == null ? const <DetailedPoint>[] : [for (var x = 1; x <= 9; x++) d.at(x.toDouble(), draws: 250)];
    // Senin verinle gereken saat: büyük ihtimalle sıranın hedefe indiği ilk saat.
    double? dataNeed;
    for (var i = 0; i < curve.length; i++) {
      if (curve[i].range.mid <= g.rank) {
        if (i == 0) {
          dataNeed = curve[0].h;
        } else {
          final a = math.log(curve[i - 1].range.mid), b = math.log(curve[i].range.mid), t = math.log(g.rank);
          dataNeed = curve[i - 1].h + (a - t) / math.max(1e-9, a - b);
        }
        break;
      }
    }
    final need = d == null ? o.needH : (dataNeed ?? 99);
    final ok = h >= need - 0.01;
    final c = ok ? p.success : (h >= need * .75 ? _amber : p.danger);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: .45))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.flag_rounded, color: p.accent, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text('${g.program} • ilk ${fmtRank(g.rank)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Gauge(
            value: (h / (math.min(need, 9) * 1.5)).clamp(0, 1),
            color: c,
            label: fmtH(h),
            sub: ok ? 'yeterli' : (need > 9 ? 'yetmiyor' : 'gerekenden ${fmtH(need - h)} az'),
            size: 124,
            marks: const [.5, .6667, .8],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (d != null)
                Text(
                  dataNeed != null
                      ? 'Senin verinle hedefin için günde ~${fmtH(dataNeed)} (toplam)'
                      : 'Senin verinle günde 9 saat bile hedefe yetmiyor',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              Text(
                'Genel tempo (bu sıradakiler): günde ${fmtH(o.needH)}${o.fullNeedH > o.needH + .05 ? ', son düzlükte ${fmtH(o.fullNeedH)}' : ''}',
                style: TextStyle(color: d == null ? p.text : p.faint, fontSize: d == null ? 13 : 11, fontWeight: d == null ? FontWeight.w800 : FontWeight.w500),
              ),
              const SizedBox(height: 4),
              if (pt != null) ...[
                Text('Bu saatle sınavda büyük ihtimalle:', style: TextStyle(color: p.muted, fontSize: 12)),
                Text('~${fmtRank(pt.range.mid)}. sıra',
                    style: TextStyle(color: pt.range.mid <= g.rank ? p.success : c, fontWeight: FontWeight.w900, fontSize: 18)),
                Text('iyi gün ${fmtRank(pt.range.best)} • kötü gün ${fmtRank(pt.range.worst)}', style: TextStyle(color: p.muted, fontSize: 11.5)),
                Text('TYT ${pt.tyt.round()} • AYT ${pt.ayt.round()} net • ${pt.closed}/${d!.topicsOpen} açık konu kapanır',
                    style: TextStyle(color: p.muted, fontSize: 11.5)),
              ] else
                Text('Deneme girince saatine göre tahmini sıralaman çıkar.', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
        ]),
        if (curve.isNotEmpty && !compact) ...[
          const SizedBox(height: 8),
          SizedBox(height: 110, child: CustomPaint(size: Size.infinite, painter: _HoursPainter(curve, g.rank, h, pt, c, math.min(need, 9), p.border, p.muted, p.accent))),
          const SizedBox(height: 4),
          Text(
            'Yatay: günlük toplam saat (görevlerin dahil, her kayıt sayılır) • dikey: sıra, yukarısı daha iyi. Gri bant iyi gün–kötü gün aralığı, '
            'mor kesik çizgi hedef sıran.',
            style: TextStyle(color: p.faint, fontSize: 10.5),
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              dense: true,
              title: Text('Tahmin nasıl yapıldı?', style: TextStyle(color: p.accent, fontSize: 12.5, fontWeight: FontWeight.w700)),
              children: [
                Text(
                  '• Başlangıç: son TYT ve AYT denemenin bölüm netleri.\n'
                  '• Sınava ${d!.daysLeft} gün var. Günlük saatinin son 70 güne kadar %60\'ı, son 70 günde %25\'i yeni konu ve eksik kapatmaya gider; '
                  'kalanı tekrar, deneme ve paragrafa.\n'
                  '• Her konu için: YKS\'de yılda kaç soru çıktığı (çıkmış sorular), o konudaki kendi hata oranın ve denemelerde kaçırdıkların, '
                  'konuyu bitirmeye kalan süren (hiç başlamadıysan hedef sürenin 2,5 katı). Henüz müfredatta olmayan 12. sınıf AYT konuları da eklendi.\n'
                  '• Her konu turlarla çalışılır: 1. tur kaçırdıklarının ~yarısını kazandırır, her tekrar turu kalanın yarısını. '
                  'Saat başına en çok net getiren önce. Bütün konuların 1. turu ~${fmtInt(d.needAll.round())} saat (günde ~${fmtH(d.hoursForAll)}).\n'
                  '• Netler YÖK Atlas 2024–2025 puan→sıra eğrileri ve OBP\'nle sıraya çevrilir. Deneme dalgalanman, öğrenme hızı (%30–%70) '
                  've model hatası 400 kez çekilir: ortası "büyük ihtimalle", uçları iyi/kötü gün.\n'
                  '• Eklenmeyen: hız ve deneme pratiğinin ayrıca katkısı, sağlık/motivasyon düşüşleri. Deneme ve konu girdikçe tahmin keskinleşir.',
                  style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ]),
    );
  }
}

class _HoursPainter extends CustomPainter {
  _HoursPainter(this.pts, this.goalRank, this.h, this.sel, this.c, this.needH, this.grid, this.text, this.accent);
  final List<DetailedPoint> pts;
  final int goalRank;
  final double h, needH;
  final DetailedPoint? sel;
  final Color c, grid, text, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final x0 = pts.first.h, x1 = pts.last.h;
    final all = [for (final e in pts) ...[e.range.best, e.range.worst], goalRank];
    final lo = math.log(all.reduce(math.min).clamp(1, 1 << 30).toDouble()), hi = math.log(all.reduce(math.max).clamp(1, 1 << 30).toDouble());
    const left = 4.0, bottom = 14.0;
    final w = size.width - left, hgt = size.height - bottom;
    double px(double x) => left + w * (x - x0) / (x1 - x0);
    double py(int r) => hi == lo ? hgt / 2 : 4 + (hgt - 8) * (math.log(math.max(1, r).toDouble()) - lo) / (hi - lo);
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final e in pts) {
      canvas.drawLine(Offset(px(e.h), hgt), Offset(px(e.h), hgt + 3), Paint()..color = grid);
      tp.text = TextSpan(text: '${e.h.round()}s', style: TextStyle(color: text, fontSize: 9.5));
      tp.layout();
      tp.paint(canvas, Offset((px(e.h) - tp.width / 2).clamp(0, size.width - tp.width), hgt + 2));
    }
    canvas.drawLine(Offset(left, hgt), Offset(size.width, hgt), Paint()..color = grid);
    // Bant: iyi gün – kötü gün
    final band = Path()..moveTo(px(pts.first.h), py(pts.first.range.best));
    for (final e in pts) {
      band.lineTo(px(e.h), py(e.range.best));
    }
    for (final e in pts.reversed) {
      band.lineTo(px(e.h), py(e.range.worst));
    }
    band.close();
    canvas.drawPath(band, Paint()..color = text.withValues(alpha: .16));
    // Hedef sıra
    final gy = py(goalRank);
    for (var x = left; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, gy), Offset(math.min(size.width, x + 4), gy), Paint()
        ..color = accent
        ..strokeWidth = 1.3);
    }
    tp.text = TextSpan(text: 'hedef ${fmtRank(goalRank)}', style: TextStyle(color: accent, fontSize: 9.5, fontWeight: FontWeight.w700));
    tp.layout();
    tp.paint(canvas, Offset(size.width - tp.width - 2, gy - tp.height - 1));
    // Gereken saat
    final nx = px(needH.clamp(x0, x1));
    canvas.drawLine(Offset(nx, 0), Offset(nx, hgt), Paint()
      ..color = accent.withValues(alpha: .35)
      ..strokeWidth = 1);
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o2 = Offset(px(pts[i].h), py(pts[i].range.mid));
      i == 0 ? path.moveTo(o2.dx, o2.dy) : path.lineTo(o2.dx, o2.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = text);
    if (sel != null) {
      final m = Offset(px(h.clamp(x0, x1)), py(sel!.range.mid));
      canvas.drawCircle(m, 7, Paint()..color = c.withValues(alpha: .3));
      canvas.drawCircle(m, 4.5, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(covariant _HoursPainter o2) => o2.h != h || o2.c != c || o2.pts != pts;
}

/// Hedef ekranında: bugün ne durumdasın.
class GoalTodayPanel extends StatelessWidget {
  const GoalTodayPanel({super.key, required this.needH, required this.qPerDay});
  final double needH;
  final int qPerDay;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    var m = 0, q = 0, c = 0, w = 0;
    for (final l in s.logsOn(today())) {
      m += l.minutes;
      q += l.questions;
      c += l.correct;
      w += l.wrong;
    }
    final mine = s.targetFor(today());
    Widget row(String label, String v, double ratio, Color col) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(label, style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700))),
              Text(v, style: TextStyle(fontWeight: FontWeight.w900, color: col)),
            ]),
            const SizedBox(height: 4),
            Bar(value: ratio, color: col, height: 7),
          ]),
        );
    final needM = (needH * 60).round();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Bugün', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 10),
        row('Senin hedefin', '${fmtMinutes(m)} / ${fmtMinutes(mine)}', m / math.max(1, mine), m >= mine ? p.success : p.accent),
        row('Hedef sıran için gereken', '${fmtMinutes(m)} / ${fmtMinutes(needM)}', m / math.max(1, needM), m >= needM ? p.success : _amber),
        row('Soru', '$q / $qPerDay', q / math.max(1, qPerDay), q >= qPerDay ? p.success : p.info),
        if (c + w > 0) row('Doğru oranı', _pct(c / (c + w)), c / (c + w), verdictColor(p, accVerdict(c / (c + w)).$2)),
        const SizedBox(height: 4),
        HoursOutlookPanel(minutes: s.settings.dailyMinutes),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Yıldızlar (sağ üst köşe)
// ---------------------------------------------------------------------------

const _purple = Color(0xFFA855F7);

/// Siyah çerçeveli altın yıldız; 6. yıldız mor (ölüm).
Widget starIcon(int i, bool earned, double size) {
  final c = i == 6 ? _purple : _gold;
  return SizedBox(
    width: size * 1.08,
    height: size * 1.08,
    child: Stack(alignment: Alignment.center, children: [
      Icon(Icons.star_rounded, size: size * 1.08, color: const Color(0xFF000000)),
      Icon(Icons.star_rounded, size: size * .82, color: earned ? c : c.withValues(alpha: .35)),
    ]),
  );
}

String _weekKey(DateTime d) {
  final m = d.subtract(Duration(days: d.weekday - 1));
  return '${m.year}-${m.month}-${m.day}';
}

Future<void> _showDeathDay(BuildContext context) => showDialog(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: const Color(0xFF0B0612),
        child: InkWell(
          onTap: () => Navigator.pop(c),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 34, 28, 30),
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: .2, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.elasticOut,
                builder: (_, v, _) => Transform.scale(scale: v, child: starIcon(6, true, 150)),
              ),
              const SizedBox(height: 14),
              const Text('ÖLÜM GÜNÜ', style: TextStyle(color: _purple, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 3)),
              const SizedBox(height: 6),
              const Text('6 yıldız. Bu haftayı kimse durduramadı.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFE9D5FF))),
            ])),
          ),
        ),
      ),
    );

class StarBadge extends StatelessWidget {
  const StarBadge({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = weekStars(s);
    final n = r.stars;
    final wk = _weekKey(DateTime.now());
    if (n == 6 && s.settings.starSeen != wk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted || s.settings.starSeen == wk) return;
        s.updateSettings((x) => x.starSeen = wk);
        _showDeathDay(context);
      });
    }
    return Tooltip(
      message: 'Haftalık yıldızların',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showStarsSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: n == 6 ? _purple.withValues(alpha: .18) : p.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: n == 6 ? _purple : p.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 1; i <= 6; i++) starIcon(i, i <= n, size),
          ]),
        ),
      ),
    );
  }
}

Future<void> showStarsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: const _StarsSheet()),
    );

class _StarsSheet extends StatelessWidget {
  const _StarsSheet();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = weekStars(s);
    final n = r.stars;
    const tags = ['', 'Polis seni fark etti', 'Arıyorlar', 'Peşindeler', 'Helikopter havada', 'GTA V sınırı: ordu', 'GTA VI: ÖLÜM'];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (_, ctl) => ListView(
        controller: ctl,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Center(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 1; i <= 6; i++) starIcon(i, i <= n, 40),
            ]),
          ),
          const SizedBox(height: 6),
          Text(
            n == 0 ? 'Henüz yıldız yok' : '$n yıldız • ${tags[n]}',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: n == 6 ? _purple : p.text),
          ),
          Text(
            'Son 7 gün (${r.from.day}.${r.from.month} – ${r.to.day}.${r.to.month}). Her yıldız bir öncekini ister; 6. yıldız ölüm seviyesi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          for (final l in r.levels) _LevelTile(level: l, earned: l.star <= n, isNext: l.star == n + 1),
        ],
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({required this.level, required this.earned, required this.isNext});
  final StarLevel level;
  final bool earned, isNext;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final death = level.star == 6;
    final c = earned ? (death ? _purple : _gold) : (isNext ? p.accent : p.faint);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isNext || earned ? c.withValues(alpha: .6) : p.border, width: isNext ? 1.6 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var i = 1; i <= level.star; i++) starIcon(death ? 6 : i, earned, 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(level.name, style: TextStyle(fontWeight: FontWeight.w900, color: death ? _purple : p.text)),
          ),
          if (earned) Icon(Icons.check_circle_rounded, color: p.success, size: 20) else if (isNext) Tag('sıradaki', color: p.accent),
        ]),
        const SizedBox(height: 6),
        for (final ch in level.checks)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(children: [
              Icon(ch.ok ? Icons.check_rounded : Icons.close_rounded, size: 16, color: ch.ok ? p.success : p.faint),
              const SizedBox(width: 6),
              SizedBox(
                width: 84,
                child: Text('${ch.valueText}/${ch.targetText}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: ch.ok ? p.success : p.text)),
              ),
              Expanded(child: Text(ch.label, style: TextStyle(fontSize: 12.5, color: p.muted))),
              SizedBox(width: 54, child: Bar(value: ch.ratio, color: ch.ok ? p.success : c, height: 5)),
            ]),
          ),
      ]),
    );
  }
}


// ---------------------------------------------------------------------------
// Çıkmış sorular (2018–2026) ve saat bütçesi
// ---------------------------------------------------------------------------

/// Konunun yıl yıl çıkmış soru sayısı, kaynağı, Maarif notu ve bağlı üniteler.
class FreqInfo extends StatelessWidget {
  const FreqInfo({super.key, required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final f = topicFreq(s, topic);
    final years = f.years;
    final yl = TopicWeights.instance?.years ?? const [2026, 2025, 2024, 2023, 2022, 2021, 2020, 2019, 2018];
    final kindTag = switch (f.kind) {
      'moved' => Tag('Maarif\'te sınıfı değişti', color: p.info),
      'new' => Tag('Maarif\'le yeni', color: const Color(0xFFA855F7)),
      _ => null,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(
          f.perExam >= .005 ? 'Çıkmış sorular: yılda ~${f.perExam.toStringAsFixed(2).replaceAll('.', ',')}' : 'Çıkmış sorular: ayrı soru yok',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        if (years != null && f.perExam >= .005) Text('• 9 sınavın ${f.hits}\'inde', style: TextStyle(color: p.muted, fontSize: 12)),
        ?kindTag,
      ]),
      if (years != null && f.perExam >= .005) ...[
        const SizedBox(height: 6),
        _YearBars(values: years, years: yl),
      ],
      if (f.dep > 0) ...[
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Bağlı ünitelerde yılda ~${_n(f.dep)} soru: ', style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
            TextSpan(text: '${f.depNames}. Bu konuyu bilmeden o soruları çözemezsin.'),
          ]),
          style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.3),
        ),
      ],
      if (f.note != null) ...[
        const SizedBox(height: 4),
        Text(f.note!, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.3)),
      ],
      const SizedBox(height: 4),
      Text('Kaynak: ${f.label}', style: TextStyle(fontSize: 10.5, color: p.faint, height: 1.3)),
    ]);
  }
}

class _YearBars extends StatelessWidget {
  const _YearBars({required this.values, required this.years});
  final List<double> values;
  final List<int> years;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final mx = values.fold(0.0, math.max);
    final n = math.min(values.length, years.length);
    return SizedBox(
      height: 58,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = n - 1; i >= 0; i--)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(values[i] < .005 ? '–' : _n(values[i]), style: TextStyle(fontSize: 9.5, color: p.muted, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Container(
                  height: mx <= 0 ? 2 : math.max(2, 28 * values[i] / mx),
                  decoration: BoxDecoration(
                    color: values[i] < .005 ? p.border : p.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 2),
                Text("'${years[i] % 100}", style: TextStyle(fontSize: 9.5, color: p.faint)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Konu kartında: bu konuya ayırman gereken konu + test saati ve yorum.
class TopicBudgetBlock extends StatelessWidget {
  const TopicBudgetBlock({super.key, required this.topic});
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = studyBudget(s);
    final t = b.byTopic[topic.id];
    if (t == null) return const SizedBox.shrink();
    Widget head(String x) => Text(x, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head('BU KONUYA AYIRMAN GEREKEN • YKS\'YE ${b.days} GÜN'),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: _HourBox(label: 'Konu çalışma', value: fmtRange(t.konuMin, t.konuMax), color: p.info)),
        const SizedBox(width: 8),
        Expanded(
          child: _HourBox(
            label: 'Test (soru çözme)',
            value: fmtRange(t.testMin, t.testMax),
            sub: '≈ ${fmtInt((t.testMin * testQPerHour).round())}–${fmtInt((t.testMax * testQPerHour).round())} soru',
            color: p.success,
          ),
        ),
      ]),
      const SizedBox(height: 6),
      Text('Şimdiye kadar: ${fmtMinutes((t.spentH * 60).round())}', style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(t.note, style: TextStyle(fontSize: 12.5, color: p.text, height: 1.35)),
      const SizedBox(height: 4),
      Text(
        'En az = günde ${fmtMinutes(s.settings.minMinutes)}, en çok = günde ${fmtMinutes(s.settings.maxMinutes)} çalışırsan bu konuya düşen pay. '
        'Pay; konunun çıkmış soru sayısına, bağlı ünitelere ve senin durumuna (başlamadın/çalışıyorsun/bitti, son 25 sorudaki doğru oranın) göre.',
        style: TextStyle(fontSize: 10.5, color: p.faint),
      ),
    ]);
  }
}

class _HourBox extends StatelessWidget {
  const _HourBox({required this.label, required this.value, required this.color, this.sub});
  final String label, value;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color))),
        if (sub != null) Text(sub!, style: TextStyle(fontSize: 10.5, color: p.muted)),
      ]),
    );
  }
}

/// Ders ekranında: bu derse ayırman gereken saat, konu/test ayrımı, hız yorumu ve en çok saat isteyen konular.
class SubjectBudgetCard extends StatelessWidget {
  const SubjectBudgetCard({super.key, required this.subject});
  final Subject subject;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = studyBudget(s);
    final sb = b.subjects.where((x) => x.subject.id == subject.id).firstOrNull;
    if (sb == null) return const SizedBox.shrink();
    final top = [...sb.items]..sort((a, c) => c.maxH.compareTo(a.maxH));
    Widget head(String x) => Text(x, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6));
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head('SAAT PLANI • YKS\'YE ${b.days} GÜN'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _HourBox(label: 'Toplam', value: fmtRange(sb.minH, sb.maxH), sub: 'haftada ${fmtRange(sb.minH / b.weeks, sb.maxH / b.weeks)}', color: p.accent)),
          const SizedBox(width: 8),
          Expanded(child: _HourBox(label: 'Konu', value: fmtRange(sb.konuMin, sb.konuMax), color: p.info)),
          const SizedBox(width: 8),
          Expanded(
            child: _HourBox(
              label: 'Test',
              value: fmtRange(sb.testMin, sb.testMax),
              sub: '≈ ${fmtInt((sb.testMin * testQPerHour).round())}–${fmtInt((sb.testMax * testQPerHour).round())} soru',
              color: p.success,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text('Şimdiye kadar: ${fmtMinutes((sb.spentH * 60).round())}', style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(sb.note, style: TextStyle(fontSize: 12.5, color: p.text, height: 1.35)),
        const SizedBox(height: 10),
        head('EN ÇOK SAAT İSTEYENLER'),
        const SizedBox(height: 4),
        for (final t in top.take(6))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.virtual ? p.muted : p.text)),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(fmtRange(t.minH, t.maxH), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                Text('konu ${fmtRange(t.konuMin, t.konuMax)} • test ${fmtRange(t.testMin, t.testMax)}', style: TextStyle(fontSize: 10.5, color: p.muted)),
              ]),
            ]),
          ),
        const SizedBox(height: 4),
        Text(
          'En az = günde ${fmtMinutes(s.settings.minMinutes)}, en çok = günde ${fmtMinutes(s.settings.maxMinutes)} (Ayarlar → hedef saatler). ${b.phase}.',
          style: TextStyle(fontSize: 10.5, color: p.faint),
        ),
      ]),
    );
  }
}

/// Saat hedefleri sayfasında: derslere dağılım tablosu.
class BudgetTable extends StatelessWidget {
  const BudgetTable({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final b = studyBudget(s);
    final rows = [...b.subjects]..sort((a, c) => c.maxH.compareTo(a.maxH));
    TextStyle h = TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w800);
    Widget cell(String x, {bool bold = false, Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
          child: Text(x, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: c ?? p.text)),
        );
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('DERSLERE DAĞILIM • ${b.days} GÜN', style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
        const SizedBox(height: 4),
        Text('Toplam ${fmtRange(b.minTotal, b.maxTotal)} (günde ${fmtMinutes(s.settings.minMinutes)}–${fmtMinutes(s.settings.maxMinutes)}). ${b.phase}.',
            style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 6),
        Table(
          columnWidths: const {0: FlexColumnWidth(1.6), 1: FlexColumnWidth(1.2), 2: FlexColumnWidth(1.2), 3: FlexColumnWidth(1.2), 4: FlexColumnWidth(1)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(children: [
              for (final x in const ['Ders', 'Toplam', 'Konu', 'Test', 'Haftada']) Padding(padding: const EdgeInsets.all(3), child: Text(x, style: h)),
            ]),
            for (final r in rows)
              TableRow(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                children: [
                  cell(r.subject.fullName, bold: true),
                  cell(fmtRange(r.minH, r.maxH), bold: true),
                  cell(fmtRange(r.konuMin, r.konuMax), c: p.info),
                  cell(fmtRange(r.testMin, r.testMax), c: p.success),
                  cell(fmtRange(r.minH / b.weeks, r.maxH / b.weeks), c: r.recentWeekH > 0 && r.recentWeekH < r.minH / b.weeks ? p.danger : null),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Haftada sütunu kırmızıysa son 4 haftada o derse gerekenden az çalışmışsın. Ders ekranında konu konu dökümü ve yorumu var.',
            style: TextStyle(fontSize: 10.5, color: p.faint)),
      ]),
    );
  }
}
