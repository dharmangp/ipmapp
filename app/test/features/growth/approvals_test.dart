import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/approvals/data/approvals_repository.dart';
import 'package:ipmapp/features/approvals/models/approval.dart';
import 'package:ipmapp/features/approvals/ui/approval_editor_page.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_approvals_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'oak.jpg', bytes: Uint8List.fromList([1]), mime: 'image/jpeg')];
}

Map<String, dynamic> _item({String status = 'draft', int revision = 1, List<Map<String, dynamic>> options = const [],
        List<Map<String, dynamic>> responses = const [], String? approvedOption}) =>
    {
      'id': 'a1', 'project_id': 'p1', 'title': 'Kitchen laminate', 'room': 'Kitchen', 'category': 'laminate', 'status': status,
      'revision': revision, 'blocks_activities': true, 'activity_ids': <String>[], 'overdue': false,
      'approved_option_id': approvedOption, 'locked_at': approvedOption == null ? null : '2026-12-01T08:00:00Z',
      'created_at': '2026-12-01T05:00:00Z', 'options': options, 'responses': responses, 'project_name': 'Sharma Residence',
    };

Future<FakeApprovalsRepository> _pumpEditor(WidgetTester tester, Map<String, dynamic> Function() item) async {
  final repo = FakeApprovalsRepository();
  repo.results['getApprovalItem'] = () => Future.value(ApprovalItem.fromJson(item()));
  repo.results['addApprovalOption'] = () => Future.value('o9');
  repo.results['changeApprovedItem'] = () => Future.value('v1');
  await pumpRouted(tester,
      initial: '/approvals/a1',
      size: const Size(900, 1800),
      routes: [GoRoute(path: '/approvals/:id', builder: (_, s) => ApprovalEditorPage(itemId: s.pathParameters['id']!))],
      overrides: [
        ...signedInOverrides(permissions: const {'design.approvals'}),
        approvalsRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        pickersProvider.overrideWithValue(_Pickers()),
      ]);
  return repo;
}

void main() {
  testWidgets('send waits for an option; adding one uploads its photo first', (tester) async {
    var options = <Map<String, dynamic>>[];
    final repo = await _pumpEditor(tester, () => _item(options: options));
    expect(tester.widget<FilledButton>(find.byKey(const Key('approval.send'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('approval.addOption')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('option.label')), 'Oak');
    await tester.tap(find.byKey(const Key('option.addPhoto')));
    await tester.pumpAndSettle();
    options = [
      {'id': 'o9', 'revision': 1, 'label': 'Oak', 'position': 1, 'files': []},
    ];
    await tester.tap(find.byKey(const Key('option.save')));
    await tester.pumpAndSettle();
    expect(repo.order.indexOf('uploadOptionFile'), lessThan(repo.order.indexOf('addApprovalOption')));
    final opt = repo.last('addApprovalOption')[1] as Map;
    expect(opt['label'], 'Oak');
    expect(((opt['files'] as List).single as Map)['path'], startsWith('f1/projects/p1/approvals/a1/'));
    await tester.tap(find.byKey(const Key('approval.send')));
    await tester.pumpAndSettle();
    expect(repo.last('sendApproval'), ['a1']);
  });

  testWidgets('an approved item is locked; a change after approval raises a variation', (tester) async {
    final repo = await _pumpEditor(
        tester,
        () => _item(status: 'approved', options: [
              {'id': 'o1', 'revision': 1, 'label': 'Oak', 'position': 1, 'files': []},
            ], approvedOption: 'o1'));
    expect(find.byIcon(Icons.lock), findsWidgets);
    expect(find.byKey(const Key('approval.send')), findsNothing);
    await tester.tap(find.byKey(const Key('approval.change')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('change.reason')), 'Matt finish');
    await tester.enterText(find.byKey(const Key('change.amount')), '2500');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('change.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('changeApprovedItem'), ['a1', 'Matt finish', 250000]);
  });

  testWidgets('an earlier revision shows read-only with the client\'s response', (tester) async {
    await _pumpEditor(
        tester,
        () => _item(status: 'changes_requested', revision: 2, options: [
              {'id': 'o1', 'revision': 1, 'label': 'Oak', 'position': 1, 'files': []},
            ], responses: [
              {'revision': 1, 'response': 'changes', 'comment': 'Darker', 'by_name': 'Cleo', 'created_at': '2026-12-01T07:00:00Z'},
            ]));
    expect(find.text('R1'), findsOneWidget);
    expect(find.textContaining('Darker'), findsOneWidget);
    expect(find.byKey(const Key('option.delete.o1')), findsNothing);
  });

  testWidgets('Home lists overdue approvals for a designer only', (tester) async {
    Future<void> pumpHome(Set<String> perms, List<AppRole> roles) async {
      final repo = FakeApprovalsRepository()
        ..results['overdueApprovals'] = () => Future.value([
              OverdueApproval.fromJson(
                  {'id': 'a1', 'project_id': 'p1', 'project': 'Sharma Residence', 'title': 'Kitchen laminate', 'days_overdue': 2}),
            ]);
      await pumpRouted(tester,
          initial: '/',
          routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: HomePage())), stubRoute('/approvals/:id')],
          overrides: [
            ...signedInOverrides(roles: roles, permissions: perms),
            approvalsRepositoryProvider.overrideWithValue(repo),
            projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
          ]);
    }

    await pumpHome(const {'design.approvals'}, const [AppRole.designer]);
    expect(find.text('Kitchen laminate · 2 days overdue'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpHome(const {}, const [AppRole.siteEngineer]);
    expect(find.text('Kitchen laminate · 2 days overdue'), findsNothing);
  });
}
