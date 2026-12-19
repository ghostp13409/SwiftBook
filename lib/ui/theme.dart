import 'package:material_ui/material_ui.dart';

import '../core/settings.dart';

/// Extra design values the screens use, set per style.
@immutable
class SbTokens extends ThemeExtension<SbTokens> {
  const SbTokens({
    required this.radius,
    required this.coverRadius,
    required this.surface2,
    required this.line,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.material,
  });

  final double radius;
  final double coverRadius;
  final Color surface2;
  final Color line;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final bool material;

  static SbTokens of(BuildContext context) => Theme.of(context).extension<SbTokens>()!;

  @override
  SbTokens copyWith() => this;

  @override
  SbTokens lerp(SbTokens? other, double t) {
    if (other == null) return this;
    return SbTokens(
      radius: lerpDouble(radius, other.radius, t),
      coverRadius: lerpDouble(coverRadius, other.coverRadius, t),
      surface2: Color.lerp(surface2, other.surface2, t)!,
      line: Color.lerp(line, other.line, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      material: t < 0.5 ? material : other.material,
    );
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

const accentChoices = [
  0xFFF2994A, // amber (SwiftBook)
  0xFF4FA3F7, // blue
  0xFF5BC08A, // green
  0xFFB48CF2, // violet
  0xFFEF6F8E, // rose
  0xFF2EC4B6, // teal
];

/// Builds the app theme for [brightness] from the user's settings.
/// [dynamicScheme] is the wallpaper scheme (Android 12+) when available.
ThemeData buildTheme(Settings s, Brightness brightness, {ColorScheme? dynamicScheme}) {
  final dark = brightness == Brightness.dark;
  final accent = Color(s.accent);
  final onAccent = accent.computeLuminance() > 0.45 ? const Color(0xFF111317) : Colors.white;

  if (s.style == AppStyle.materialYou) {
    var scheme = dynamicScheme ?? ColorScheme.fromSeed(seedColor: accent, brightness: brightness);
    if (dark && s.trueBlack) scheme = scheme.copyWith(surface: Colors.black);
    final tokens = SbTokens(
      radius: 28,
      coverRadius: 16,
      surface2: scheme.surfaceContainerHighest,
      line: scheme.outlineVariant,
      muted: scheme.onSurfaceVariant,
      accent: scheme.primary,
      onAccent: scheme.onPrimary,
      material: true,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [tokens],
      navigationBarTheme: NavigationBarThemeData(backgroundColor: scheme.surfaceContainer),
    );
  }

  final bg = dark ? (s.trueBlack ? Colors.black : const Color(0xFF111317)) : const Color(0xFFF6F5F2);
  final surface = dark ? (s.trueBlack ? const Color(0xFF101114) : const Color(0xFF1A1D23)) : Colors.white;
  final surface2 = dark ? const Color(0xFF232730) : const Color(0xFFECEBE7);
  final fg = dark ? const Color(0xFFF2F2F4) : const Color(0xFF17181C);
  final muted = dark ? const Color(0xFF8D919B) : const Color(0xFF6B6E76);
  final line = dark ? const Color(0xFF2A2E37) : const Color(0xFFE2E0DB);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: accent,
    onPrimary: onAccent,
    secondary: accent,
    onSecondary: onAccent,
    error: const Color(0xFFE5484D),
    onError: Colors.white,
    surface: bg,
    onSurface: fg,
    onSurfaceVariant: muted,
    surfaceContainerLowest: bg,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: surface2,
    surfaceContainerHighest: surface2,
    outline: line,
    outlineVariant: line,
  );
  final tokens = SbTokens(
    radius: 14,
    coverRadius: 10,
    surface2: surface2,
    line: line,
    muted: muted,
    accent: accent,
    onAccent: onAccent,
    material: false,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: bg);
  return base.copyWith(
    extensions: [tokens],
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (st) => IconThemeData(color: st.contains(WidgetState.selected) ? accent : muted),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (st) => TextStyle(
          fontSize: 12,
          color: st.contains(WidgetState.selected) ? accent : muted,
          fontWeight: st.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      thumbColor: accent,
      inactiveTrackColor: line,
      trackHeight: 5,
      overlayColor: accent.withValues(alpha: 0.15),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? accent : line),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
  );
}
