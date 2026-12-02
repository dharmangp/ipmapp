import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/ai/ui/ai_project_setup_page.dart';
import '../../features/ai/ui/ask_page.dart';
import '../../features/auth/ui/check_email_page.dart';
import '../../features/auth/ui/forgot_password_page.dart';
import '../../features/auth/ui/otp_page.dart';
import '../../features/auth/ui/sign_in_page.dart';
import '../../features/auth/ui/sign_up_page.dart';
import '../../features/firm/state/session_controller.dart';
import '../../features/firm/ui/create_firm_page.dart';
import '../../features/firm/ui/select_firm_page.dart';
import '../../features/firm/ui/splash_page.dart';
import '../../features/home/ui/home_page.dart';
import '../../features/accounts/ui/firm_profile_page.dart';
import '../../features/accounts/ui/invoice_page.dart';
import '../../features/accounts/ui/ledger_page.dart';
import '../../features/accounts/ui/money_hub_page.dart';
import '../../features/accounts/ui/public_invoice_page.dart';
import '../../features/labour/ui/labour_hub_page.dart';
import '../../features/labour/ui/my_attendance_page.dart';
import '../../features/materials/ui/materials_hub_page.dart';
import '../../features/materials/ui/request_detail_page.dart';
import '../../features/materials/ui/request_edit_page.dart';
import '../../features/owner_console/ui/owner_firm_detail_page.dart';
import '../../features/owner_console/ui/owner_firms_page.dart';
import '../../features/owner_console/ui/platform_settings_page.dart';
import '../../features/projects/ui/create_project_page.dart';
import '../../features/projects/ui/project_detail_page.dart';
import '../../features/projects/ui/templates_page.dart';
import '../../features/projects/ui/projects_list_page.dart';
import '../../features/team/ui/role_permissions_page.dart';
import '../../features/team/ui/team_page.dart';
import '../../features/approvals/ui/approval_editor_page.dart';
import '../../features/tally/ui/tally_ledgers_page.dart';
import '../../features/tally/ui/tally_page.dart';
import '../../features/boq/ui/boq_import_page.dart';
import '../../features/crm/ui/lead_detail_page.dart';
import '../../features/crm/ui/lead_edit_page.dart';
import '../../features/crm/ui/lead_import_page.dart';
import '../../features/crm/ui/leads_page.dart';
import '../../features/crm/ui/templates_page.dart' show MessageTemplatesPage;
import '../../features/dpr/ui/dpr_page.dart';
import '../../features/portal/ui/portal_approval_page.dart';
import '../../features/portal/ui/portal_project_page.dart';
import '../../features/notifications/ui/inbox_page.dart';
import '../../features/notifications/ui/notification_prefs_page.dart';
import '../../features/reports/ui/reports_page.dart';
import '../../features/transport/ui/transport_detail_page.dart';
import '../../features/transport/ui/transport_edit_page.dart';
import '../../features/transport/ui/transport_list_page.dart';
import '../layout/app_shell.dart';
import 'redirect.dart';

