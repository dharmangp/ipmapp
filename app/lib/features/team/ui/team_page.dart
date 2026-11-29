import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/state/firm_providers.dart';
import '../../firm/state/session_controller.dart';
import '../../firm/ui/role_labels.dart';
import '../data/team_repository.dart';
import '../state/team_providers.dart';
import 'edit_roles_sheet.dart';
import 'invite_member_sheet.dart';

class TeamPage extends ConsumerWidget {
  const TeamPage({super.key});

  void _refresh(WidgetRef ref, String firmId) {
    ref.invalidate(membersProvider(firmId));
    ref.invalidate(pendingInvitationsProvider(firmId));
    ref.invalidate(firmStatusSummaryProvider(firmId));
  }

  Future<void> _openSheet(
    BuildContext context,
    WidgetRef ref,
    String firmId,
    Widget sheet, {
    String? doneMessage,
  }) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: SingleChildScrollView(child: sheet)),
    );
    if (changed == true) {
      _refresh(ref, firmId);
      if (doneMessage != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(doneMessage)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final canManage = ref.watch(myPermissionProvider('members.manage')).value ?? false;
    // Admin-only: the Admin role, admins' memberships, and permission overrides (server enforces too).
    final isAdmin = firm.isAdmin;
    final members = ref.watch(membersProvider(firm.id));
    final invites = canManage ? ref.watch(pendingInvitationsProvider(firm.id)).value ?? const [] : const <Invitation>[];
    final status = ref.watch(firmStatusSummaryProvider(firm.id)).value;

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('team.invite'),
              onPressed: () => _openSheet(
                context,
                ref,
                firm.id,
                InviteMemberSheet(firmId: firm.id, canGrantAdmin: isAdmin),
                doneMessage: l10n.inviteSent,
              ),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(l10n.actionInvite),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => _refresh(ref, firm.id),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.navTeam, style: Theme.of(context).textTheme.headlineSmall)),
                if (isAdmin)
                  TextButton.icon(
                    key: const Key('team.permissions'),
                    onPressed: () => context.go('/team/permissions'),
                    icon: const Icon(Icons.tune),
                    label: Text(l10n.rolePermissionsTitle),
                  ),
              ],
            ),
            if (status != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  status.coreUserLimit == null
                      ? l10n.teamCoreSeatsUnlimited(status.coreUsers)
                      : l10n.teamCoreSeats(status.coreUsers, status.coreUserLimit!),
                  key: const Key('team.seats'),
                ),
              ),
            if (status != null)
              Text(
                status.activeProjectLimit == null
                    ? l10n.projectsSeatsUnlimited(status.activeProjects)
                    : l10n.projectsSeats(status.activeProjects, status.activeProjectLimit!),
                key: const Key('team.projects'),
              ),
            if (members.hasError)
              Text(appErrorMessage(l10n, appErrorFrom(members.error!)))
            else if (!members.hasValue)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _SectionTitle(l10n.membersSection),
              for (final m in members.value!)
                _memberCard(
                  context,
                  ref,
                  firm.id,
                  m,
                  canEdit: canManage && (isAdmin || !m.roles.contains(AppRole.admin)),
                  isAdmin: isAdmin,
                  l10n: l10n,
                ),
            ],
            if (invites.isNotEmpty) ...[
              _SectionTitle(l10n.invitePendingSection),
              for (final i in invites)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.schedule_send_outlined),
                    title: Text(i.contact),
                    subtitle: Text(rolesLabel(l10n, i.roles)),
                    trailing: IconButton(
                      tooltip: l10n.actionCancelInvite,
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        try {
                          await ref.read(teamRepositoryProvider).cancelInvitation(i.id);
                          _refresh(ref, firm.id);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
                          }
                        }
                      },
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _memberCard(
    BuildContext context,
    WidgetRef ref,
    String firmId,
    Member m, {
    required bool canEdit,
    required bool isAdmin,
    required AppLocalizations l10n,
  }) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: m.fullName == null || m.fullName!.trim().isEmpty
              ? const Icon(Icons.person_outline)
              : Text(m.fullName!.trim().characters.first.toUpperCase()),
        ),
        title: Text(m.displayName),
        subtitle: Text([rolesLabel(l10n, m.roles), m.email ?? m.phone].whereType<String>().join(' · ')),
        trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
        onTap: canEdit
            ? () => _openSheet(context, ref, firmId, EditRolesSheet(firmId: firmId, member: m, canGrantAdmin: isAdmin))
            : null,
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
