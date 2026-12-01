import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'money_labels.dart';

/// Records an expense or a petty-cash slip. The expense id is made here so the slip photos go to
/// `{firm}/expenses/{id}/` first; a retry after a lost response is a no-op on the server.
class ExpenseSheet extends ConsumerStatefulWidget {
  const ExpenseSheet({super.key, required this.firmId, this.projectId});

  final String firmId;
  final String? projectId;

  @override
  ConsumerState<ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<ExpenseSheet> {
  final _id = const Uuid().v4();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  late String? _projectId = widget.projectId;
  String? _headId;
  String? _vendorId;
  bool _petty = false;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  final _photos = <PickedFile>[];
  bool _saving = false;

  int? get _amountPaise => rupeesToPaise(_amount.text);

  bool get _ok =>
      !_saving && _projectId != null && _headId != null && (_amountPaise ?? 0) > 0 && _desc.text.trim().isNotEmpty &&
      (!_petty || _photos.isNotEmpty);

  Future<void> _addPhotos() async {
    final picked = await ref.read(pickersProvider).photos(max: 5);
    if (mounted) setState(() => _photos.addAll(picked.take(5 - _photos.length)));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(accountsRepositoryProvider);
    final navigator = Navigator.of(context);
    final id = await runMaterialsAction(context, () async {
      final paths = [
        for (final (i, p) in _photos.indexed) await repo.uploadExpensePhoto(widget.firmId, _id, i, p.bytes),
      ];
      return repo.recordExpense({
        'id': _id,
        'project_id': _projectId,
        'cost_head_id': _headId,
        'amount_paise': _amountPaise,
        'spent_on': dbDay(_date),
        'description': _desc.text.trim(),
        'vendor_id': _vendorId,
        'petty_cash': _petty,
        'photo_paths': paths,
      });
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) {
      refreshMoney(ref);
      if (navigator.canPop()) navigator.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final projects = [for (final p in ref.watch(projectsListProvider(widget.firmId)).value ?? const []) if (p.status.usesSlot) p];
    final heads = [for (final h in ref.watch(costHeadsProvider(widget.firmId)).value ?? const <CostHead>[]) if (h.active) h];
    final vendors = ref.watch(vendorsProvider(widget.firmId)).value ?? const <VendorRow>[];
    _projectId ??= projects.firstOrNull?.id;
    _headId ??= heads.where((h) => h.systemKey == null).firstOrNull?.id ?? heads.firstOrNull?.id;
    final today = DateUtils.dateOnly(DateTime.now());

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.expTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('expense.project'),
            isExpanded: true,
            initialValue: _projectId,
            decoration: InputDecoration(labelText: l10n.expProject),
            items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() => _projectId = v),
          ),
          DropdownButtonFormField<String>(
            key: const Key('expense.head'),
            isExpanded: true,
            initialValue: _headId,
            decoration: InputDecoration(labelText: l10n.expHead),
            items: [for (final h in heads) DropdownMenuItem(value: h.id, child: Text(h.name))],
            onChanged: (v) => setState(() => _headId = v),
          ),
          TextField(
            key: const Key('expense.amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.expAmount),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const Key('expense.desc'),
            controller: _desc,
            decoration: InputDecoration(labelText: l10n.expDescription),
            onChanged: (_) => setState(() {}),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('expense.date'),
              icon: const Icon(Icons.event_outlined),
              label: Text('${l10n.expDate}: ${shortDate(context, _date)}'),
              onPressed: () async {
                final d = await pickDate(context, _date, first: today.subtract(const Duration(days: 90)), last: today);
                if (d != null) setState(() => _date = d);
              },
            ),
          ),
          if (vendors.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: const Key('expense.vendor'),
              isExpanded: true,
              initialValue: _vendorId,
              decoration: InputDecoration(labelText: l10n.expVendor),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.expNoVendor)),
                for (final v in vendors) DropdownMenuItem(value: v.id, child: Text(v.name)),
              ],
              onChanged: (v) => setState(() => _vendorId = v),
            ),
          SwitchListTile(
            key: const Key('expense.petty'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.expPetty),
            value: _petty,
            onChanged: (v) => setState(() => _petty = v),
          ),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('expense.photos'),
              onPressed: _photos.length >= 5 ? null : _addPhotos,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(l10n.expPhotos),
            ),
            const SizedBox(width: 12),
            if (_photos.isNotEmpty) Text(l10n.expPhotoCount(_photos.length)),
          ]),
          if (_petty && _photos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l10n.expPhotoNeeded, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 12),
          FilledButton(key: const Key('expense.save'), onPressed: _ok ? _save : null, child: Text(l10n.actionSave)),
        ]),
      ),
    );
  }
}
