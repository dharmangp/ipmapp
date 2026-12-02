import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/dpr/data/dpr_repository.dart';
import 'package:ipmapp/features/dpr/logic/dpr_draft_cache.dart';
import 'package:ipmapp/features/dpr/models/dpr.dart';
import 'package:ipmapp/features/dpr/ui/dpr_page.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/state/materials_providers.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_dpr_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

final _day = DateTime(2026, 12, 2);

void main() {
  testWidgets('the work-done text a site engineer types is saved with the DPR', (tester) async {
    final repo = FakeDprRepository();
    repo.results['getDpr'] = () => Future.value(Dpr.fromJson({
          'id': 'd1', 'project_id': 'p1', 'date': dbDay(_day), 'status': 'draft',
          'work_done': null, 'manpower_note': null, 'hindrances': null, 'safety': null, 'tomorrow_note': null, 'weather': null,
          'shared_with_client': false, 'submitted_by_name': null, 'submitted_at': null,
          'sections': {
            'manpower': {'planned': 0, 'present': 0, 'rows': []},
            'work': [], 'received': [], 'used': [], 'issues': [], 'tomorrow': [], 'transport': [],
          },
        }));
    repo.results['saveDpr'] = () => Future.value('d1');
    await pumpRouted(tester,
        initial: '/dpr',
        size: const Size(800, 3200),
        routes: [GoRoute(path: '/dpr', builder: (_, _) => DprPage(projectId: 'p1', date: _day)), stubRoute('/projects/:id')],
        overrides: [
          ...signedInOverrides(permissions: const {'dpr.submit'}),
          dprRepositoryProvider.overrideWithValue(repo),
          dprDraftCacheProvider.overrideWithValue(MemoryDprDraftCache()),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
          stockLevelsProvider.overrideWith((ref, loc) async => const <StockLevel>[]),
        ]);
    expect(find.byKey(const Key('dpr.ai')), findsNothing, reason: 'AI was removed');
    await tester.enterText(find.byKey(const Key('dpr.workDone')), 'Kitchen base units fixed.');
    await tester.ensureVisible(find.byKey(const Key('dpr.save')));
    await tester.tap(find.byKey(const Key('dpr.save')));
    await tester.pumpAndSettle();
    expect((repo.last('saveDpr')[2] as DprFields).toJson()['work_done'], 'Kitchen base units fixed.');
  });
}
