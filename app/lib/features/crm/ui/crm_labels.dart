import '../../../l10n/app_localizations.dart';
import '../models/lead.dart';

String leadStageLabel(AppLocalizations l10n, LeadStage s) => switch (s) {
      LeadStage.newLead => l10n.leadStageNew,
      LeadStage.contacted => l10n.leadStageContacted,
      LeadStage.siteVisit => l10n.leadStageSiteVisit,
      LeadStage.designPresented => l10n.leadStageDesignPresented,
      LeadStage.quotationSent => l10n.leadStageQuotationSent,
      LeadStage.negotiation => l10n.leadStageNegotiation,
      LeadStage.won => l10n.leadStageWon,
      LeadStage.lost => l10n.leadStageLost,
    };

String callOutcomeLabel(AppLocalizations l10n, CallOutcome o) => switch (o) {
      CallOutcome.connected => l10n.callConnected,
      CallOutcome.noAnswer => l10n.callNoAnswer,
      CallOutcome.busy => l10n.callBusy,
      CallOutcome.callback => l10n.callCallback,
      CallOutcome.notInterested => l10n.callNotInterested,
      CallOutcome.wrongNumber => l10n.callWrongNumber,
    };
