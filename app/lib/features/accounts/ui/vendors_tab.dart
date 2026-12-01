import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'vendor_sheet.dart';

/// Vendor ageing (outstanding by days past due) and the vendor master.
class VendorsTab extends ConsumerWidget {
  const VendorsTab({super.key});

  Future<void> _open(BuildContext context, String firmId, String? vendorId) => showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => VendorSheet(firmId: firmId, vendorId: vendorId),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    String amt(int p) => p == 0 ? '' : formatInr(p);

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: [
      Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          key: const Key('vendors.add'),
          onPressed: () => _open(context, firmId, null),
          icon: const Icon(Icons.add),
          label: Text(l10n.vendorsAdd),
        ),
      ),
      asyncBody(context, ref.watch(vendorAgeingProvider(firmId)), (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(l10n.vendorsEmpty));
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            columns: [
              DataColumn(label: Text(l10n.vendorName)),
              DataColumn(label: Text(l10n.ageNotDue), numeric: true),
              DataColumn(label: Text(l10n.age1to30), numeric: true),
              DataColumn(label: Text(l10n.age31to60), numeric: true),
              DataColumn(label: Text(l10n.age61to90), numeric: true),
              DataColumn(label: Text(l10n.age90plus), numeric: true),
              DataColumn(label: Text(l10n.ageAdvance), numeric: true),
              DataColumn(label: Text(l10n.ageOutstanding), numeric: true),
            ],
            rows: [
              for (final a in rows)
                DataRow(
                  key: ValueKey('ageing.${a.vendorId}'),
                  onSelectChanged: (_) => _open(context, firmId, a.vendorId),
                  cells: [
                    DataCell(Text(a.vendorName)),
                    DataCell(Text(amt(a.notDue))),
                    DataCell(Text(amt(a.d1to30))),
                    DataCell(Text(amt(a.d31to60))),
                    DataCell(Text(amt(a.d61to90))),
                    DataCell(Text(amt(a.d90plus))),
                    DataCell(Text(amt(a.advancePaise))),
                    DataCell(Text(formatInr(a.outstandingPaise))),
                  ],
                ),
            ],
          ),
        );
      }),
      const SizedBox(height: 16),
      asyncBody(context, ref.watch(vendorsProvider(firmId)), (vendors) => Column(children: [
            for (final VendorRow v in vendors)
              ListTile(
                key: Key('vendor.row.${v.id}'),
                title: Text(v.name),
                subtitle: Text([
                  if (v.gstin != null) v.gstin!,
                  '${l10n.vendorCredit}: ${v.creditDays}',
                  if (v.rating != null) '★' * v.rating!,
                ].join(' · ')),
                trailing: v.outstandingPaise == null || v.outstandingPaise == 0 ? null : Text(formatInr(v.outstandingPaise!)),
                onTap: () => _open(context, firmId, v.id),
              ),
          ])),
    ]);
  }
}
