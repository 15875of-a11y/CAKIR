import 'package:material_ui/material_ui.dart';

import 'widgets/ambient.dart';
import 'widgets/motion.dart' show calmMotion;

const _font = 'Jakarta';

/// Uygulamanın renk paleti (koyu / açık).
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.card,
    required this.cardHi,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.accentInk,
    required this.success,
    required this.danger,
    required this.info,
    required this.accent2,
    required this.warn,
  });

  final Color bg, surface, card, cardHi, border, text, muted, faint;
  final Color accent, accentInk, success, danger, info;

  /// İkincil vurgu (geçişler, ışık) ve uyarı (turuncu).
  final Color accent2, warn;

  /// Renk temaları (ad, koyu vurgu, açık vurgu, koyu zemin tonu, ikincil vurgu).
  static const schemes = <(String, Color, Color, Color, Color)>[
    ('Gece', Color(0xFF5B8CFF), Color(0xFF2563EB), Color(0xFF060A16), Color(0xFF2DD4BF)),
    ('Klasik', Color(0xFFFFB547), Color(0xFFF59E0B), Color(0xFF090D16), Color(0xFFFF7A59)),
    ('Okyanus', Color(0xFF2DD4BF), Color(0xFF0D9488), Color(0xFF071318), Color(0xFF60A5FA)),
    ('Orman', Color(0xFF4ADE80), Color(0xFF16A34A), Color(0xFF08110B), Color(0xFFA3E635)),
    ('Gül', Color(0xFFF472B6), Color(0xFFDB2777), Color(0xFF140A10), Color(0xFFA78BFA)),
    ('Mor', Color(0xFFA78BFA), Color(0xFF7C3AED), Color(0xFF0A0A14), Color(0xFFF472B6)),
  ];

  static Palette build(Brightness b, int scheme) {
    final (_, accD, accL, bg, acc2) = schemes[scheme.clamp(0, schemes.length - 1)];
    if (b == Brightness.light) {
      return Palette(
        bg: Color.lerp(const Color(0xFFF4F5FA), accL, 0.03)!,
        surface: const Color(0xFFFFFFFF),
        card: const Color(0xFFFFFFFF),
        cardHi: Color.lerp(const Color(0xFFF1F3F8), accL, 0.05)!,
        border: Color.lerp(const Color(0xFFE3E7EF), accL, 0.08)!,
        text: const Color(0xFF0E1222),
        muted: const Color(0xFF636B82),
        faint: const Color(0xFFB2B9C8),
        accent: accL,
        accentInk: const Color(0xFFFFFFFF),
        success: const Color(0xFF10B981),
        danger: const Color(0xFFE5484D),
        info: const Color(0xFF3B82F6),
        accent2: Color.lerp(acc2, const Color(0xFF000000), 0.18)!,
        warn: const Color(0xFFEA7A12),
      );
    }
    Color tint(double t) => Color.lerp(bg, accD, t)!;
    return Palette(
      bg: bg,
      surface: Color.lerp(tint(0.03), const Color(0xFF111729), 0.5)!,
      card: Color.lerp(tint(0.05), const Color(0xFF141B2E), 0.55)!,
      cardHi: Color.lerp(tint(0.08), const Color(0xFF1B2440), 0.55)!,
      border: Color.lerp(tint(0.13), const Color(0xFF232E4A), 0.55)!,
      text: const Color(0xFFF1F4FC),
      muted: const Color(0xFF93A0BD),
      faint: const Color(0xFF4D5878),
      accent: accD,
      accentInk: const Color(0xFF050B1C),
      success: const Color(0xFF34D399),
      danger: const Color(0xFFF87171),
      info: const Color(0xFF60A5FA),
      accent2: acc2,
      warn: const Color(0xFFFB923C),
    );
  }

  static final dark = build(Brightness.dark, 0);

  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ?? dark;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      card: l(card, other.card),
      cardHi: l(cardHi, other.cardHi),
      border: l(border, other.border),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      faint: l(faint, other.faint),
      accent: l(accent, other.accent),
      accentInk: l(accentInk, other.accentInk),
      success: l(success, other.success),
      danger: l(danger, other.danger),
      info: l(info, other.info),
      accent2: l(accent2, other.accent2),
      warn: l(warn, other.warn),
    );
  }
}

final _themes = <(Brightness, int), ThemeData>{};

/// Tema bir kez kurulur, sonra aynısı döner: durum her değiştiğinde bütün uygulama yeniden çizilmez.
ThemeData buildTheme(Brightness b, [int colors = 0]) => _themes[(b, colors)] ??= _buildTheme(b, colors);

ThemeData _buildTheme(Brightness b, int colors) {
  final p = Palette.build(b, colors);
  final scheme = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: b,
  ).copyWith(
    primary: p.accent,
    onPrimary: p.accentInk,
    surface: p.surface,
    onSurface: p.text,
    error: p.danger,
    outline: p.border,
    outlineVariant: p.border,
    surfaceContainerHighest: p.cardHi,
    surfaceContainerHigh: p.card,
    surfaceContainer: p.card,
    surfaceContainerLow: p.surface,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: _font,
    // Sayfa zemini geçiş katmanında çizilir (hafif ışıklı arka plan): iskeletler saydam.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: p.bg,
    extensions: [p],
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CakirPageTransitions(),
      TargetPlatform.iOS: CakirPageTransitions(),
      TargetPlatform.macOS: CakirPageTransitions(),
      TargetPlatform.windows: CakirPageTransitions(),
      TargetPlatform.linux: CakirPageTransitions(),
      TargetPlatform.fuchsia: CakirPageTransitions(),
    }),
  );

  final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);

  return base.copyWith(
    textTheme: text.copyWith(
      displaySmall: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.4),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: p.text,
        letterSpacing: -0.3,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface.withValues(alpha: 0.97),
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.accent.withValues(alpha: 0.18),
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: _font,
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? p.text : p.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? p.accent : p.muted,
          size: 24,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.faint,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.cardHi,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.faint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.accentInk,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        minimumSize: const Size(0, 50),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: p.card,
        foregroundColor: p.muted,
        selectedBackgroundColor: p.accent,
        selectedForegroundColor: p.accentInk,
        side: BorderSide(color: p.border),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.card,
      selectedColor: p.accent.withValues(alpha: 0.18),
      side: BorderSide(color: p.border),
      labelStyle: TextStyle(fontFamily: _font, color: p.text, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: BorderSide(color: p.faint, width: 1.6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.cardHi,
      contentTextStyle: TextStyle(fontFamily: _font, color: p.text, fontWeight: FontWeight.w600),
      actionTextColor: p.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.accentInk,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      thumbColor: p.accent,
      inactiveTrackColor: p.border,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accentInk : p.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : p.cardHi,
      ),
    ),
  );
}

/// Sayfa geçişi: yeni sayfa hafifçe aşağıdan kayarak ve belirerek gelir, alttaki biraz geri çekilir.
/// Her sayfanın zemini (ışıklı arka plan) burada çizilir.
class CakirPageTransitions extends PageTransitionsBuilder {
  const CakirPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final page = AmbientBackground(child: child);
    if (calmMotion(context)) return page;
    final inC = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final outC = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return AnimatedBuilder(
      animation: Listenable.merge([inC, outC]),
      child: page,
      builder: (context, c) {
        final a = inC.value, b = outC.value;
        return Opacity(
          opacity: a.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - a) * 28),
            child: Transform.scale(scale: (0.985 + 0.015 * a) * (1 - 0.02 * b), child: c),
          ),
        );
      },
    );
  }
}