/// Signed-in pages that live inside the navigation shell. Later tasks add to this list.
List<RouteBase> shellRoutes() => [
      GoRoute(path: '/', builder: (_, _) => const HomePage()),
      GoRoute(path: '/projects', builder: (_, _) => const ProjectsListPage()),
      GoRoute(path: '/projects/new', builder: (_, _) => const CreateProjectPage()),
      GoRoute(path: '/projects/new/ai', builder: (_, _) => const AiProjectSetupPage()),
      GoRoute(path: '/ask', builder: (_, _) => const AskPage()),
      GoRoute(path: '/projects/templates', builder: (_, _) => const TemplatesPage()),
      GoRoute(
        path: '/projects/:id',
        builder: (_, s) => ProjectDetailPage(
          projectId: s.pathParameters['id']!,
          tab: ProjectDetailPage.tabFrom(s.uri.queryParameters['tab']),
        ),
      ),
      GoRoute(
        path: '/materials',
        builder: (_, s) => MaterialsHubPage(tab: MaterialsHubPage.tabFrom(s.uri.queryParameters['tab'])),
      ),
      GoRoute(
        path: '/materials/requests/new',
        builder: (_, s) => RequestEditPage(
          projectId: s.uri.queryParameters['project'],
          storeId: s.uri.queryParameters['store'],
          activityId: s.uri.queryParameters['activity'],
        ),
      ),
      GoRoute(
        path: '/materials/requests/:id/edit',
        builder: (_, s) => RequestEditPage(requestId: s.pathParameters['id']),
      ),
      GoRoute(
        path: '/materials/requests/:id',
        builder: (_, s) => RequestDetailPage(requestId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/transport', builder: (_, s) => TransportListPage(filter: s.uri.queryParameters['filter'])),
      GoRoute(
        path: '/transport/new',
        builder: (_, s) => TransportEditPage(
          projectId: s.uri.queryParameters['project'],
          activityId: s.uri.queryParameters['activity'],
        ),
      ),
      GoRoute(path: '/transport/:id/edit', builder: (_, s) => TransportEditPage(requestId: s.pathParameters['id'])),
      GoRoute(path: '/transport/:id', builder: (_, s) => TransportDetailPage(requestId: s.pathParameters['id']!)),
      GoRoute(
        path: '/dpr',
        builder: (_, s) => DprPage(
          key: ValueKey(s.uri.toString()),
          projectId: s.uri.queryParameters['project'] ?? '',
          date: DateTime.tryParse(s.uri.queryParameters['date'] ?? ''),
        ),
      ),
      GoRoute(path: '/leads', builder: (_, s) => LeadsPage(key: ValueKey(s.uri.toString()), view: s.uri.queryParameters['view'])),
      GoRoute(path: '/leads/new', builder: (_, _) => const LeadEditPage()),
      GoRoute(path: '/leads/import', builder: (_, _) => const LeadImportPage()),
      GoRoute(path: '/leads/:id/edit', builder: (_, s) => LeadEditPage(leadId: s.pathParameters['id'])),
      GoRoute(path: '/leads/:id', builder: (_, s) => LeadDetailPage(leadId: s.pathParameters['id']!)),
      GoRoute(path: '/settings/message-templates', builder: (_, _) => const MessageTemplatesPage()),
      GoRoute(path: '/projects/:id/boq/import', builder: (_, s) => BoqImportPage(projectId: s.pathParameters['id']!)),
      GoRoute(path: '/money/tally', builder: (_, _) => const TallyPage()),
      GoRoute(path: '/money/tally/ledgers', builder: (_, _) => const TallyLedgersPage()),
      GoRoute(path: '/approvals/:id', builder: (_, s) => ApprovalEditorPage(itemId: s.pathParameters['id']!)),
      GoRoute(path: '/portal/approvals/:id', builder: (_, s) => PortalApprovalPage(itemId: s.pathParameters['id']!)),
      GoRoute(
        path: '/portal/:project',
        builder: (_, s) => PortalProjectPage(projectId: s.pathParameters['project']!, tab: s.uri.queryParameters['tab']),
      ),
      GoRoute(path: '/inbox', builder: (_, _) => const InboxPage()),
      GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationPrefsPage()),
      GoRoute(path: '/reports', builder: (_, _) => const ReportsPage()),
      GoRoute(path: '/me/attendance', builder: (_, _) => const MyAttendancePage()),
      GoRoute(path: '/labour', builder: (_, s) => LabourHubPage(tab: LabourHubPage.tabFrom(s.uri.queryParameters['tab']))),
      GoRoute(path: '/money', builder: (_, s) => MoneyHubPage(tab: MoneyHubPage.tabFrom(s.uri.queryParameters['tab']))),
      GoRoute(
        path: '/money/invoice/:id',
        builder: (_, s) => InvoicePage(
          key: ValueKey(s.uri.toString()),
          invoiceId: s.pathParameters['id']!,
          projectId: s.uri.queryParameters['project'],
          originalId: s.uri.queryParameters['original'],
        ),
      ),
      GoRoute(path: '/settings/firm', builder: (_, _) => const FirmProfilePage()),
      GoRoute(
        path: '/ledger/:kind/:id',
        builder: (_, s) => LedgerPage(kind: s.pathParameters['kind']!, id: s.pathParameters['id']!, name: s.uri.queryParameters['name']),
      ),
      GoRoute(path: '/team', builder: (_, _) => const TeamPage()),
      GoRoute(path: '/team/permissions', builder: (_, _) => const _ActiveFirmPermissions()),
      GoRoute(path: '/owner', builder: (_, _) => const OwnerFirmsPage()),
      GoRoute(path: '/owner/settings', builder: (_, _) => const PlatformSettingsPage()),
      GoRoute(
        path: '/owner/firms/:id',
        builder: (_, s) => OwnerFirmDetailPage(firmId: s.pathParameters['id']!),
      ),
    ];

/// Role permissions for the active firm.
class _ActiveFirmPermissions extends ConsumerWidget {
  const _ActiveFirmPermissions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    return firm == null ? const SizedBox.shrink() : RolePermissionsPage(firmId: firm.id);
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionControllerProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (_, state) => resolveRedirect(ref.read(sessionControllerProvider), state.uri.path),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInPage()),
      GoRoute(path: '/sign-up', builder: (_, _) => const SignUpPage()),
      GoRoute(path: '/otp', builder: (_, s) => OtpPage(phone: s.uri.queryParameters['phone'] ?? '')),
      GoRoute(path: '/check-email', builder: (_, _) => const CheckEmailPage()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordPage()),
      GoRoute(path: '/onboarding/create-firm', builder: (_, _) => const CreateFirmPage()),
      GoRoute(path: '/select-firm', builder: (_, _) => const SelectFirmPage()),
      GoRoute(path: '/i/:token', builder: (_, s) => PublicInvoicePage(token: s.pathParameters['token']!)),
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.uri.path, child: child),
        routes: shellRoutes(),
      ),
    ],
  );
});
