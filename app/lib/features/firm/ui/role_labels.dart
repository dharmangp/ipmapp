import '../../../l10n/app_localizations.dart';
import '../models/app_role.dart';

String roleLabel(AppLocalizations l10n, AppRole role) => switch (role) {
      AppRole.admin => l10n.roleAdmin,
      AppRole.projectManager => l10n.roleProjectManager,
      AppRole.designer => l10n.roleDesigner,
      AppRole.purchaseManager => l10n.rolePurchaseManager,
      AppRole.siteEngineer => l10n.roleSiteEngineer,
      AppRole.accountant => l10n.roleAccountant,
      AppRole.rider => l10n.roleRider,
      AppRole.labour => l10n.roleLabour,
      AppRole.contractor => l10n.roleContractor,
      AppRole.client => l10n.roleClient,
    };

String rolesLabel(AppLocalizations l10n, List<AppRole> roles) => roles.map((r) => roleLabel(l10n, r)).join(', ');
