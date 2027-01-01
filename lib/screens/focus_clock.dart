import '../widgets/session_xp.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../daily.dart';
import '../fx/screen.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'stopwatch.dart' show showStopwatchSave;
import '../sw_split.dart' show dayWord;
import '../models.dart' show fmtHm;

/// Ekran saati: tam ekran kronometre. Üstte günün hedef çubuğu (paragraf, geometri, diğer),
/// ortada büyük saat, altta başlat / duraklat / bölüm / ekle / bitir.
Future<void> openFocusClock(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, a, _) => AppScope(state: AppScope.read(context), child: const FocusClockScreen()),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );

/// Şu an ne çalışıyorsun: canlı süre yukarıdaki çubukta o bölüme akar.
enum ClockFocus { paragraf, geometri, diger }

ClockFocus _focus = ClockFocus.diger;

const _amber = Color(0xFFF59E0B);
const _parColor = Color(0xFF60A5FA);
const _geoColor = Color(0xFFC084FC);
const _otherColor = Color(0xFF34D399);

class FocusClockScreen extends StatefulWidget {
  const FocusClockScreen({super.key});

  @override
  State<FocusClockScreen> createState() => _FocusClockScreenState();
}

class _FocusClockScreenState extends State<FocusClockScreen> {
  Timer? _t;
  bool _full = false;

  @override
  void initState() {
    super.initState();
    screenWake(true);
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    screenWake(false);
    if (_full) screenFull(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final now = DateTime.now();
    final run = s.swRunning, active = s.swActive;
    final glow = run ? _otherColor : (active ? _amber : const Color(0xFF6366F1));
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height;
    // Telefon yan çevrilmiş: yükseklik kısa. Solda büyük saat, sağda günün çubuğu ve düğmeler.
    final short = wide && size.height < 500;
    // ── Üst satır: tarih, saat, kapat
    final topRow = Row(
      children: [
        Text(
          '${now.day} ${trMonthsShort[now.month - 1]} ${trWeekdaysShort[now.weekday - 1]}  •  '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const Spacer(),
        _IconBtn(
          icon: Icons.style_rounded,
          tip: 'Saat modeli',
          onTap: () {
            HapticFeedback.selectionClick();
            s.updateSettings((x) => x.clockStyle = (x.clockStyle + 1) % 3);
          },
        ),
        _IconBtn(
          icon: _full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
          tip: 'Tam ekran',
          onTap: () {
            setState(() => _full = !_full);
            screenFull(_full);
          },
        ),
        _IconBtn(icon: Icons.close_rounded, tip: 'Kapat', onTap: () => Navigator.of(context).pop()),
      ],
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 800),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(glow.withValues(alpha: run ? 0.20 : 0.12), const Color(0xFF07070C)),
              const Color(0xFF07070C),
              Colors.black,
            ],
            stops: const [0, 0.6, 1],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: short ? const EdgeInsets.fromLTRB(20, 6, 20, 8) : EdgeInsets.fromLTRB(wide ? 36 : 16, 10, wide ? 36 : 16, 12),
            child: short
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [topRow, Expanded(child: _ClockFace(state: s, short: true))],
                        ),
                      ),
                      const SizedBox(width: 18),
                      SizedBox(width: (size.width * 0.4).clamp(300.0, 380.0), child: _SidePanel(state: s)),
                    ],
                  )
                : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Üst satır: tarih, saat, kapat
                topRow,
                const SizedBox(height: 10),
                // ── Mavi alan: günün yatay sayacı
                DayBar(state: s),
                // ── Sarı alan: büyük saat
                Expanded(child: _ClockFace(state: s)),
                // ── Kırmızı alan: düğmeler
                _ControlDeck(state: s),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white60, size: 24),
      );
}

// ---------------------------------------------------------------------------
// Günün yatay sayacı
// ---------------------------------------------------------------------------

