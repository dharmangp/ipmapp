import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../data/crm_repository.dart';
import '../models/lead.dart';
import '../state/crm_providers.dart';

/// WhatsApp message templates; `{name}` and `{firm}` are filled in when sending.
class MessageTemplatesPage extends ConsumerWidget {
  const MessageTemplatesPage({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, String firmId, [MessageTemplate? t]) async {
    final l10n = AppLocalizations.of(context);
    final name = TextEditingController(text: t?.name ?? '');
    final body = TextEditingController(text: t?.body ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t == null ? l10n.templateNew : l10n.templateEdit),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(key: const Key('template.name'), controller: name, decoration: InputDecoration(labelText: l10n.msgTemplateName)),
          TextField(
            key: const Key('template.body'),
            controller: body,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(labelText: l10n.templateBody, helperText: l10n.templateBodyHelp('{name}', '{firm}')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
          FilledButton(key: const Key('template.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await runMaterialsAction(
      context,
      () => ref.read(crmRepositoryProvider)
          .upsertMessageTemplate(firmId, {if (t != null) 'id': t.id, 'name': name.text.trim(), 'body': body.text.trim()}),
      after: () => ref.invalidate(messageTemplatesProvider(firmId)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.msgTemplatesTitle)),
      floatingActionButton: FloatingActionButton(
        key: const Key('templates.new'),
        tooltip: l10n.templateNew,
        onPressed: () => _edit(context, ref, firmId),
        child: const Icon(Icons.add),
      ),
      body: asyncBody(
        context,
        ref.watch(messageTemplatesProvider(firmId)),
        (rows) => rows.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Text(l10n.templatesNone))
            : ListView(children: [
                for (final t in rows)
                  ListTile(
                    key: Key('templates.row.${t.id}'),
                    title: Text(t.name),
                    subtitle: Text(t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => _edit(context, ref, firmId, t),
                    trailing: IconButton(
                      tooltip: l10n.actionDelete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => runMaterialsAction(context, () => ref.read(crmRepositoryProvider).deleteMessageTemplate(t.id),
                          after: () => ref.invalidate(messageTemplatesProvider(firmId))),
                    ),
                  ),
              ]),
        onRetry: () => ref.invalidate(messageTemplatesProvider(firmId)),
      ),
    );
  }
}
