import '../../../l10n/app_localizations.dart';
import '../models/approval.dart';

String approvalStatusLabel(AppLocalizations l10n, ApprovalStatus s) => switch (s) {
      ApprovalStatus.draft => l10n.approvalStatusDraft,
      ApprovalStatus.pending => l10n.approvalStatusPending,
      ApprovalStatus.approved => l10n.approvalStatusApproved,
      ApprovalStatus.changesRequested => l10n.approvalStatusChanges,
      ApprovalStatus.rejected => l10n.approvalStatusRejected,
    };

String approvalCategoryLabel(AppLocalizations l10n, ApprovalCategory c) => switch (c) {
      ApprovalCategory.layout => l10n.approvalCatLayout,
      ApprovalCategory.render3d => l10n.approvalCatRender,
      ApprovalCategory.laminate => l10n.approvalCatLaminate,
      ApprovalCategory.veneer => l10n.approvalCatVeneer,
      ApprovalCategory.tile => l10n.approvalCatTile,
      ApprovalCategory.stone => l10n.approvalCatStone,
      ApprovalCategory.paintShade => l10n.approvalCatPaint,
      ApprovalCategory.hardware => l10n.approvalCatHardware,
      ApprovalCategory.fabric => l10n.approvalCatFabric,
      ApprovalCategory.lightFixture => l10n.approvalCatLight,
      ApprovalCategory.other => l10n.approvalCatOther,
    };

String approvalResponseLabel(AppLocalizations l10n, ApprovalResponseKind r) => switch (r) {
      ApprovalResponseKind.approved => l10n.approvalRespApproved,
      ApprovalResponseKind.rejected => l10n.approvalRespRejected,
      ApprovalResponseKind.changes => l10n.approvalRespChanges,
    };
