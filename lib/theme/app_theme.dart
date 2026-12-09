import 'package:flutter/material.dart';

/// Fixed brand greens. Used where the colour must not change with the theme,
/// such as the exported plan image and the hero card gradient.
const brand = Color(0xFF2E7D32);
const brandDark = Color(0xFF1B5E20);

const _radius = 20.0;

/// The accent colour and its deeper shade, used for gradients that should
/// follow the person's chosen accent in both light and dark mode.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({required this.accent, required this.deep});
  final Color accent;
  final Color deep;

  @override
  BrandColors copyWith({Color? accent, Color? deep}) =>
      BrandColors(accent: accent ?? this.accent, deep: deep ?? this.deep);

  @override
  BrandColors lerp(ThemeExtension<BrandColors>? other, double t) {
    if (other is! BrandColors) return this;
    return BrandColors(
      accent: Color.lerp(accent, other.accent, t)!,
      deep: Color.lerp(deep, other.deep, t)!,
    );
  }
}

/// Same hue as [base], with the given saturation (optional) and lightness.
Color _tone(Color base, double lightness, [double? saturation]) {
  final hsl = HSLColor.fromColor(base);
  return hsl
      .withSaturation((saturation ?? hsl.saturation).clamp(0.0, 1.0).toDouble())
      .withLightness(lightness.clamp(0.0, 1.0).toDouble())
      .toColor();
}

/// Theme-aware colours, read from the active [ColorScheme] so every widget
/// follows light and dark mode automatically.
extension ThemeColors on BuildContext {
  /// Chosen accent for gradients (not lightened in dark mode).
  Color get accent =>
      Theme.of(this).extension<BrandColors>()?.accent ?? brand;

  /// Deeper shade of the accent, the dark end of gradients.
  Color get accentDeep =>
      Theme.of(this).extension<BrandColors>()?.deep ?? brandDark;

  ColorScheme get _scheme => Theme.of(this).colorScheme;

  /// Main green (lighter in dark mode so it stays readable).
  Color get brandColor => _scheme.primary;

  /// Text/icons placed on top of [brandColor].
  Color get onBrand => _scheme.onPrimary;

  /// Soft green tint for selected chips and badges.
  Color get soft => _scheme.primaryContainer;

  /// Hairline borders and dividers.
  Color get border => _scheme.outlineVariant;

  /// Secondary text.
  Color get muted => _scheme.onSurfaceVariant;
}

ThemeData buildTheme(
  Brightness brightness, {
  Color accent = brand,
  bool pureBlack = false,
}) {
  final dark = brightness == Brightness.dark;
  final hsl = HSLColor.fromColor(accent);
  final deep = _tone(accent, hsl.lightness * 0.7);

  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  ).copyWith(
    primary: dark ? _tone(accent, 0.65) : accent,
    onPrimary: dark ? _tone(accent, 0.10, 0.5) : Colors.white,
    primaryContainer: dark
        ? _tone(accent, 0.17, 0.3)
        : _tone(accent, 0.94, hsl.saturation.clamp(0.0, 0.5).toDouble()),
    onPrimaryContainer: dark ? _tone(accent, 0.85, 0.4) : deep,
    surface: dark
        ? (pureBlack ? const Color(0xFF0B0B0B) : _tone(accent, 0.09, 0.07))
        : Colors.white,
    onSurface: dark ? _tone(accent, 0.92, 0.1) : _tone(accent, 0.09, 0.12),
    onSurfaceVariant: dark ? _tone(accent, 0.64, 0.08) : _tone(accent, 0.38, 0.08),
    outlineVariant: dark ? _tone(accent, 0.17, 0.07) : _tone(accent, 0.90, 0.12),
  );

  final background = dark
      ? (pureBlack ? Colors.black : _tone(accent, 0.06, 0.08))
      : Colors.white;

  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [BrandColors(accent: accent, deep: deep)],
    scaffoldBackgroundColor: background,
    fontFamily: 'Roboto',
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_radius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: inputBorder(scheme.outlineVariant),
      enabledBorder: inputBorder(scheme.outlineVariant),
      focusedBorder: inputBorder(scheme.primary, 1.6),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      height: 68,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surface,
      selectedColor: scheme.primaryContainer,
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      checkmarkColor: scheme.primary,
      labelStyle: TextStyle(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary
            : scheme.surfaceContainerHighest,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? scheme.primary : null,
      ),
      checkColor: WidgetStatePropertyAll(scheme.onPrimary),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
  );
}
