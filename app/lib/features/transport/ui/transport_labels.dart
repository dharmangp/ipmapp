import '../../../l10n/app_localizations.dart';
import '../models/transport.dart';

String transportKindLabel(AppLocalizations l10n, TransportKind k) => switch (k) {
      TransportKind.transport => l10n.transportKindTransport,
      TransportKind.machine => l10n.transportKindMachine,
      TransportKind.tool => l10n.transportKindTool,
    };

String transportStatusLabel(AppLocalizations l10n, TransportStatus s) => switch (s) {
      TransportStatus.draft => l10n.transportStatusDraft,
      TransportStatus.pendingApproval => l10n.transportStatusPendingApproval,
      TransportStatus.approved => l10n.transportStatusApproved,
      TransportStatus.assigned => l10n.transportStatusAssigned,
      TransportStatus.inProgress => l10n.transportStatusInProgress,
      TransportStatus.completed => l10n.transportStatusCompleted,
      TransportStatus.rejected => l10n.transportStatusRejected,
      TransportStatus.cancelled => l10n.transportStatusCancelled,
    };
