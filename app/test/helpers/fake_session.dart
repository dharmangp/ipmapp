import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/firm/models/firm.dart';
import 'package:ipmapp/features/firm/models/firm_status_summary.dart';
import 'package:ipmapp/features/firm/state/firm_providers.dart';
import 'package:ipmapp/features/firm/state/session_controller.dart';
import 'package:ipmapp/features/firm/state/session_snapshot.dart';
import 'package:ipmapp/features/team/state/team_providers.dart';

class FakeSessionController extends SessionController {
  FakeSessionController(this.snapshot);

  final SessionSnapshot snapshot;

  @override
  SessionSnapshot build() => snapshot;
}

/// Overrides for a signed-in user in firm 'f1' with [roles], the given permissions, and a trial status.
List<Override> signedInOverrides({
  List<AppRole> roles = const [AppRole.admin],
  Set<String> permissions = const {'projects.create', 'members.manage'},
  int activeProjects = 2,
  int? activeProjectLimit = 5,
}) =>
    [
      sessionControllerProvider.overrideWith(() => FakeSessionController(SessionSnapshot(
            loading: false,
            signedIn: true,
            isPlatformAdmin: false,
            firms: [FirmSummary(id: 'f1', name: 'Mehta Interiors', roles: roles)],
            activeFirmId: 'f1',
          ))),
      myPermissionProvider.overrideWith((ref, key) async => permissions.contains(key)),
      firmStatusSummaryProvider.overrideWith((ref, firmId) async => FirmStatusSummary(
            status: FirmStatus.trial,
            writeMode: WriteMode.full,
            planId: 'starter',
            trialEndsAt: DateTime(2026, 12, 14),
            graceEndsAt: null,
            coreUsers: 1,
            coreUserLimit: 3,
            activeProjects: activeProjects,
            activeProjectLimit: activeProjectLimit,
          )),
    ];
