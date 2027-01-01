import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../util.dart' show fmtInt;
import 'common.dart' show AppScope;

/// Uygulamanın ortak hareket ölçüleri: hepsi aynı hızda ve eğride.
class Motion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 520);
  static const curve = Curves.easeOutCubic;
}

AppState? _stateOf(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()?.notifier;

/// Animasyonlar azaltılsın mı: ayarlardan ya da cihazın "hareketi azalt" tercihinden.
bool calmMotion(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || (_stateOf(context)?.calmMotion ?? false);

/// Azaltılmış harekette süre sıfır olur.
Duration motionDuration(BuildContext context, Duration d) => calmMotion(context) ? Duration.zero : d;

/// Sayı değişince eski değerden yenisine akarak sayar.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.fromZero = false,
    this.format,
    this.duration = const Duration(milliseconds: 700),
    this.textAlign,
  });

  final int value;
  final TextStyle? style;
  final bool fromZero;
  final String Function(int)? format;
  final Duration duration;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final f = format ?? fmtInt;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: fromZero ? 0 : value.toDouble(), end: value.toDouble()),
      duration: motionDuration(context, duration),
      curve: Motion.curve,
      builder: (_, v, _) => Text(f(v.round()), style: style, textAlign: textAlign),
    );
  }
}

/// Basınca hafifçe küçülen sarmalayıcı (kartlar, büyük düğmeler).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.975});
  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;

  void _set(bool v) {
    if (down != v && mounted) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (calmMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: down ? widget.scale : 1,
        duration: Motion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// İlk görünüşte aşağıdan hafifçe kayarak belirir (liste öğeleri, kartlar).
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, this.delay = 0, this.offset = 14});
  final Widget child;

  /// Sıra numarası: her biri 40 ms sonra başlar (en çok 8).
  final int delay;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (calmMotion(context)) return child;
    final wait = (delay.clamp(0, 8)) * 40;
    final total = 420 + wait;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, t, c) {
        final k = Motion.curve.transform(((t * total - wait) / 420).clamp(0.0, 1.0));
        return Opacity(
          opacity: k,
          child: Transform.translate(offset: Offset(0, (1 - k) * offset), child: c),
        );
      },
      child: child,
    );
  }
}

/// Sekme değişince yeni sekme hafifçe aşağıdan belirir.
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !calmMotion(context)) c.forward(from: 0);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        child: widget.child,
        builder: (_, ch) {
          final k = Motion.curve.transform(c.value);
          return Opacity(
            opacity: 0.25 + 0.75 * k,
            child: Transform.translate(offset: Offset(0, (1 - k) * 12), child: ch),
          );
        },
      );
}
