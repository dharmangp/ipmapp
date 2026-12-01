import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/quantity.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/models/activity.dart' show dateOnly;
import '../../projects/state/projects_providers.dart';
import '../data/transport_repository.dart';
import '../models/transport.dart';
import '../state/transport_providers.dart';
import 'transport_labels.dart';

/// Raise a transport, machine or tool request, or edit a draft. Save keeps a draft; Submit sends it for approval.
class TransportEditPage extends ConsumerStatefulWidget {
  const TransportEditPage({super.key, this.projectId, this.activityId, this.requestId});

  final String? projectId;
  final String? activityId;

  /// Set to edit an existing draft.
  final String? requestId;

  @override
  ConsumerState<TransportEditPage> createState() => _TransportEditPageState();
}

class _TransportEditPageState extends ConsumerState<TransportEditPage> {
  TransportKind _kind = TransportKind.transport;
  late String? _projectId = widget.projectId;
  late String? _activityId = widget.activityId;
  DateTime? _neededOn = dateOnly(DateTime.now());
  final _title = TextEditingController();
  final _details = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _qty = TextEditingController();
  final _days = TextEditingController();
  bool _busy = false;
  bool _loaded = false;
  String? _id;

  @override
  void initState() {
    super.initState();
    _id = widget.requestId;
    _loaded = widget.requestId == null;
  }

  @override
  void dispose() {
    for (final c in [_title, _details, _from, _to, _qty, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(TransportRequest r) {
    _loaded = true;
    _kind = r.kind;
    _projectId = r.projectId;
    _activityId = r.activityId;
    _neededOn = r.neededOn;
    _title.text = r.title;
    _details.text = r.details ?? '';
    _from.text = r.fromLocation ?? '';
    _to.text = r.toLocation ?? '';
    _qty.text = r.qty == null ? '' : formatQty(r.qty!, '').trim().replaceAll(',', '');
    _days.text = r.days == null ? '' : formatQty(r.days!, '').trim().replaceAll(',', '');
  }

  bool get _isTransport => _kind == TransportKind.transport;

  num? _num(TextEditingController c) => c.text.trim().isEmpty ? null : parseQty(c.text);

  bool get _valid =>
      _projectId != null &&
      _title.text.trim().isNotEmpty &&
      _neededOn != null &&
      !_neededOn!.isBefore(dateOnly(DateTime.now())) &&
      (_qty.text.trim().isEmpty || (_num(_qty) ?? 0) > 0) &&
      (_isTransport || _days.text.trim().isEmpty || (_num(_days) ?? 0) > 0);

  Map<String, dynamic> _payload() => {
        'kind': _kind.db,
        'title': _title.text.trim(),
        'details': _details.text.trim(),
        'activity_id': _activityId,
        'from_location': _isTransport ? _from.text.trim() : null,
        'to_location': _isTransport ? _to.text.trim() : null,
        'qty': _num(_qty),
        'needed_on': dbDay(_neededOn!),
        'days': _isTransport ? null : _num(_days),
      };

  Future<void> _save({required bool submit}) async {
    final repo = ref.read(transportRepositoryProvider);
    setState(() => _busy = true);
    final id = await runMaterialsAction(context, () async {
      var id = _id;
      if (id == null) {
        id = await repo.createTransportRequest(_projectId!, _payload());
        _id = id;
      } else {
        await repo.updateTransportRequest(id, _payload());
      }
      if (submit) await repo.submitTransportRequest(id);
      return id;
    }, after: () => refreshTransport(ref));
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) context.go('/transport/$id');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (!_loaded && firmId != null) {
      final existing = ref.watch(transportRequestProvider((firmId, widget.requestId!)));
      if (existing.hasValue) {
        _load(existing.value!);
      } else {
        return Scaffold(
          appBar: AppBar(title: Text(l10n.transportEditTitle)),
          body: asyncBody(context, existing, (_) => const SizedBox.shrink()),
        );
      }
    }
    final projects = firmId == null ? null : ref.watch(projectsListProvider(firmId)).value;
    final detail = _projectId == null ? null : ref.watch(projectDetailProvider(_projectId!)).value;
    final activities = [for (final ph in detail?.phases ?? const []) ...ph.topLevel];

    return Scaffold(
      appBar: AppBar(title: Text(widget.requestId == null ? l10n.transportNew : l10n.transportEditTitle)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, children: [
          for (final k in TransportKind.values)
            ChoiceChip(
              key: Key('transport.kind.${k.db}'),
              label: Text(transportKindLabel(l10n, k)),
              selected: _kind == k,
              onSelected: (_) => setState(() => _kind = k),
            ),
        ]),
        const SizedBox(height: 8),
        if (widget.projectId == null && widget.requestId == null)
          DropdownButtonFormField<String>(
            key: const Key('transport.project'),
            initialValue: _projectId,
            decoration: InputDecoration(labelText: l10n.transportProject),
            items: [for (final p in projects ?? const []) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() {
              _projectId = v;
              _activityId = null;
            }),
          ),
        TextField(
          key: const Key('transport.title'),
          controller: _title,
          decoration: InputDecoration(labelText: l10n.transportWhat),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('transport.details'),
          controller: _details,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(labelText: l10n.transportDetails),
        ),
        if (_isTransport) ...[
          TextField(
            key: const Key('transport.from'),
            controller: _from,
            decoration: InputDecoration(labelText: l10n.transportFrom),
          ),
          TextField(
            key: const Key('transport.to'),
            controller: _to,
            decoration: InputDecoration(labelText: l10n.transportTo),
          ),
        ],
        TextField(
          key: const Key('transport.qty'),
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.transportQty),
          onChanged: (_) => setState(() {}),
        ),
        if (!_isTransport)
          TextField(
            key: const Key('transport.days'),
            controller: _days,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.transportDays),
            onChanged: (_) => setState(() {}),
          ),
        DateField(
          key: const Key('transport.neededOn'),
          label: l10n.transportNeededOnLabel,
          value: _neededOn,
          firstDate: dateOnly(DateTime.now()),
          onChanged: (d) => setState(() => _neededOn = d),
        ),
        if (activities.isNotEmpty)
          DropdownButtonFormField<String?>(
            key: const Key('transport.activity'),
            initialValue: activities.any((a) => a.id == _activityId) ? _activityId : null,
            decoration: InputDecoration(labelText: l10n.transportActivity),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(l10n.transportNoActivity)),
              for (final a in activities) DropdownMenuItem<String?>(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _activityId = v),
          ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
            key: const Key('transport.save'),
            onPressed: _busy || !_valid ? null : () => _save(submit: false),
            child: Text(l10n.transportSaveDraft),
          ),
          FilledButton(
            key: const Key('transport.submit'),
            onPressed: _busy || !_valid ? null : () => _save(submit: true),
            child: Text(l10n.transportSubmit),
          ),
        ]),
      ]),
    );
  }
}
