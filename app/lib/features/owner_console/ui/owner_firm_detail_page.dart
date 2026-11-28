import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/firm_status_summary.dart';
import '../data/owner_console_repository.dart';
import '../state/owner_providers.dart';
import 'firm_status_labels.dart';

/// Trial, status, plan and data export for one firm.
class OwnerFirmDetailPage extends ConsumerStatefulWidget {
  const OwnerFirmDetailPage({super.key, required this.firmId});

  final String firmId;

  @override
  ConsumerState<OwnerFirmDetailPage> createState() => _OwnerFirmDetailPageState();
}

class _OwnerFirmDetailPageState extends ConsumerState<OwnerFirmDetailPage> {
  String? _planId;
  final _extraUsers = TextEditingController(text: '0');
  final _extraProjects = TextEditingController(text: '0');
  bool _busy = false;
  bool _planLoaded = false;

  @override
  void dispose() {
    _extraUsers.dispose();
    _extraProjects.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(ownerFirmsProvider);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmStatus(FirmStatus status) async {
    final l10n = AppLocalizations.of(context);
    final label = firmStatusLabel(l10n, status);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.ownerConfirmStatusTitle(label)),
        content: Text(l10n.ownerConfirmStatusBody),
        actions: [
          TextButton(
            key: const Key('owner.cancel'),
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(key: const Key('owner.confirm'), onPressed: () => Navigator.pop(c, true), child: Text(label)),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => ref.read(ownerConsoleRepositoryProvider).setStatus(widget.firmId, status), l10n.ownerSaved);
    }
  }

  Future<void> _export(OwnerFirm firm) async {
    final l10n = AppLocalizations.of(context);
    await _run(() async {
      final data = await ref.read(ownerConsoleRepositoryProvider).exportFirm(firm.id);
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
      final stamp = DateFormat('yyyyMMdd-HHmm').format(DateTime.now());
      final safeName = firm.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').toLowerCase();
      await FilePicker.saveFile(fileName: 'ipmapp-$safeName-$stamp.json', bytes: bytes, mimeType: 'application/json');
    }, l10n.ownerExported);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firms = ref.watch(ownerFirmsProvider);
    final plans = ref.watch(ownerPlansProvider).value ?? const <PlanOption>[];
    if (firms.hasError) return Center(child: Text(appErrorMessage(l10n, appErrorFrom(firms.error!))));
    if (!firms.hasValue) return const Center(child: CircularProgressIndicator());
    final firm = firms.value!.where((f) => f.id == widget.firmId).firstOrNull;
    if (firm == null) return Center(child: Text(l10n.errorInvalidInput));
    if (!_planLoaded) {
      _planId = firm.planId;
      _planLoaded = true;
    }
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final theme = Theme.of(context);

    Widget section(String title, List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: Text(firm.name, style: theme.textTheme.headlineSmall)),
            FirmStatusChip(firm.status),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [
            firm.ownerEmail ?? '—',
            l10n.ownerCoreUsersShort(firm.coreUsers),
            if (firm.status == FirmStatus.trial) l10n.ownerTrialEnds(date.format(firm.trialEndsAt)),
          ].join(' · '),
        ),
        const SizedBox(height: 16),
        // Paying and free-forever firms are never moved back to a trial (the server refuses too).
        if (const {FirmStatus.trial, FirmStatus.pastDue, FirmStatus.suspended}.contains(firm.status))
          section(l10n.ownerExtendTrial, [
            Wrap(
              spacing: 8,
              children: [
                for (final d in const [7, 14, 30])
                  OutlinedButton(
                    key: Key('owner.extend.$d'),
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => ref.read(ownerConsoleRepositoryProvider).extendTrial(firm.id, d),
                            l10n.ownerSaved,
                          ),
                    child: Text(l10n.ownerDays(d)),
                  ),
              ],
            ),
          ]),
        section(l10n.ownerSetStatus, [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in FirmStatus.values)
                if (s != firm.status)
                  OutlinedButton(
                    key: Key('owner.status.${s.db}'),
                    onPressed: _busy ? null : () => _confirmStatus(s),
                    child: Text(firmStatusLabel(l10n, s)),
                  ),
            ],
          ),
        ]),
        section(l10n.ownerChangePlan, [
          DropdownButtonFormField<String>(
            key: const Key('owner.plan'),
            initialValue: plans.any((p) => p.id == _planId) ? _planId : null,
            decoration: InputDecoration(labelText: l10n.ownerColPlan),
            items: [for (final p in plans) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() => _planId = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('owner.extraUsers'),
                  controller: _extraUsers,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.ownerExtraUsers),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('owner.extraProjects'),
                  controller: _extraProjects,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.ownerExtraProjects),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('owner.plan.save'),
            onPressed: _busy || _planId == null
                ? null
                : () => _run(
                    () => ref
                        .read(ownerConsoleRepositoryProvider)
                        .setPlan(
                          firm.id,
                          _planId!,
                          int.tryParse(_extraUsers.text) ?? 0,
                          int.tryParse(_extraProjects.text) ?? 0,
                        ),
                    l10n.ownerSaved,
                  ),
            child: Text(l10n.actionSave),
          ),
        ]),
        section(l10n.ownerExport, [
          Text(l10n.ownerExportBody),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('owner.export'),
            onPressed: _busy ? null : () => _export(firm),
            icon: const Icon(Icons.download_outlined),
            label: Text(l10n.ownerExport),
          ),
        ]),
      ],
    );
  }
}
