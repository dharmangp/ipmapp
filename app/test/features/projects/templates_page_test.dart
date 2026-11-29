import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/project_items.dart';
import 'package:ipmapp/features/projects/ui/templates_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('default template is starred; another can be made default', (tester) async {
    final repo = FakeProjectsRepository()
      ..templates = const [
        ProjectTemplate(id: 't1', name: 'Interior – full scope', isDefault: true),
        ProjectTemplate(id: 't2', name: '2BHK full', isDefault: false),
      ];
    await pumpRouted(
      tester,
      initial: '/',
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: TemplatesPage()))],
      overrides: [projectsRepositoryProvider.overrideWithValue(repo), ...signedInOverrides()],
    );
    expect(find.descendant(of: find.byKey(const Key('template.t1')), matching: find.byIcon(Icons.star)), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('template.t2')), matching: find.byIcon(Icons.star)), findsNothing);

    await tester.tap(find.byKey(const Key('template.makeDefault.t2')));
    await tester.pumpAndSettle();
    expect(repo.calls['setDefaultTemplate']!.single, ['t2']);
  });
}
