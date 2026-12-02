import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../data/ai_repository.dart';
import '../state/ai_providers.dart';

/// Ask IPMAPP: plain-English questions about the firm's own data, answered with the asker's own access.
/// The conversation lives only on this page (shortcut: not kept after leaving; keep it if people ask for history).
class AskPage extends ConsumerStatefulWidget {
  const AskPage({super.key});

  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  final _input = TextEditingController();
  final _turns = <({String q, String a})>[];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(String firmId) async {
    final l10n = AppLocalizations.of(context);
    final q = _input.text.trim();
    if (q.length < 3) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String clip(String s) => s.length > 4000 ? s.substring(0, 4000) : s; // earlier answers only give context
    final history = [
      for (final t in _turns) ...[
        {'role': 'user', 'text': clip(t.q)},
        {'role': 'assistant', 'text': clip(t.a)},
      ],
    ];
    try {
      final draft = await ref.read(aiRepositoryProvider).draft('ask', firmId, {
        'question': q,
        if (history.isNotEmpty) 'history': history.sublist(history.length > 10 ? history.length - 10 : 0),
      });
      if (!mounted) return;
      setState(() {
        _turns.add((q: q, a: draft['answer'] as String? ?? ''));
        _input.clear();
      });
    } catch (e) {
      final code = appErrorFrom(e);
      if (mounted) setState(() => _error = code == AppErrorCode.aiFailed ? l10n.askFailed : appErrorMessage(l10n, code));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(aiUsageProvider(firmId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final usage = ref.watch(aiUsageProvider(firm.id)).value;
    final reached = usage?.reached ?? false;

    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(l10n.askTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(l10n.askHelp),
          if (usage != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l10n.askUsage(usage.used, usage.limit), key: const Key('ask.usage'), style: theme.textTheme.bodySmall),
            ),
          for (final t in _turns) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: Card(
                color: theme.colorScheme.primaryContainer,
                child: Padding(padding: const EdgeInsets.all(12), child: Text(t.q)),
              ),
            ),
            Card(child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(t.a))),
          ],
          if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        ]),
      ),
      if (reached || _error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(reached ? l10n.errorAiLimitReached : _error!, style: TextStyle(color: theme.colorScheme.error)),
        ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(
            child: TextField(
              key: const Key('ask.input'),
              controller: _input,
              enabled: !reached,
              maxLength: 500,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(hintText: l10n.askHint, counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            key: const Key('ask.send'),
            tooltip: l10n.askSend,
            onPressed: reached || _busy || _input.text.trim().length < 3 ? null : () => _send(firm.id),
            icon: const Icon(Icons.send),
          ),
        ]),
      ),
    ]);
  }
}