/// Günün hedefi bir çubuk: önce paragraf, sonra geometri, kalanı diğer dersler.
/// Kaydettiğin her çalışma kendi bölümünü doldurur; çalışan kronometre seçtiğin bölüme akar.
class DayBar extends StatelessWidget {
  const DayBar({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final t0 = today();
    final target = s.targetFor(t0);
    final cfg = s.dmin;
    final st = s.dailyMinStatus(t0);
    final logged = s.totalsBetween(t0, t0).minutes;
    final live = s.swSecondsOn(t0) / 60.0; // dün başlayan oturumun yalnız bugünkü kısmı
    final par = cfg.parMinM.toDouble(), geo = cfg.geoMinM.toDouble();
    final total = math.max(target.toDouble(), par + geo + 15);
    final other = total - par - geo;
    // Kaydedilenler: bölümüne sığmayan fazlalık "diğer"e taşar.
    var pFill = st.parM.toDouble(), gFill = st.geoM.toDouble();
    var oFill = (logged - st.parM - st.geoM).toDouble() + math.max(0, pFill - par) + math.max(0, gFill - geo);
    pFill = math.min(pFill, par);
    gFill = math.min(gFill, geo);
    // Canlı süre
    var pLive = 0.0, gLive = 0.0, oLive = 0.0;
    if (live > 0) {
      switch (_focus) {
        case ClockFocus.paragraf:
          pLive = math.min(live, par - pFill);
          oLive = live - pLive;
        case ClockFocus.geometri:
          gLive = math.min(live, geo - gFill);
          oLive = live - gLive;
        case ClockFocus.diger:
          oLive = live;
      }
    }
    oFill = math.min(oFill, other);
    oLive = math.min(oLive, other - oFill);
    final done = logged + live;
    final pct = (done / target * 100).clamp(0, 999).round();

    Widget seg(double cap, double fill, double liveFill, Color c) => Expanded(
          flex: math.max(1, (cap * 10).round()),
          child: LayoutBuilder(
            builder: (_, box) {
              final w = box.maxWidth;
              return Stack(children: [
                Container(color: c.withValues(alpha: 0.14)),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: cap == 0 ? 0 : (fill / cap).clamp(0, 1)),
                  duration: const Duration(milliseconds: 1100),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) {
                    final lv = cap == 0 ? 0.0 : (liveFill / cap).clamp(0.0, 1.0 - v);
                    return Stack(children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: w * v,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [c.withValues(alpha: 0.75), c]),
                            boxShadow: [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 10)],
                          ),
                        ),
                      ),
                      if (lv > 0)
                        Positioned(
                          left: w * v,
                          top: 0,
                          bottom: 0,
                          width: w * lv,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.withValues(alpha: DateTime.now().second.isEven ? 0.55 : 0.4),
                            ),
                          ),
                        ),
                    ]);
                  },
                ),
              ]);
            },
          ),
        );

    final hourTicks = <double>[for (var h = 60; h < total; h += 60) h.toDouble()];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              fmtMinutes(done.floor()),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showTargetSheet(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                    ' / ${fmtMinutes(target)}${s.hasDayTarget(t0) ? ' (bugün)' : ''}',
                    style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit_rounded, size: 15, color: Colors.white38),
                ]),
              ),
            ),
            const Spacer(),
            Text(
              done >= target ? 'Hedef tamam • %$pct' : '%$pct • ${fmtMinutes((target - done).ceil())} kaldı',
              style: TextStyle(
                color: done >= target ? _otherColor : Colors.white60,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: LayoutBuilder(builder: (_, box) {
            final w = box.maxWidth;
            double x(double m) => w * m / total;
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 16,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Row(children: [
                    seg(par, pFill, pLive, _parColor),
                    Container(width: 2, color: Colors.black),
                    seg(geo, gFill, gLive, _geoColor),
                    Container(width: 2, color: Colors.black),
                    seg(other, oFill, oLive, _otherColor),
                  ]),
                ),
              ),
              // Saat çizgileri
              for (final h in hourTicks)
                Positioned(
                  left: x(h) - 0.5,
                  top: -4,
                  height: 26,
                  child: Container(width: 1, color: Colors.white38),
                ),
              for (final h in hourTicks)
                Positioned(
                  left: x(h) - 20,
                  top: 24,
                  width: 40,
                  child: Text('${h ~/ 60} sa', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              // Şimdi
              Positioned(
                left: (x(math.min(done, total)) - 6).clamp(-6, w - 6),
                top: -9,
                child: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white, size: 14),
              ),
            ]);
          }),
        ),
        // Bölüm etiketleri ve "şu an" seçimi
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _FocusChip(
              label: 'Paragraf ${st.parM}/${cfg.parMinM} dk',
              color: _parColor,
              done: st.parM >= cfg.parMinM,
              selected: _focus == ClockFocus.paragraf,
              onTap: () => _setFocus(context, ClockFocus.paragraf),
            ),
            _FocusChip(
              label: 'Geometri ${st.geoM}/${cfg.geoMinM} dk',
              color: _geoColor,
              done: st.geoM >= cfg.geoMinM,
              selected: _focus == ClockFocus.geometri,
              onTap: () => _setFocus(context, ClockFocus.geometri),
            ),
            _FocusChip(
              label: 'Diğer ${math.max(0, logged - st.parM - st.geoM)} dk',
              color: _otherColor,
              done: false,
              selected: _focus == ClockFocus.diger,
              onTap: () => _setFocus(context, ClockFocus.diger),
            ),
            if (s.swActive)
              const Text('← şu an ne çalışıyorsun?', style: TextStyle(color: Colors.white38, fontSize: 12)),
          ],
        ),
      ],
    );
  }

  void _setFocus(BuildContext context, ClockFocus f) {
    HapticFeedback.selectionClick();
    _focus = f;
    state.notifyListeners();
  }
}

