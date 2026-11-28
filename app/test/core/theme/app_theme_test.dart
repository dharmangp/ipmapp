import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/theme/app_theme.dart';
import 'package:ipmapp/core/theme/brand_colors.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('brand colors match spec', () {
    expect(BrandColors.cyan, const Color(0xFF00C8FF));
    expect(BrandColors.blue, const Color(0xFF0A3BFF));
    expect(BrandColors.violet, const Color(0xFF7B00FF));
    expect(BrandColors.magenta, const Color(0xFFFF2BD6));
    expect(BrandColors.navy, const Color(0xFF0B1530));
  });

  test('brand gradient runs cyan to magenta', () {
    expect(BrandColors.brandGradient.colors, [
      BrandColors.cyan,
      BrandColors.blue,
      BrandColors.violet,
      BrandColors.magenta,
    ]);
  });

  test('themes use Inter and brand primary', () {
    for (final t in [buildLightTheme(), buildDarkTheme()]) {
      expect(t.textTheme.bodyMedium!.fontFamily, 'Inter');
      expect(t.colorScheme.primary, BrandColors.blue);
      expect(t.colorScheme.tertiary, BrandColors.magenta);
    }
    expect(buildLightTheme().brightness, Brightness.light);
    expect(buildDarkTheme().brightness, Brightness.dark);
  });

  test('dark theme uses cyan for links and tabs so they stay readable on navy', () {
    final dark = buildDarkTheme();
    expect(dark.textButtonTheme.style!.foregroundColor!.resolve({}), BrandColors.cyan);
    expect(dark.tabBarTheme.labelColor, BrandColors.cyan);
    final light = buildLightTheme();
    expect(light.textButtonTheme.style!.foregroundColor!.resolve({}), BrandColors.blue);
  });
}
