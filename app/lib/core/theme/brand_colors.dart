import 'package:material_ui/material_ui.dart';

/// IPMAPP brand colours, taken from the logo.
abstract final class BrandColors {
  static const Color cyan = Color(0xFF00C8FF);
  static const Color blue = Color(0xFF0A3BFF);
  static const Color violet = Color(0xFF7B00FF);
  static const Color magenta = Color(0xFFFF2BD6);

  /// Text colour on light backgrounds; splash background in dark mode.
  static const Color navy = Color(0xFF0B1530);

  /// The logo's ribbon: cyan → blue → violet → magenta, top-left to bottom-right.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyan, blue, violet, magenta],
  );
}