class _FocusChip extends StatelessWidget {
  const _FocusChip({required this.label, required this.color, required this.done, required this.selected, required this.onTap});
  final String label;
  final Color color;
  final bool done, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.22) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? color : Colors.white24),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(done ? Icons.check_circle_rounded : Icons.circle, size: done ? 14 : 9, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: selected ? Colors.white : Colors.white70, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ]),
        ),
      );
}

/// Günlük hedefi ayarla: yalnızca bugün ya da her gün (haftalık program).
Future<void> showTargetSheet(BuildContext context) {
  final s = AppScope.read(context);
  var day = s.targetFor(today());
  var week = s.settings.dailyMinutes <= 0 ? 240 : s.settings.dailyMinutes;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final p = Palette.of(c);
      Widget row(String title, String sub, int v, void Function(int) on) => Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(sub, style: TextStyle(color: p.muted, fontSize: 12.5)),
                ]),
              ),
              IconButton.filledTonal(onPressed: () => set(() => on(math.max(15, v - 15))), icon: const Icon(Icons.remove_rounded)),
              SizedBox(
                width: 92,
                child: Text(fmtMinutes(v), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              IconButton.filledTonal(onPressed: () => set(() => on(math.min(16 * 60, v + 15))), icon: const Icon(Icons.add_rounded)),
            ]),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Ne kadar çalışacaksın?', style: Theme.of(c).textTheme.headlineSmall),
            row('Bugün', 'Sadece bugün için', day, (v) => day = v),
            row('Her gün', 'Haftalık programdaki günlük hedef', week, (v) => week = v),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final m in [90, 120, 150, 180, 240, 300])
                ActionChip(label: Text('Bugün ${fmtMinutes(m)}'), onPressed: () => set(() => day = m)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              if (s.hasDayTarget(today()))
                TextButton(
                  onPressed: () {
                    s.setDayTarget(today(), null);
                    Navigator.pop(c);
                  },
                  child: const Text('Bugünü haftalığa döndür'),
                ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  if (week != s.settings.dailyMinutes) s.setWeekTarget(week);
                  s.setDayTarget(today(), day == week ? null : day);
                  Navigator.pop(c);
                  toast(context, 'Bugün ${fmtMinutes(day)} • her gün ${fmtMinutes(week)}');
                },
                child: const Text('Kaydet'),
              ),
            ]),
          ])),
        ),
      );
    }),
  );
}

