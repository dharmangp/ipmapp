import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../models/project.dart';
import '../../state/projects_providers.dart';
import 'tab_helpers.dart';

class CommentsTab extends ConsumerStatefulWidget {
  const CommentsTab({super.key, required this.project});

  final ProjectDetail project;

  @override
  ConsumerState<CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends ConsumerState<CommentsTab> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool _shared = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    final ok = await runProjectAction(context, ref, widget.project.id,
        () => ref.read(projectsRepositoryProvider).addComment(widget.project.id, _text.text.trim(), clientVisible: _shared));
    if (ok) {
      _text.clear();
      _shared = false;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final comments = ref.watch(commentsProvider(widget.project.id));
    final fmt = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());

    return Column(children: [
      Expanded(
        child: switch (comments) {
          AsyncValue(:final error?) => Center(child: Text(appErrorMessage(l10n, appErrorFrom(error)))),
          AsyncValue(:final value?) when value.isEmpty => Center(child: Text(l10n.commentsEmpty)),
          AsyncValue(:final value?) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final c in value)
                  ListTile(
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: Text(c.body),
                    subtitle: Text([
                      widget.project.memberById(c.authorId)?.displayName ?? l10n.commentsFormerMember,
                      fmt.format(c.createdAt),
                      if (c.clientVisible) l10n.commentsClientVisible,
                    ].join(' · ')),
                  ),
              ],
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          FilterChip(
            key: const Key('comments.clientVisible'),
            avatar: const Icon(Icons.visibility_outlined, size: 18),
            label: Text(l10n.commentsShareWithClient),
            selected: _shared,
            onSelected: (v) => setState(() => _shared = v),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('comments.input'),
              controller: _text,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(hintText: l10n.commentsHint),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            key: const Key('comments.send'),
            tooltip: l10n.commentsSend,
            onPressed: _busy || _text.text.trim().isEmpty ? null : _send,
            icon: const Icon(Icons.send),
          ),
        ]),
      ),
    ]);
  }
}
