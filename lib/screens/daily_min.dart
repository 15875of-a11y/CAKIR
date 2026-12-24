import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../daily.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

/// Değer + alt/üst çizgili aralık çubuğu. Yeşil bant: [min, max].
class RangeMeter extends StatelessWidget {
  const RangeMeter({super.key, required this.value, required this.min, required this.max, required this.unit, this.color});
  final int value, min, max;
  final String unit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final scale = [max * 1.3, value * 1.05].reduce((a, b) => a > b ? a : b);
    final ok = value >= min && value <= max;
    final fill = value < min ? const Color(0xFFF59E0B) : (value > max ? p.info : p.success);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      double x(num v) => (v / scale).clamp(0.0, 1.0) * w;
      Widget line(num v, String label, {bool right = false}) => Positioned(
            left: x(v) - 1,
            top: 12,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 2, height: 22, color: p.text.withValues(alpha: .75)),
            ]),
          );
      return SizedBox(
        height: 54,
        child: Stack(clipBehavior: Clip.none, children: [
          // Değer etiketi
          Positioned(
            left: (x(value) - 30).clamp(0.0, w - 60),
            top: 0,
            child: SizedBox(
              width: 60,
              child: Text('$value $unit', textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: fill)),
            ),
          ),
          // İz
          Positioned(
            left: 0,
            right: 0,
            top: 17,
            child: Container(height: 12, decoration: BoxDecoration(color: p.text.withValues(alpha: .08), borderRadius: BorderRadius.circular(6))),
          ),
          // Hedef bandı
          Positioned(
            left: x(min),
            width: x(max) - x(min),
            top: 17,
            child: Container(height: 12, color: p.success.withValues(alpha: .22)),
          ),
          // Dolgu
          Positioned(
            left: 0,
            top: 19,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              width: x(value),
              height: 8,
              decoration: BoxDecoration(color: ok ? p.success : fill, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          line(min, 'alt'),
          line(max, 'üst'),
          // Çizgi etiketleri
          Positioned(
            left: (x(min) - 40).clamp(0.0, w - 80),
            top: 38,
            child: SizedBox(
              width: 80,
              child: Text('alt $min', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700)),
            ),
          ),
          Positioned(
            left: (x(max) - 40).clamp(0.0, w - 80),
            top: 38,
            child: SizedBox(
              width: 80,
              child: Text('üst $max', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      );
    });
  }
}

/// Bir asgari kalem: başlık, açıklama, bir ya da iki aralık çubuğu, durum.
class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.color, required this.title, required this.range, required this.meters, required this.status, this.trailing});
  final IconData icon;
  final Color color;
  final String title, range, status;
  final List<Widget> meters;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              Text(range, style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
          ?trailing,
        ]),
        const SizedBox(height: 6),
        ...meters,
        Text(status, style: TextStyle(fontSize: 12, color: p.muted, height: 1.3)),
        const SizedBox(height: 4),
      ]),
    );
  }
}

String _st(int v, int min, int max, String unit, {String rest = ''}) {
  if (v < min) return '${min - v} $unit daha → alt çizgi. $rest';
  if (v <= max) return 'Tamam ✓ Alt çizgiyi geçtin; istersen üst çizgiye (${max - v} $unit) kadar devam.';
  return 'Üst çizgiyi geçtin: fazlasını başka derse ver.';
}