// ---------------------------------------------------------------------------
// Büyük saat
// ---------------------------------------------------------------------------

class _ClockFace extends StatelessWidget {
  const _ClockFace({required this.state, this.short = false});
  final AppState state;

  /// Yatay telefon: bölüm kartları için daha az yer, saat büyük kalsın.
  final bool short;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final sec = s.swSeconds;
    final run = s.swRunning, active = s.swActive;
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, x = sec % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    final main = h > 0 ? '$h:${two(m)}' : two(m);
    final small = two(x);
    final colonOn = !run || DateTime.now().millisecond < 500;
    final color = active ? Colors.white : Colors.white24;
    final secColor = run ? _otherColor : (active ? _amber : Colors.white24);
    final lapStart = s.swLaps.isEmpty ? 0 : s.swLaps.last;

    final status = Text(
      run
          ? (s.swLaps.isEmpty ? 'ÇALIŞIYORSUN' : 'ÇALIŞIYORSUN • ${s.swLaps.length + 1}. BÖLÜM ${_fmt(sec - lapStart)}')
          : active
              ? 'DURAKLATILDI'
              : 'BAŞLAMAYA HAZIR',
      style: TextStyle(color: secColor, fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 13),
    );

    final digits = switch (s.settings.clockStyle) {
      1 => _CardClock(text: h > 0 ? '$h${two(m)}${two(x)}' : '${two(m)}${two(x)}', hasHours: h > 0, color: color, accent: secColor),
      2 => _RingClock(state: s, main: h > 0 ? '$h:${two(m)}' : '${two(m)}:${two(x)}', color: color, accent: secColor),
      _ => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            for (final ch in main.split(''))
              ch == ':' ? _Colon(on: colonOn, color: color, size: 200) : _RollDigit(ch, size: 200, color: color),
            _Colon(on: colonOn, color: secColor, size: 200),
            for (final ch in small.split('')) _RollDigit(ch, size: 200, color: secColor.withValues(alpha: active ? 1 : 0.5)),
          ],
        ),
    };

    final began = s.swBegan;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      status,
      if (s.swActive) Padding(padding: EdgeInsets.only(top: short ? 4 : 10), child: const SessionXp(dark: true, compact: true)),
      if (began != null && dayOf(began).isBefore(today()))
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Başlangıç ${dayWord(began)} ${fmtHm(began.hour * 60 + began.minute)} • bugüne ${fmtMinutes(s.swSecondsOn(today()) ~/ 60)} düşüyor, kaydederken günlere bölünür',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _amber, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        ),
      const SizedBox(height: 6),
      Flexible(child: FittedBox(fit: BoxFit.contain, child: Padding(padding: const EdgeInsets.all(8), child: digits))),
      if (s.swActive)
        Padding(
          padding: EdgeInsets.only(top: short ? 6 : 14),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: short ? 84 : 150),
            child: SingleChildScrollView(child: LapStrip(state: s)),
          ),
        ),
    ]);
  }

  static String _fmt(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
  }
}

const _clockStyle = TextStyle(fontFamily: 'Jakarta', fontWeight: FontWeight.w800, height: 1, fontFeatures: [FontFeature.tabularFigures()]);

