import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/launcher.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../approvals/data/approvals_repository.dart';
import '../../approvals/models/approval.dart';
import '../../approvals/state/approvals_providers.dart';
import '../../approvals/ui/approval_labels.dart';
import '../../materials/ui/materials_helpers.dart';
import '../state/portal_providers.dart';
import 'portal_widgets.dart';

/// The client's answer to a design approval: pick an option and approve, or ask for changes / reject with a comment.
class PortalApprovalPage extends ConsumerStatefulWidget {
  const PortalApprovalPage({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<PortalApprovalPage> createState() => _PortalApprovalPageState();
}

class _PortalApprovalPageState extends ConsumerState<PortalApprovalPage> {
  String? _chosen;

  Future<void> _respond(ApprovalItem i, ApprovalResponseKind kind) async {
    final l10n = AppLocalizations.of(context);
    String? comment;
    if (kind != ApprovalResponseKind.approved) {
      comment = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(
          title: kind == ApprovalResponseKind.changes ? l10n.portalAskChanges : l10n.portalReject,
          label: l10n.portalReason,
          confirm: l10n.portalSend,
        ),
      );
      if (comment == null || !mounted) return;
    }
    await runMaterialsAction(
      context,
      () => ref.read(approvalsRepositoryProvider)
          .respondApproval(i.id, kind == ApprovalResponseKind.approved ? _chosen : null, kind, comment),
      after: () {
        ref.invalidate(approvalItemProvider(i.id));
        refreshPortal(ref);
      },
    );
  }

  Widget _option(ApprovalItem i, ApprovalOption o, {required bool choosable}) {
    final l10n = AppLocalizations.of(context);
    final selected = choosable ? _chosen == o.id : o.id == i.approvedOptionId;
    return Card(
      shape: selected
          ? RoundedRectangleBorder(
              side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2), borderRadius: BorderRadius.circular(12))
          : null,
      child: InkWell(
        key: Key('portal.option.${o.id}'),
        onTap: choosable ? () => setState(() => _chosen = o.id) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (choosable) Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20),
              const SizedBox(width: 6),
              Expanded(child: Text(o.label, style: Theme.of(context).textTheme.titleSmall)),
            ]),
            if (o.code != null || o.brand != null) Text([if (o.code != null) o.code!, if (o.brand != null) o.brand!].join(' · ')),
            if (o.priceDiffPaise != null && o.priceDiffPaise != 0)
              Text(l10n.approvalPriceDiff('${o.priceDiffPaise! > 0 ? '+' : '−'}${formatInr(o.priceDiffPaise!.abs())}')),
            if (o.notes != null) Text(o.notes!),
            if (o.files.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [for (final f in o.files) _FileThumb(file: f)]),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final v = ref.watch(approvalItemProvider(widget.itemId));
    final when = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    return Scaffold(
      appBar: AppBar(title: Text(v.value?.title ?? l10n.approvalsTitle)),
      body: asyncBody(context, v, (i) {
        final pending = i.status == ApprovalStatus.pending;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Text([
            if (i.projectName != null) i.projectName!,
            if (i.room != null) i.room!,
            approvalCategoryLabel(l10n, i.category),
          ].join(' · ')),
          if (i.dueDate != null && pending) Text(l10n.approvalDueOn(when.format(i.dueDate!))),
          if (i.locked && i.lockedAt != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                const Icon(Icons.lock, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(l10n.approvalApprovedOn(when.format(i.lockedAt!), i.approvedOption?.label ?? ''))),
              ]),
            ),
          if (!pending && !i.locked) Text(l10n.portalWaitingForDesigner, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(l10n.approvalRevision(pending || i.locked ? i.revision : i.revision - 1), style: theme.textTheme.titleMedium),
          for (final o in i.optionsFor(pending || i.locked ? i.revision : i.revision - 1)) _option(i, o, choosable: pending),
          if (pending) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                key: const Key('respond.approve'),
                onPressed: _chosen == null ? null : () => _respond(i, ApprovalResponseKind.approved),
                child: Text(l10n.portalApproveOption),
              ),
              OutlinedButton(
                key: const Key('respond.changes'),
                onPressed: () => _respond(i, ApprovalResponseKind.changes),
                child: Text(l10n.portalAskChanges),
              ),
              TextButton(
                key: const Key('respond.reject'),
                onPressed: () => _respond(i, ApprovalResponseKind.rejected),
                child: Text(l10n.portalReject),
              ),
            ]),
          ],
          for (var rev = (pending || i.locked ? i.revision : i.revision - 1) - 1; rev >= 1; rev--) ...[
            const Divider(height: 32),
            Text('R$rev', style: theme.textTheme.titleMedium),
            for (final o in i.optionsFor(rev)) _option(i, o, choosable: false),
            for (final r in i.responsesFor(rev))
              Text([approvalResponseLabel(l10n, r.kind), if (r.comment != null) '“${r.comment}”', when.format(r.at)].join(' · ')),
          ],
        ]);
      }, onRetry: () => ref.invalidate(approvalItemProvider(widget.itemId))),
    );
  }
}

class _FileThumb extends ConsumerWidget {
  const _FileThumb({required this.file});

  final ApprovalFile file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(approvalFileUrlProvider(file.path)).value;
    final open = url == null ? null : () => ref.read(urlLauncherProvider)(Uri.parse(url));
    if (file.isPdf) {
      return ActionChip(avatar: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: Text(file.name), onPressed: open);
    }
    return InkWell(
      onTap: open,
      child: SizedBox(
        width: 120,
        height: 90,
        child: url == null
            ? const ColoredBox(color: Colors.black12, child: Icon(Icons.image_outlined))
            : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}