/// Günün asgarisi kartı (Bugün ekranı ve açılış penceresi).
class DailyMinCard extends StatelessWidget {
  const DailyMinCard({super.key, this.inDialog = false});
  final bool inDialog;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final c = s.dmin;
    final st = s.dailyMinStatus();
    const parColor = Color(0xFF3B82F6), geoColor = Color(0xFFA855F7), readColor = Color(0xFF10B981);
    final done = st.parQ >= c.parMinQ && st.parM >= c.parMinM && st.geoM >= c.geoMinM;
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!inDialog)
        Row(children: [
          Icon(done ? Icons.verified_rounded : Icons.bolt_rounded, color: done ? p.success : p.accent, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Text(done ? 'Günün asgarisi tamam' : 'Günün asgarisi', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
          Text('${fmtMinutes(c.floorTotal)}–${fmtMinutes(c.ceilTotal)}', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Aralıkları ayarla',
            onPressed: () => editDailyMin(context),
            icon: Icon(Icons.tune_rounded, size: 18, color: p.muted),
          ),
        ]),
      if (!inDialog) const SizedBox(height: 8),
      _Item(
        icon: Icons.notes_rounded,
        color: parColor,
        title: 'Paragraf',
        range: 'Günde ${c.parMinQ}–${c.parMaxQ} soru • ${c.parMinM}–${c.parMaxM} dk',
        meters: [
          RangeMeter(value: st.parQ, min: c.parMinQ, max: c.parMaxQ, unit: 'soru'),
          RangeMeter(value: st.parM, min: c.parMinM, max: c.parMaxM, unit: 'dk'),
        ],
        status: _st(st.parQ, c.parMinQ, c.parMaxQ, 'soru', rest: '~1,5 dk / soru.'),
      ),
      _Item(
        icon: Icons.change_history_rounded,
        color: geoColor,
        title: 'Geometri',
        range: 'Günde ${c.geoMinM}–${c.geoMaxM} dk${st.geoQ > 0 ? ' • bugün ${st.geoQ} soru' : ''}',
        meters: [RangeMeter(value: st.geoM, min: c.geoMinM, max: c.geoMaxM, unit: 'dk')],
        status: _st(st.geoM, c.geoMinM, c.geoMaxM, 'dk', rest: 'Üçgen, dörtgen, çember, analitik — hangisi olursa.'),
      ),
      if (c.read)
        _Item(
          icon: Icons.menu_book_rounded,
          color: readColor,
          title: 'Kitap okuma',
          range: '2 günde ${c.readMinP}–${c.readMaxP} sayfa (son 2 gün: ${st.read2})',
          meters: [RangeMeter(value: st.read2, min: c.readMinP, max: c.readMaxP, unit: 'sayfa')],
          status: st.read2 >= c.readMinP ? 'Tamam ✓' : 'Bugün ~${((c.readMinP - st.read2) / 1).ceil()} sayfa oku, iki güne yayılır.',
          trailing: _PagesStepper(),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: Text('Kitap okuma şart değil: her gün paragraf çözüyorsun, okuma pratiği oradan geliyor. İstersen ayarlardan "2 günde X sayfa" ekle.',
              style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.35)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
        child: Text('Paragraf: Türkçe paragraf konularına, geometri: üçgen/dörtgen/çember/analitik konularına girilen kayıtlardan (kronometre ya da elle) kendiliğinden dolar.',
            style: TextStyle(color: p.faint, fontSize: 11, height: 1.35)),
      ),
    ]);
    if (inDialog) return body;
    return Panel(padding: const EdgeInsets.fromLTRB(14, 10, 8, 12), child: body);
  }
}

class _PagesStepper extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final k = dayKey(today());
    final v = s.readPages[k] ?? 0;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(visualDensity: VisualDensity.compact, onPressed: v <= 0 ? null : () => s.setReadPages(k, v - 5), icon: const Icon(Icons.remove_rounded, size: 18)),
      Text('$v', style: const TextStyle(fontWeight: FontWeight.w900)),
      IconButton(visualDensity: VisualDensity.compact, onPressed: () => s.setReadPages(k, v + 5), icon: const Icon(Icons.add_rounded, size: 18)),
    ]);
  }
}

/// Uygulama açılınca günde bir kez: günün asgarisi.
Future<void> maybeShowDailyMin(BuildContext context) async {
  final s = AppScope.read(context);
  if (!s.settings.onboarded || !s.dmin.showAtStart) return;
  final t0 = today();
  final last = s.settings.dailyMinShown;
  if (last != null && sameDay(last, t0)) return;
  s.updateSettings((x) => x.dailyMinShown = t0);
  await showDialog<void>(
    context: context,
    builder: (c) => AppScope(state: s, child: const _DailyMinDialog()),
  );
}