/// Değişince alttan kayarak gelen rakam.
class _RollDigit extends StatelessWidget {
  const _RollDigit(this.ch, {required this.size, required this.color});
  final String ch;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 0.62,
        height: size * 1.05,
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, a) {
              final incoming = child.key == ValueKey(ch);
              return SlideTransition(
                position: Tween(begin: Offset(0, incoming ? 0.9 : -0.9), end: Offset.zero).animate(a),
                child: FadeTransition(opacity: a, child: child),
              );
            },
            child: Text(ch, key: ValueKey(ch), textAlign: TextAlign.center, style: _clockStyle.copyWith(fontSize: size, color: color)),
          ),
        ),
      );
}

class _Colon extends StatelessWidget {
  const _Colon({required this.on, required this.color, required this.size});
  final bool on;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 0.3,
        height: size * 1.05,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: on ? 1 : 0.25,
          child: Text(':', textAlign: TextAlign.center, style: _clockStyle.copyWith(fontSize: size * 0.9, color: color)),
        ),
      );
}

/// Kart model: her rakam koyu bir kartta, ortadan çizgili; değişince dikey dönerek gelir.
class _CardClock extends StatelessWidget {
  const _CardClock({required this.text, required this.hasHours, required this.color, required this.accent});
  final String text;
  final bool hasHours;
  final Color color, accent;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    final secStart = chars.length - 2;
    Widget card(String ch, Color c) => Container(
          width: 150,
          height: 210,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF26262F), Color(0xFF15151B)]),
            boxShadow: const [BoxShadow(color: Colors.black, blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Stack(alignment: Alignment.center, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              transitionBuilder: (child, a) => AnimatedBuilder(
                animation: a,
                child: child,
                builder: (_, w) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.002)
                    ..rotateX((1 - a.value) * math.pi / 2),
                  child: w,
                ),
              ),
              child: Text(ch, key: ValueKey(ch), style: _clockStyle.copyWith(fontSize: 170, color: c)),
            ),
            Container(height: 3, color: Colors.black.withValues(alpha: 0.7)),
          ]),
        );
    final out = <Widget>[];
    for (var i = 0; i < chars.length; i++) {
      final isSec = i >= secStart;
      if (i == secStart || (hasHours && i == 1)) out.add(SizedBox(width: 26, child: Text(':', textAlign: TextAlign.center, style: _clockStyle.copyWith(fontSize: 120, color: isSec ? accent : color))));
      out.add(card(chars[i], isSec ? accent : color));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: out);
  }
}

/// Halka model: günün hedefi bir halka, ortada süre.
class _RingClock extends StatelessWidget {
  const _RingClock({required this.state, required this.main, required this.color, required this.accent});
  final AppState state;
  final String main;
  final Color color, accent;

  @override
  Widget build(BuildContext context) {
    final t0 = today();
    final target = state.targetFor(t0);
    final done = state.totalsBetween(t0, t0).minutes + state.swSecondsOn(t0) / 60;
    final f = (done / target).clamp(0.0, 1.0);
    return SizedBox(
      width: 520,
      height: 520,
      child: Stack(alignment: Alignment.center, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: f),
          duration: const Duration(milliseconds: 900),
          builder: (_, v, _) => CustomPaint(size: const Size(520, 520), painter: _RingPainter(v, accent)),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(main, style: _clockStyle.copyWith(fontSize: 130, color: color)),
          const SizedBox(height: 10),
          Text('%${(f * 100).round()} • hedef ${fmtMinutes(target)}', style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 26)),
        ]),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.c);
  final double v;
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 20);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..color = Colors.white10);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(colors: [c.withValues(alpha: 0.4), c], transform: const GradientRotation(-math.pi / 2)).createShader(r));
    // 12 çizgi
    for (var i = 0; i < 12; i++) {
      final a = -math.pi / 2 + i * math.pi / 6;
      final o = r.center + Offset(math.cos(a), math.sin(a)) * (r.width / 2 + 2);
      final in_ = r.center + Offset(math.cos(a), math.sin(a)) * (r.width / 2 - 34);
      canvas.drawLine(in_, in_ + (o - in_) * 0.3, Paint()
        ..color = Colors.white24
        ..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v || old.c != c;
}

// ---------------------------------------------------------------------------
// Düğmeler
// ---------------------------------------------------------------------------

/// Yatay telefonda sağ sütun: günün çubuğu ve düğmeler. Sığmazsa kayar.
class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxHeight >= 330) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 6),
            DayBar(state: s),
            const Spacer(),
            _ControlDeck(state: s, compact: true),
          ]);
        }
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DayBar(state: s),
            _ControlDeck(state: s, compact: true),
          ]),
        );
      },
    );
  }
}

