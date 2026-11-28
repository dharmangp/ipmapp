import 'package:material_ui/material_ui.dart';

import 'brand_colors.dart';

/// The "P" mark with the IPMAPP wordmark set as text, so it reads in light and dark themes.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.markHeight = 72});

  final double markHeight;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'IPMAPP',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/brand/mark.png', height: markHeight),
            const SizedBox(height: 8),
            Text(
              'IPMAPP',
              style: TextStyle(
                fontSize: markHeight * 0.32,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: dark ? Colors.white : BrandColors.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