class _DailyMinDialog extends StatelessWidget {
  const _DailyMinDialog();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final c = s.dmin;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(fmtDayLong(today()).toUpperCase(), style: TextStyle(color: p.accent, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            const SizedBox(height: 4),
            const Text('Bugünün asgarisi', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(
              'Hiçbir şey yapamadığın günde bile bunlar: toplam ${fmtMinutes(c.floorTotal)}–${fmtMinutes(c.ceilTotal)}. '
              'Alt çizginin altına düşme, üst çizgiyi geçme; kalan vakit diğer derslerin.',
              style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            const DailyMinCard(inDialog: true),
            const SizedBox(height: 10),
            Row(children: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  editDailyMin(context);
                },
                child: const Text('Aralıkları ayarla'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  if (!s.swRunning) s.swToggle();
                  Navigator.pop(context);
                  toast(context, 'Kronometre başladı. Bitince ✓ ile kaydet, konu olarak paragraf ya da geometri seç.');
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Başla'),
              ),
            ]),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Sonra', style: TextStyle(color: p.muted))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Aralık ayarları: dakikalar 30'un altına inmez.
Future<void> editDailyMin(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: const _EditSheet()),
    );

class _EditSheet extends StatefulWidget {
  const _EditSheet();

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late DailyMinCfg c;

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    c = DailyMinCfg.fromJson(s.dmin.toJson());
  }

  Widget _range(String title, String unit, int lo, int hi, double min, double max, int div, void Function(int a, int b) set) {
    final p = Palette.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
        Text('$lo–$hi $unit', style: TextStyle(color: p.accent, fontWeight: FontWeight.w900)),
      ]),
      RangeSlider(
        values: RangeValues(lo.toDouble(), hi.toDouble()),
        min: min,
        max: max,
        divisions: div,
        labels: RangeLabels('$lo', '$hi'),
        onChanged: (v) => setState(() => set(v.start.round(), v.end.round())),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = Palette.of(context);
    const f = DailyMinCfg.floorMinutes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Text('Günün asgarisi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          Text('Dakikalar yarım saatin altına inmez. Üst sınırı, en kötü gününde bile oturabileceğin yerde tut.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          _range('Paragraf sorusu', 'soru', c.parMinQ, c.parMaxQ, 10, 60, 50, (a, b) {
            c.parMinQ = a;
            c.parMaxQ = b;
          }),
          _range('Paragraf süresi', 'dk', c.parMinM, c.parMaxM, f.toDouble(), 90, 60, (a, b) {
            c.parMinM = a;
            c.parMaxM = b;
          }),
          _range('Geometri süresi', 'dk', c.geoMinM, c.geoMaxM, f.toDouble(), 90, 60, (a, b) {
            c.geoMinM = a;
            c.geoMaxM = b;
          }),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.read,
            onChanged: (v) => setState(() => c.read = v),
            title: const Text('Kitap okuma da ekle'),
            subtitle: const Text('Paragraf çözüyorsan şart değil. Açarsan 2 günlük sayfa aralığı.'),
          ),
          if (c.read)
            _range('Kitap (2 günde)', 'sayfa', c.readMinP, c.readMaxP, 10, 100, 18, (a, b) {
              c.readMinP = a;
              c.readMaxP = b;
            }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.showAtStart,
            onChanged: (v) => setState(() => c.showAtStart = v),
            title: const Text('Uygulama açılınca göster'),
            subtitle: const Text('Günde bir kez, ilk açılışta.'),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () {
              s.updateSettings((x) => x.dailyMin = c);
              Navigator.pop(context);
              toast(context, 'Kaydedildi');
            },
            child: const Text('Kaydet'),
          ),
        ]),
      ),
    );
  }
}
