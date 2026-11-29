import '../../../l10n/app_localizations.dart';
import '../models/ffe_item.dart';

String ffeCategoryLabel(AppLocalizations l10n, FfeCategory c) => switch (c) {
      FfeCategory.furniture => l10n.ffeCatFurniture,
      FfeCategory.fixture => l10n.ffeCatFixture,
      FfeCategory.finish => l10n.ffeCatFinish,
      FfeCategory.appliance => l10n.ffeCatAppliance,
      FfeCategory.softFurnishing => l10n.ffeCatSoftFurnishing,
      FfeCategory.lighting => l10n.ffeCatLighting,
      FfeCategory.sanitaryware => l10n.ffeCatSanitaryware,
    };

String ffeSupplyLabel(AppLocalizations l10n, FfeSupplyMode m) => switch (m) {
      FfeSupplyMode.inHouse => l10n.ffeSupplyInHouse,
      FfeSupplyMode.bought => l10n.ffeSupplyBought,
      FfeSupplyMode.clientSupplied => l10n.ffeSupplyClient,
    };

String ffeStatusLabel(AppLocalizations l10n, FfeStatus s) => switch (s) {
      FfeStatus.specified => l10n.ffeStatusSpecified,
      FfeStatus.awaitingApproval => l10n.ffeStatusAwaitingApproval,
      FfeStatus.approved => l10n.ffeStatusApproved,
      FfeStatus.ordered => l10n.ffeStatusOrdered,
      FfeStatus.delivered => l10n.ffeStatusDelivered,
      FfeStatus.installed => l10n.ffeStatusInstalled,
    };