class _ControlDeck extends StatelessWidget {
  const _ControlDeck({required this.state, this.compact = false});
  final AppState state;

  /// Dar sütun (yatay telefon): iki sıra, biraz daha küçük düğmeler.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final run = s.swRunning, active = s.swActive;
    final d = compact ? 50.0 : 62.0;
    Widget small(IconData icon, String label, VoidCallback? on, {Color color = Colors.white}) => Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Material(
              color: color.withValues(alpha: on == null ? 0.04 : 0.12),
              shape: CircleBorder(side: BorderSide(color: color.withValues(alpha: on == null ? 0.1 : 0.35))),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: on == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        on();
                      },
                child: SizedBox(width: d, height: d, child: Icon(icon, color: on == null ? Colors.white24 : color, size: compact ? 23 : 26)),
              ),
            ),
            SizedBox(height: compact ? 4 : 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TextStyle(color: on == null ? Colors.white24 : Colors.white70, fontSize: compact ? 11.5 : 12, fontWeight: FontWeight.w700)),
            ),
          ]),
        );
    final mainColor = run ? _amber : _otherColor;
    final undo = small(
      Icons.undo_rounded,
      'Geri al',
      s.swCanUndo
          ? () {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              s.swUndo();
            }
          : null,
    );
    final reset = small(Icons.restart_alt_rounded, 'Sıfırla', active ? () => _reset(context) : null);
    final lap = small(Icons.flag_rounded, 'Bölüm ayır', active ? s.swLap : null);
    final back5 = small(Icons.replay_5_rounded, '5 dk geri', active ? () => s.swAdjust(-300) : null);
    final bigD = compact ? 72.0 : 84.0;
    final start = Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 10),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: mainColor,
          shape: const CircleBorder(),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.mediumImpact();
              s.swToggle();
            },
            child: SizedBox(
              width: bigD,
              height: bigD,
              child: Icon(run ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.black, size: compact ? 40 : 46),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(run ? 'Duraklat' : (active ? 'Devam et' : 'Başlat'),
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
      ]),
    );
    final add5 = small(Icons.forward_5_rounded, '5 dk ekle', active ? () => s.swAdjust(300) : null);
    final finish = small(Icons.check_rounded, 'Bitir', active ? () => _finish(context) : null, color: const Color(0xFFF87171));
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: compact ? const EdgeInsets.fromLTRB(6, 12, 6, 10) : const EdgeInsets.fromLTRB(10, 14, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white10),
      ),
      child: compact
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: undo),
                Expanded(flex: 2, child: start),
                Expanded(child: finish),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: reset),
                Expanded(child: lap),
                Expanded(child: back5),
                Expanded(child: add5),
              ]),
            ])
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [undo, reset, lap, back5, start, add5, finish],
              ),
            ),
    );
  }

  void _reset(BuildContext context) {
    final sec = state.swSeconds;
    state.swReset(undoable: true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Kronometre sıfırlandı (${sec ~/ 60} dk ${sec % 60} sn kaydedilmedi)'),
          duration: const Duration(seconds: 6),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 150),
          action: SnackBarAction(label: 'Geri al', onPressed: state.swUndo),
        ),
      );
  }

  Future<void> _finish(BuildContext context) async {
    await showStopwatchSave(context, subjectId: switch (_focus) {
      ClockFocus.paragraf => 'tyt-tur',
      ClockFocus.geometri => 'tyt-mat',
      ClockFocus.diger => null,
    });
    if (!context.mounted) return;
    if (!state.swActive) _focus = ClockFocus.diger;
  }
}


