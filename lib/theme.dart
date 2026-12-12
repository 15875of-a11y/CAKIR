import 'package:material_ui/material_ui.dart';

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
  });

  final Color bg, surface, card, cardHi, border, text, muted, faint;
  final Color accent, accentInk, success, danger, info;

  /// Renk temaları (ad, koyu vurgu, açık vurgu, koyu zemin tonu).
  static const schemes = <(String, Color, Color, Color)>[
    ('Gece', Color(0xFFA78BFA), Color(0xFF7C3AED), Color(0xFF0A0A14)),
    ('Klasik', Color(0xFFFFB547), Color(0xFFF59E0B), Color(0xFF090D16)),
    ('Okyanus', Color(0xFF2DD4BF), Color(0xFF0D9488), Color(0xFF071318)),
    ('Orman', Color(0xFF4ADE80), Color(0xFF16A34A), Color(0xFF08110B)),
    ('Gül', Color(0xFFF472B6), Color(0xFFDB2777), Color(0xFF140A10)),
  ];

  static Palette build(Brightness b, int scheme) {
    final (_, accD, accL, bg) = schemes[scheme.clamp(0, schemes.length - 1)];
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
        danger: const Color(0xFFEF4444),
        info: const Color(0xFF3B82F6),
      );
    }
    Color tint(double t) => Color.lerp(bg, accD, t)!;
    return Palette(
      bg: bg,
      surface: Color.lerp(tint(0.025), const Color(0xFF151824), 0.45)!,
      card: Color.lerp(tint(0.04), const Color(0xFF181B29), 0.55)!,
      cardHi: Color.lerp(tint(0.07), const Color(0xFF20243A), 0.55)!,
      border: Color.lerp(tint(0.12), const Color(0xFF262B42), 0.55)!,
      text: const Color(0xFFF1F2F8),
      muted: const Color(0xFF9097AE),
      faint: const Color(0xFF4F5672),
      accent: accD,
      accentInk: const Color(0xFF120B22),
      success: const Color(0xFF34D399),
      danger: const Color(0xFFF87171),
      info: const Color(0xFF60A5FA),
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
    );
  }
}

ThemeData buildTheme(Brightness b, [int colors = 0]) {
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
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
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
      backgroundColor: p.bg,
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
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.accent.withValues(alpha: 0.16),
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
