import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../models/firm_status_summary.dart';

/// Trial countdown, read-only and suspended notices. Nothing for active or free-forever firms.
class FirmStatusBanner extends StatelessWidget {
  const FirmStatusBanner({super.key, required this.summary, this.now});

  final FirmStatusSummary summary;

  /// Injected in tests; defaults to the current time.
  final DateTime? now;

  String? _message(AppLocalizations l10n, String locale) {
    final s = summary;
    if (s.status == FirmStatus.suspended) return l10n.bannerSuspended;
    switch (s.writeMode) {
      case WriteMode.none:
        return l10n.bannerReadOnly;
      case WriteMode.freeRolesOnly:
        final until = s.graceEndsAt;
        return until == null ? l10n.bannerReadOnly : l10n.bannerFreeRolesOnly(DateFormat('d MMM y', locale).format(until));
      case WriteMode.full:
        if (s.status != FirmStatus.trial) return null;
        final minutes = s.trialEndsAt.difference(now ?? DateTime.now()).inMinutes;
        final days = (minutes / 1440).ceil().clamp(0, 9999);
        return l10n.bannerTrialDaysLeft(days);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final message = _message(l10n, Localizations.localeOf(context).toLanguageTag());
    if (message == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final warning = summary.writeMode != WriteMode.full || summary.status == FirmStatus.suspended;
    return MaterialBanner(
      backgroundColor: warning ? scheme.errorContainer : scheme.primaryContainer,
      leading: Icon(warning ? Icons.lock_outline : Icons.hourglass_bottom,
          color: warning ? scheme.onErrorContainer : scheme.onPrimaryContainer),
      content: Text(message,
          style: TextStyle(color: warning ? scheme.onErrorContainer : scheme.onPrimaryContainer)),
      actions: const [SizedBox.shrink()],
    );
  }
}
