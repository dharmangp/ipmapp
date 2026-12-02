import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/ai/data/ai_repository.dart';
import 'package:ipmapp/features/ai/models/ai.dart';
import 'package:ipmapp/features/ai/ui/ask_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_ai_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<FakeAiRepository> _pump(WidgetTester tester, {AiUsage usage = const AiUsage(used: 12, limit: 100)}) async {
  final repo = FakeAiRepository();
  repo.results['aiUsageMonth'] = () => Future.value(usage);
  var n = 0;
  repo.results['draft'] = () => Future.value(<String, dynamic>{'answer': 'Answer ${++n}'});
  await pumpRouted(tester,
      initial: '/ask',
      routes: [GoRoute(path: '/ask', builder: (_, _) => const Scaffold(body: AskPage()))],
      overrides: [...signedInOverrides(), aiRepositoryProvider.overrideWithValue(repo)]);
  return repo;
}

Future<void> _ask(WidgetTester tester, String q) async {
  await tester.enterText(find.byKey(const Key('ask.input')), q);
  await tester.pump();
  await tester.tap(find.byKey(const Key('ask.send')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a question gets an answer, and the next one carries the conversation', (tester) async {
    final repo = await _pump(tester);
    expect(find.text('12 of 100 AI requests used this month'), findsOneWidget);
    await _ask(tester, 'What is pending for Sharma Residence?');
    expect(find.text('What is pending for Sharma Residence?'), findsOneWidget);
    expect(find.text('Answer 1'), findsOneWidget);
    expect(repo.last('draft'), ['ask', 'f1', {'question': 'What is pending for Sharma Residence?'}]);
    await _ask(tester, 'And for Kapoor Villa?');
    expect(find.text('Answer 2'), findsOneWidget);
    expect(repo.last('draft')[2], {
      'question': 'And for Kapoor Villa?',
      'history': [
        {'role': 'user', 'text': 'What is pending for Sharma Residence?'},
        {'role': 'assistant', 'text': 'Answer 1'},
      ],
    });
    expect(repo.count('aiUsageMonth'), greaterThanOrEqualTo(3), reason: 'the count refreshes after each answer');
  });

  testWidgets('at the limit the input is disabled and the limit is explained', (tester) async {
    await _pump(tester, usage: const AiUsage(used: 100, limit: 100));
    expect(tester.widget<TextField>(find.byKey(const Key('ask.input'))).enabled, isFalse);
    expect(find.text("Your firm has used this month's AI requests."), findsOneWidget);
  });

  testWidgets('a failed answer is explained and the question stays in the box', (tester) async {
    final repo = await _pump(tester);
    repo.failNext['draft'] = const AppException(AppErrorCode.aiFailed);
    await _ask(tester, 'Something odd');
    expect(find.text("Couldn't answer that. Try rephrasing."), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('ask.input'))).controller!.text, 'Something odd');
  });
}
