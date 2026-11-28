import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/models/firm_status_summary.dart';

String firmStatusLabel(AppLocalizations l10n, FirmStatus s) => switch (s) {
      FirmStatus.trial => l10n.statusTrial,
      FirmStatus.active => l10n.statusActive,
      FirmStatus.pastDue => l10n.statusPastDue,
      FirmStatus.suspended => l10n.statusSuspended,
      FirmStatus.freeForever => l10n.statusFreeForever,
    };

class FirmStatusChip extends StatelessWidget {
  const FirmStatusChip(this.status, {super.key});

  final FirmStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      FirmStatus.active || FirmStatus.freeForever => (scheme.primaryContainer, scheme.onPrimaryContainer),
      FirmStatus.trial => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      FirmStatus.pastDue || FirmStatus.suspended => (scheme.errorContainer, scheme.onErrorContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(firmStatusLabel(AppLocalizations.of(context), status),
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

String formatMegabytes(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