// ---------------------------------------------------------------------------
// Bölümler: aralıklar, ad ve soru sayısı
// ---------------------------------------------------------------------------

String fmtSec(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

/// Bölümlerin listesi: her biri dokunulabilir (ad + soru sayısı).
class LapStrip extends StatelessWidget {
  const LapStrip({super.key, required this.state, this.dark = true});
  final AppState state;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final segs = s.swSegments;
    final fg = dark ? Colors.white : Palette.of(context).text;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < segs.length; i++)
            _LapChip(
              index: i,
              from: segs[i].$1,
              to: segs[i].$2,
              current: i == segs.length - 1,
              name: s.swNames[i],
              q: s.swQs[i],
              fg: fg,
              onTap: () => showLapEditor(context, s, i),
            ),
        ],
      ),
      if (segs.length == 1 && s.swNames.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Konu değiştirince "Bölüm ayır"a bas; bölümlere dokunup ad ve soru sayısı yaz.',
              textAlign: TextAlign.center, style: TextStyle(color: fg.withValues(alpha: 0.45), fontSize: 12)),
        ),
    ]);
  }
}

class _LapChip extends StatelessWidget {
  const _LapChip({
    required this.index,
    required this.from,
    required this.to,
    required this.current,
    required this.name,
    required this.q,
    required this.fg,
    required this.onTap,
  });
  final int index, from, to;
  final bool current;
  final String? name;
  final int? q;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF34D399);
    final mins = ((to - from) / 60).round();
    return Material(
      color: current ? accent.withValues(alpha: 0.14) : fg.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: current ? accent.withValues(alpha: 0.6) : fg.withValues(alpha: 0.15)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(
                '${index + 1}. bölüm${current ? ' (şimdi)' : ''} • ${fmtSec(from)}–${fmtSec(to)}',
                style: TextStyle(color: fg.withValues(alpha: 0.6), fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                [name ?? 'Adlandır', '${mins < 1 ? '<1' : mins} dk', if (q != null) '$q soru'].join(' • '),
                style: TextStyle(
                  color: name == null ? fg.withValues(alpha: 0.5) : fg,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontStyle: name == null ? FontStyle.italic : null,
                ),
              ),
            ])),
            const SizedBox(width: 6),
            Icon(Icons.edit_rounded, size: 15, color: fg.withValues(alpha: 0.5)),
          ]),
        ),
      ),
    );
  }
}

/// Bir bölüme ad ve soru sayısı ver.
Future<void> showLapEditor(BuildContext context, AppState s, int i) async {
  final name = TextEditingController(text: s.swNames[i] ?? '');
  final q = TextEditingController(text: s.swQs[i]?.toString() ?? '');
  final seg = s.swSegments;
  final range = i < seg.length ? '${fmtSec(seg[i].$1)}–${fmtSec(seg[i].$2)}' : '';
  final recent = <String>[];
  for (final l in s.logs.reversed) {
    final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
    if (t != null && !recent.contains(t.name)) recent.add(t.name);
    if (recent.length >= 4) break;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        scrollable: true,
        title: Text('${i + 1}. bölüm • $range'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Ne çalıştın?', hintText: 'Paragraf, Newton, konu videosu…'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in ['Paragraf', 'Geometri', 'Konu videosu', ...recent])
                ActionChip(
                  label: Text(x.length > 32 ? '${x.substring(0, 30)}…' : x, style: const TextStyle(fontSize: 12.5)),
                  onPressed: () => set(() => name.text = x),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: q,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Kaç soru çözdün?', hintText: 'Video izlediysen boş bırak'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
      ),
    ),
  );
  if (ok == true) s.swLabel(i, name: name.text, q: int.tryParse(q.text.trim()) ?? 0);
}
