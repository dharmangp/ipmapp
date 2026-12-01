import '../../../l10n/app_localizations.dart';
import '../models/request.dart';
import '../models/stock.dart';

String urgencyLabel(AppLocalizations l10n, RequestUrgency u) => switch (u) {
      RequestUrgency.jet => l10n.urgencyJet,
      RequestUrgency.turbo => l10n.urgencyTurbo,
      RequestUrgency.normal => l10n.urgencyNormal,
    };

String requestStatusLabel(AppLocalizations l10n, RequestStatus s) => switch (s) {
      RequestStatus.draft => l10n.requestStatusDraft,
      RequestStatus.pendingApproval => l10n.requestStatusPendingApproval,
      RequestStatus.approved => l10n.requestStatusApproved,
      RequestStatus.waitingDelivery => l10n.requestStatusWaitingDelivery,
      RequestStatus.pickedUp => l10n.requestStatusPickedUp,
      RequestStatus.deliveredBillPending => l10n.requestStatusDeliveredBillPending,
      RequestStatus.deliveredBillUploaded => l10n.requestStatusDeliveredBillUploaded,
      RequestStatus.verified => l10n.requestStatusVerified,
      RequestStatus.rejected => l10n.requestStatusRejected,
      RequestStatus.cancelled => l10n.requestStatusCancelled,
    };

String billTypeLabel(AppLocalizations l10n, BillType b) => switch (b) {
      BillType.gst => l10n.billGst,
      BillType.nonGst => l10n.billNonGst,
      BillType.none => l10n.billNone,
    };

String paymentModeLabel(AppLocalizations l10n, PaymentMode p) => switch (p) {
      PaymentMode.advance => l10n.paymentAdvance,
      PaymentMode.credit => l10n.paymentCredit,
    };

String moveKindLabel(AppLocalizations l10n, StockMoveKind k) => switch (k) {
      StockMoveKind.delivery => l10n.moveDelivery,
      StockMoveKind.transferOut => l10n.moveTransferOut,
      StockMoveKind.transferIn => l10n.moveTransferIn,
      StockMoveKind.adjustment => l10n.moveAdjustment,
      StockMoveKind.disposal => l10n.moveDisposal,
      StockMoveKind.returnIn => l10n.moveReturnIn,
      StockMoveKind.consumption => l10n.moveConsumption,
    };

String transferStatusLabel(AppLocalizations l10n, TransferStatus s) => switch (s) {
      TransferStatus.requested => l10n.transferRequested,
      TransferStatus.pickedUp => l10n.transferPickedUp,
      TransferStatus.received => l10n.transferReceived,
      TransferStatus.cancelled => l10n.transferCancelled,
    };
