import 'package:flutter/material.dart';

const seedBlue = Color(0xFF1E6BFF);

/// The destination pin: bright red in both themes, so it stands out on the map.
const destinationRed = Color(0xFFFF3B30);

/// Bundled (assets/fonts, OFL): friendly and modern, works offline, has the ₱ sign.
const appFontFamily = 'PlusJakartaSans';

/// Corner radii for the rounded design. Prefer these over ad-hoc values.
abstract final class Radii {
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 28.0;
}

/// Soft, wide shadow for floating surfaces (cards over the map, the navigation bar).
List<BoxShadow> softShadow(BuildContext context, {double strength = 1}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final ink = dark ? Colors.black : const Color(0xFF1B2A4A);
  return [
    BoxShadow(color: ink.withValues(alpha: (dark ? 0.35 : 0.10) * strength), blurRadius: 24, offset: const Offset(0, 8)),
    BoxShadow(color: ink.withValues(alpha: (dark ? 0.25 : 0.05) * strength), blurRadius: 4, offset: const Offset(0, 1)),
  ];
}

/// The brand blue kept vivid (the default Material palette mutes it), white cards on a
/// cool light background, deep navy surfaces in dark mode, and amber for "unverified".
ColorScheme _scheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: seedBlue,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  if (brightness == Brightness.light) {
    return base.copyWith(
      primary: seedBlue,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE2EBFF),
      onPrimaryContainer: const Color(0xFF0B3A99),
      secondaryContainer: const Color(0xFFEAF0FF),
      onSecondaryContainer: const Color(0xFF1E3A7A),
      tertiaryContainer: const Color(0xFFFFF0D2),
      onTertiaryContainer: const Color(0xFF7A4A00),
      surface: const Color(0xFFF4F6FB),
      onSurface: const Color(0xFF111827),
      onSurfaceVariant: const Color(0xFF5B6475),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFEEF1F7),
      surfaceContainerHigh: const Color(0xFFE8ECF4),
      surfaceContainerHighest: const Color(0xFFE0E5EF),
      outline: const Color(0xFF9AA3B2),
      outlineVariant: const Color(0xFFE2E6EE),
    );
  }
  return base.copyWith(
    primary: const Color(0xFF3D7EFF),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFF1B2D5C),
    onPrimaryContainer: const Color(0xFFD6E2FF),
    secondaryContainer: const Color(0xFF202C4D),
    onSecondaryContainer: const Color(0xFFC9D6FF),
    tertiaryContainer: const Color(0xFF3A2C10),
    onTertiaryContainer: const Color(0xFFFFD27F),
    surface: const Color(0xFF0D1220),
    onSurface: const Color(0xFFECEFF6),
    onSurfaceVariant: const Color(0xFF9AA4B8),
    surfaceContainerLowest: const Color(0xFF0A0E19),
    surfaceContainerLow: const Color(0xFF151C2E),
    surfaceContainer: const Color(0xFF192134),
    surfaceContainerHigh: const Color(0xFF1F283E),
    surfaceContainerHighest: const Color(0xFF273149),
    outline: const Color(0xFF5E6880),
    outlineVariant: const Color(0xFF283149),
  );
}

/// Background of cards and floating panels: white in light mode, a raised navy in dark mode.
Color cardColor(ColorScheme scheme) =>
    scheme.brightness == Brightness.light ? scheme.surfaceContainerLowest : scheme.surfaceContainerLow;

TextTheme _text(TextTheme base) {
  final t = base.apply(fontFamily: appFontFamily);
  TextStyle? w(TextStyle? s, FontWeight weight, [double spacing = 0]) =>
      s?.copyWith(fontWeight: weight, letterSpacing: spacing);
  return t.copyWith(
    displaySmall: w(t.displaySmall, FontWeight.w800, -1),
    headlineLarge: w(t.headlineLarge, FontWeight.w800, -0.8),
    headlineMedium: w(t.headlineMedium, FontWeight.w800, -0.6),
    headlineSmall: w(t.headlineSmall, FontWeight.w800, -0.4),
    titleLarge: w(t.titleLarge, FontWeight.w700, -0.3),
    titleMedium: w(t.titleMedium, FontWeight.w700, -0.1),
    titleSmall: w(t.titleSmall, FontWeight.w700),
    labelLarge: w(t.labelLarge, FontWeight.w700),
    labelMedium: w(t.labelMedium, FontWeight.w600),
    labelSmall: w(t.labelSmall, FontWeight.w600, 0.2),
    bodyLarge: t.bodyLarge?.copyWith(height: 1.4),
    bodyMedium: t.bodyMedium?.copyWith(height: 1.4),
    bodySmall: t.bodySmall?.copyWith(height: 1.35),
  );
}

ThemeData buildTheme(Brightness brightness) {
  final scheme = _scheme(brightness);
  final light = brightness == Brightness.light;
  final text = _text(ThemeData(brightness: brightness).textTheme);
  final card = cardColor(scheme);
  const stadium = StadiumBorder();
  final roundedLg = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg));
  final fieldFill = light ? scheme.surfaceContainerLowest : scheme.surfaceContainerHigh;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: appFontFamily,
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      elevation: light ? 1.5 : 0,
      shadowColor: const Color(0x401B2A4A),
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      color: card,
      shape: roundedLg,
      clipBehavior: Clip.antiAlias,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: stadium,
        minimumSize: const Size(64, 52),
        textStyle: text.titleSmall?.copyWith(fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: stadium, minimumSize: const Size(64, 52), textStyle: text.titleSmall),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: stadium, textStyle: text.labelLarge)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: const CircleBorder())),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: const CircleBorder(),
      backgroundColor: card,
      foregroundColor: scheme.primary,
      elevation: 3,
      focusElevation: 3,
      hoverElevation: 4,
      highlightElevation: 2,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: stadium,
        backgroundColor: card,
        selectedBackgroundColor: scheme.primary,
        selectedForegroundColor: scheme.onPrimary,
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: stadium,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      color: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.primary : card),
      side: WidgetStateBorderSide.resolveWith(
        (s) => s.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
      ),
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: scheme.onPrimary),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: WidgetStatePropertyAll(light ? 1.5 : 0),
      shadowColor: const WidgetStatePropertyAll(Color(0x401B2A4A)),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      backgroundColor: WidgetStatePropertyAll(fieldFill),
      shape: const WidgetStatePropertyAll(stadium),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
      constraints: const BoxConstraints(minHeight: 56),
      textStyle: WidgetStatePropertyAll(text.bodyLarge),
      hintStyle: WidgetStatePropertyAll(text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldFill,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.xl), borderSide: BorderSide.none),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: stadium),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      titleTextStyle: text.titleSmall?.copyWith(color: scheme.onSurface, fontSize: 15),
      subtitleTextStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, strokeCap: StrokeCap.round),
  );
}
