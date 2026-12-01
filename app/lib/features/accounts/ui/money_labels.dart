import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../models/accounts.dart';

export '../../labour/ui/labour_labels.dart' show payModeLabel, paymentStatusLabel;

String expenseStatusLabel(AppLocalizations l10n, ExpenseStatus s) => switch (s) {
      ExpenseStatus.submitted => l10n.expStatusSubmitted,
      ExpenseStatus.approved => l10n.expStatusApproved,
      ExpenseStatus.rejected => l10n.expStatusRejected,
    };

String shortDate(BuildContext context, DateTime d) =>
    DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag()).format(d);

/// A small red chip for flags such as "Over budget".
Widget flagChip(BuildContext context, String text, {Key? key}) => Container(
      key: key,
      margin: const EdgeInsets.only(right: 6, top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onErrorContainer)),
    );

/// Asks for a reason; null when cancelled. The confirm button waits for some text.
Future<String?> askReason(BuildContext context, {required String title, required String confirm}) {
  final l10n = AppLocalizations.of(context);
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('reject.reason'),
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.requestRejectReason),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(
            key: const Key('reject.confirm'),
            onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(ctx, c.text.trim()),
            child: Text(confirm),
          ),
        ],
      ),
    ),
  );
}

/// Spreads up to [availablePaise] over [rows] (each at most its own max, pre-filled in order).
/// Returns {id: paise} for rows with an amount, or null when cancelled.
Future<Map<String, int>?> showApplyDialog(BuildContext context,
    {required String title, required int availablePaise, required List<({String id, String label, int maxPaise})> rows}) {
  var left = availablePaise;
  final ctl = <String, TextEditingController>{};
  for (final r in rows) {
    final v = left < r.maxPaise ? left : r.maxPaise;
    left -= v;
    ctl[r.id] = TextEditingController(text: v <= 0 ? '' : (v % 100 == 0 ? '${v ~/ 100}' : (v / 100).toStringAsFixed(2)));
  }
  return showDialog<Map<String, int>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final l10n = AppLocalizations.of(ctx);
      final out = <String, int>{};
      var ok = true;
      for (final r in rows) {
        final text = ctl[r.id]!.text.trim();
        if (text.isEmpty) continue;
        final v = rupeesToPaise(text);
        if (v == null || v > r.maxPaise) {
          ok = false;
        } else if (v > 0) {
          out[r.id] = v;
        }
      }
      final sum = out.values.fold(0, (s, v) => s + v);
      ok = ok && out.isNotEmpty && sum <= availablePaise;
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l10n.applyLeft(formatInr(availablePaise))),
            for (final r in rows)
              TextField(
                key: Key('apply.${r.id}'),
                controller: ctl[r.id],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${r.label} · ${formatInr(r.maxPaise)}'),
                onChanged: (_) => setState(() {}),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(key: const Key('apply.save'), onPressed: ok ? () => Navigator.pop(ctx, out) : null, child: Text(l10n.actionSave)),
        ],
      );
    }),
  );
}

/// Picks a date between [first] and [last], starting at [initial].
Future<DateTime?> pickDate(BuildContext context, DateTime initial, {DateTime? first, DateTime? last}) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first ?? DateTime(2020),
      lastDate: last ?? DateTime.now().add(const Duration(days: 365)),
    );
