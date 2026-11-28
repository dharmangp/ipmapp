import 'package:material_ui/material_ui.dart';

import 'brand_colors.dart';

const _fontFamily = 'Inter';

ThemeData _build(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.blue,
    brightness: brightness,
  ).copyWith(
    primary: BrandColors.blue,
    onPrimary: Colors.white,
    tertiary: BrandColors.magenta,
    onTertiary: Colors.white,
  );
  final isLight = brightness == Brightness.light;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: isLight ? const Color(0xFFF7F8FC) : const Color(0xFF070D1F),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: isLight ? Colors.white : BrandColors.navy,
      foregroundColor: isLight ? BrandColors.navy : Colors.white,
      elevation: 0,
      scrolledUnderElevation: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
  );
}

ThemeData buildLightTheme() => _build(Brightness.light);

ThemeData buildDarkTheme() => _build(Brightness.dark);
