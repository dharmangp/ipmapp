import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../firm/state/session_controller.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/labour_repository.dart';
import '../logic/labour_pdf.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';
import 'labour_labels.dart';

String _rupees(int? p) => p == null ? '' : (p % 100 == 0 ? '${p ~/ 100}' : (p / 100).toStringAsFixed(2));

/// Workers and contractors: profiles with pay, balances, payments, settlements.
class PeopleTab extends ConsumerStatefulWidget {
  const PeopleTab({super.key});

  @override
  ConsumerState<PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends ConsumerState<PeopleTab> {
  String _query = '';

  Future<void> _edit(String firmId, {Person? person, bool contractor = false}) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => contractor || person is Contractor
          ? ContractorSheet(firmId: firmId, contractor: person as Contractor?)
          : WorkerSheet(firmId: firmId, worker: person as Worker?),
    );
    if (ok == true) refreshLabour(ref);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canManage = ref.watch(myPermissionProvider('labour.manage')).value ?? false;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 280,
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.peopleSearch),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        if (canManage) ...[
          FilledButton.icon(
            key: const Key('people.addWorker'),
            onPressed: () => _edit(firmId),
            icon: const Icon(Icons.person_add_alt),
            label: Text(l10n.peopleAddWorker),
          ),
          OutlinedButton.icon(
            key: const Key('people.addContractor'),
            onPressed: () => _edit(firmId, contractor: true),
            icon: const Icon(Icons.engineering_outlined),
            label: Text(l10n.peopleAddContractor),
          ),
        ],
      ]),
      const SizedBox(height: 8),
      asyncBody(context, ref.watch(peopleProvider(firmId)), (people) {
        final shown = [
          for (final p in people)
            if (_query.isEmpty || p.name.toLowerCase().contains(_query) || (p.trade ?? '').toLowerCase().contains(_query)) p,
        ];
        if (shown.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.peopleEmpty));
        return Column(children: [
          for (final p in shown)
            Card(
              child: ListTile(
                key: Key('person.${p.id}'),
                leading: Icon(p is Contractor ? Icons.engineering_outlined : Icons.person_outline),
                title: Text(p.name),
                subtitle: Text([
                  if (p is Contractor) l10n.planContractor,
                  if (p.trade != null) p.trade!,
                  if (p is Worker && p.contractorName != null) p.contractorName!,
                  if (p is Worker && p.canViewPay)
                    p.payType == PayType.monthly
                        ? l10n.peopleMonthly(formatInr(p.monthlySalaryPaise ?? 0))
                        : l10n.peopleDaily(formatInr(p.dailyWagePaise ?? 0)),
                  if (!p.active) l10n.storeInactive,
                ].join(' · ')),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => _PersonSheet(firmId: firmId, person: p, onEdit: () => _edit(firmId, person: p)),
                ),
              ),
            ),
        ]);
      }, onRetry: () => ref.invalidate(peopleProvider(firmId))),
    ]);
  }
}

class _PersonSheet extends ConsumerWidget {
  const _PersonSheet({required this.firmId, required this.person, required this.onEdit});

  final String firmId;
  final Person person;
  final VoidCallback onEdit;

  String? get _worker => person is Worker ? person.id : null;
  String? get _contractor => person is Contractor ? person.id : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canPay = ref.watch(myPermissionProvider('payroll.manage')).value ?? false;
    final canManage = ref.watch(myPermissionProvider('labour.manage')).value ?? false;
    final balance = ref.watch(balanceProvider((_worker, _contractor)));
    final firmName = ref.watch(sessionControllerProvider).activeFirm?.name ?? '';
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(person.name, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        asyncBody(context, balance, (b) => Wrap(spacing: 16, runSpacing: 8, children: [
              Text('${l10n.myEarned}: ${formatInr(b.earned)}'),
              Text('${l10n.myPaid}: ${formatInr(b.paid)}'),
              Text('${l10n.myInProcess}: ${formatInr(b.inProcess)}'),
              if (b.advance > 0) Text('${l10n.myAdvance}: ${formatInr(b.advance)}'),
            ])),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
            key: const Key('person.report'),
            onPressed: () => runMaterialsAction(context, () async {
              final month = DateTime(DateTime.now().year, DateTime.now().month);
              final days = await ref.read(labourRepositoryProvider).personDays(_worker, _contractor, month);
              final bytes = await monthlyLabourReportPdf(l10n, firmName, month, days, person.name);
              return ref.read(pickersProvider).saveFile('Attendance ${person.name}.pdf', bytes, 'application/pdf');
            }),
            child: Text(l10n.peopleReportPdf),
          ),
          if (canManage)
            OutlinedButton(
              key: const Key('person.edit'),
              onPressed: () {
                Navigator.pop(context);
                onEdit();
              },
              child: Text(l10n.requestEdit),
            ),
          if (canPay) ...[
            FilledButton(
              key: const Key('person.pay'),
              onPressed: () => showDialog<void>(
                  context: context, builder: (_) => _PayDialog(firmId: firmId, workerId: _worker, contractorId: _contractor)),
              child: Text(l10n.peoplePay),
            ),
            OutlinedButton(
              key: const Key('person.ledger'),
              onPressed: () => runMaterialsAction(context, () async {
                final payments = [
                  for (final p in await ref.read(labourRepositoryProvider).listPayments(firmId, 'all'))
                    if (p.workerId == person.id || p.contractorId == person.id) p,
                ];
                final b = await ref.read(balanceProvider((_worker, _contractor)).future);
                final bytes = await ledgerPdf(l10n, person.name, payments, b.earned);
                return ref.read(pickersProvider).saveFile('Ledger ${person.name}.pdf', bytes, 'application/pdf');
              }),
              child: Text(l10n.peopleLedgerPdf),
            ),
            OutlinedButton(
              key: const Key('person.settle'),
              onPressed: () => showDialog<void>(
                  context: context, builder: (_) => _SettleDialog(workerId: _worker, contractorId: _contractor)),
              child: Text(l10n.peopleSettle),
            ),
          ],
        ]),
      ]),
    );
  }
}

class _PayDialog extends ConsumerStatefulWidget {
  const _PayDialog({required this.firmId, this.workerId, this.contractorId});

  final String firmId;
  final String? workerId;
  final String? contractorId;

  @override
  ConsumerState<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends ConsumerState<_PayDialog> {
  PaymentKind _kind = PaymentKind.wage;
  PayMode _mode = PayMode.cash;
  final _amount = TextEditingController();
  final _ref = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final paise = rupeesToPaise(_amount.text);
    return AlertDialog(
      title: Text(l10n.peoplePay),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.workerId != null)
            Wrap(spacing: 8, children: [
              for (final k in const [PaymentKind.wage, PaymentKind.advance])
                ChoiceChip(
                  key: Key('pay.kind.${k.db}'),
                  label: Text(k == PaymentKind.wage ? l10n.payKindWage : l10n.payKindAdvance),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ]),
          TextField(
            key: const Key('pay.amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.payAmount, prefixText: '₹ '),
            onChanged: (_) => setState(() {}),
          ),
          Wrap(spacing: 8, children: [
            for (final m in PayMode.values)
              ChoiceChip(label: Text(payModeLabel(l10n, m)), selected: _mode == m, onSelected: (_) => setState(() => _mode = m)),
          ]),
          TextField(controller: _ref, decoration: InputDecoration(labelText: l10n.payReference)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('pay.save'),
          onPressed: paise == null || paise <= 0
              ? null
              : () async {
                  final navigator = Navigator.of(context);
                  final id = await runMaterialsAction(
                      context,
                      () => ref.read(labourRepositoryProvider).recordPayment(widget.firmId, {
                            'party': widget.workerId != null ? 'worker' : 'contractor',
                            'worker_id': widget.workerId,
                            'contractor_id': widget.contractorId,
                            'kind': widget.workerId != null ? _kind.db : 'wage',
                            'amount_paise': paise,
                            'paid_on': dbDay(DateTime.now()),
                            'mode': _mode.db,
                            'reference': _ref.text.trim(),
                          }),
                      after: () => refreshLabour(ref));
                  if (id != null) navigator.pop();
                },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

class _SettleDialog extends ConsumerStatefulWidget {
  const _SettleDialog({this.workerId, this.contractorId});

  final String? workerId;
  final String? contractorId;

  @override
  ConsumerState<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends ConsumerState<_SettleDialog> {
  DateTime _upTo = DateUtils.dateOnly(DateTime.now());
  bool _writeOff = false;
  final _reason = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = !_writeOff || _reason.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(l10n.peopleSettle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          title: Text(l10n.settleUpTo),
          subtitle: Text(dbDay(_upTo)),
          trailing: const Icon(Icons.calendar_today),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: _upTo, firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (d != null) setState(() => _upTo = d);
          },
        ),
        SwitchListTile(value: _writeOff, title: Text(l10n.settleWriteOff), onChanged: (v) => setState(() => _writeOff = v)),
        if (_writeOff)
          TextField(controller: _reason, decoration: InputDecoration(labelText: l10n.stockReason), onChanged: (_) => setState(() {})),
        Text(l10n.settleHelp, style: Theme.of(context).textTheme.bodySmall),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          onPressed: ok
              ? () async {
                  final navigator = Navigator.of(context);
                  final id = await runMaterialsAction(
                      context,
                      () => ref.read(labourRepositoryProvider).settleParty(
                          widget.workerId, widget.contractorId, _upTo, _writeOff, _writeOff ? _reason.text.trim() : null),
                      after: () => refreshLabour(ref));
                  if (id != null) navigator.pop();
                }
              : null,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Add or edit a worker and their pay profile. Pops true when saved.
class WorkerSheet extends ConsumerStatefulWidget {
  const WorkerSheet({super.key, required this.firmId, this.worker});

  final String firmId;
  final Worker? worker;

  @override
  ConsumerState<WorkerSheet> createState() => _WorkerSheetState();
}

class _WorkerSheetState extends ConsumerState<WorkerSheet> {
  Worker? get w => widget.worker;
  late final _name = TextEditingController(text: w?.name ?? '');
  late final _phone = TextEditingController(text: w?.phone ?? '');
  late final _trade = TextEditingController(text: w?.trade ?? '');
  late PayType _pay = w?.payType ?? PayType.daily;
  late final _wage = TextEditingController(
      text: _rupees(w == null ? null : (w!.payType == PayType.monthly ? w!.monthlySalaryPaise : w!.dailyWagePaise)));
  late final _ot = TextEditingController(text: _rupees(w?.otRatePaise));
  late final _allow = TextEditingController(text: _rupees(w?.allowancesPaise));
  late final _deduct = TextEditingController(text: _rupees(w?.deductionsPaise));
  late final _maxAdv = TextEditingController(text: _rupees(w?.maxAdvancePaise));
  late final Set<int> _off = {...?w?.weeklyOff, if (w == null) 0};
  late String? _userId = w?.userId;

  int? _opt(TextEditingController c) => c.text.trim().isEmpty ? 0 : rupeesToPaise(c.text);

  bool get _valid =>
      _name.text.trim().length >= 2 &&
      rupeesToPaise(_wage.text) != null &&
      [_ot, _allow, _deduct, _maxAdv].every((c) => _opt(c) != null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final members = ref.watch(membersProvider(widget.firmId)).value ?? const [];
    Widget money(TextEditingController c, String label, String key) => TextField(
          key: Key(key),
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, prefixText: '₹ '),
          onChanged: (_) => setState(() {}),
        );
    const weekdays = [0, 1, 2, 3, 4, 5, 6];
    final dayNames = [l10n.wdSun, l10n.wdMon, l10n.wdTue, l10n.wdWed, l10n.wdThu, l10n.wdFri, l10n.wdSat];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(w == null ? l10n.peopleAddWorker : l10n.peopleEditWorker, style: Theme.of(context).textTheme.titleLarge),
          TextField(key: const Key('worker.name'), controller: _name, decoration: InputDecoration(labelText: l10n.itemName),
              onChanged: (_) => setState(() {})),
          TextField(controller: _phone, decoration: InputDecoration(labelText: l10n.vendorPhone)),
          TextField(controller: _trade, decoration: InputDecoration(labelText: l10n.peopleTrade)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final p in PayType.values)
              ChoiceChip(
                key: Key('worker.pay.${p.db}'),
                label: Text(p == PayType.daily ? l10n.peopleDailyWage : l10n.peopleMonthlySalary),
                selected: _pay == p,
                onSelected: (_) => setState(() => _pay = p),
              ),
          ]),
          money(_wage, _pay == PayType.daily ? l10n.peopleDailyWage : l10n.peopleMonthlySalary, 'worker.wage'),
          money(_ot, l10n.peopleOtRate, 'worker.ot'),
          money(_allow, l10n.peopleAllowances, 'worker.allowances'),
          money(_deduct, l10n.peopleDeductions, 'worker.deductions'),
          money(_maxAdv, l10n.peopleMaxAdvance, 'worker.maxAdvance'),
          const SizedBox(height: 8),
          Text(l10n.peopleWeeklyOff, style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 4, children: [
            for (final d in weekdays)
              FilterChip(
                label: Text(dayNames[d]),
                selected: _off.contains(d),
                onSelected: (v) => setState(() => v ? _off.add(d) : _off.remove(d)),
              ),
          ]),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: members.any((m) => m.userId == _userId) ? _userId : null,
            decoration: InputDecoration(labelText: l10n.peopleLogin),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.peopleNoLogin)),
              for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
            ],
            onChanged: (v) => setState(() => _userId = v),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('worker.save'),
            onPressed: _valid
                ? () async {
                    final navigator = Navigator.of(context);
                    final wage = rupeesToPaise(_wage.text);
                    final id = await runMaterialsAction(
                        context,
                        () => ref.read(labourRepositoryProvider).upsertWorker(widget.firmId, {
                              if (w != null) 'id': w!.id,
                              'name': _name.text.trim(),
                              'phone': _phone.text.trim(),
                              'trade': _trade.text.trim(),
                              'pay_type': _pay.db,
                              'daily_wage_paise': _pay == PayType.daily ? wage : null,
                              'monthly_salary_paise': _pay == PayType.monthly ? wage : null,
                              'ot_rate_paise': _opt(_ot),
                              'allowances_paise': _opt(_allow),
                              'deductions_paise': _opt(_deduct),
                              'max_advance_paise': _opt(_maxAdv),
                              'weekly_off': _off.toList()..sort(),
                              'user_id': _userId,
                              'contractor_id': w?.contractorId,
                            }));
                    if (id != null) navigator.pop(true);
                  }
                : null,
            child: Text(l10n.actionSave),
          ),
        ]),
      ),
    );
  }
}

/// Add or edit a contractor. Pops true when saved.
class ContractorSheet extends ConsumerStatefulWidget {
  const ContractorSheet({super.key, required this.firmId, this.contractor});

  final String firmId;
  final Contractor? contractor;

  @override
  ConsumerState<ContractorSheet> createState() => _ContractorSheetState();
}

class _ContractorSheetState extends ConsumerState<ContractorSheet> {
  late final _name = TextEditingController(text: widget.contractor?.name ?? '');
  late final _phone = TextEditingController(text: widget.contractor?.phone ?? '');
  late final _trade = TextEditingController(text: widget.contractor?.trade ?? '');
  late String? _userId = widget.contractor?.userId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final members = ref.watch(membersProvider(widget.firmId)).value ?? const [];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.peopleAddContractor, style: Theme.of(context).textTheme.titleLarge),
        TextField(controller: _name, decoration: InputDecoration(labelText: l10n.itemName), onChanged: (_) => setState(() {})),
        TextField(controller: _phone, decoration: InputDecoration(labelText: l10n.vendorPhone)),
        TextField(controller: _trade, decoration: InputDecoration(labelText: l10n.peopleTrade)),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: members.any((m) => m.userId == _userId) ? _userId : null,
          decoration: InputDecoration(labelText: l10n.peopleLogin),
          items: [
            DropdownMenuItem(value: null, child: Text(l10n.peopleNoLogin)),
            for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
          ],
          onChanged: (v) => setState(() => _userId = v),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _name.text.trim().length >= 2
              ? () async {
                  final navigator = Navigator.of(context);
                  final id = await runMaterialsAction(
                      context,
                      () => ref.read(labourRepositoryProvider).upsertContractor(widget.firmId, {
                            if (widget.contractor != null) 'id': widget.contractor!.id,
                            'name': _name.text.trim(),
                            'phone': _phone.text.trim(),
                            'trade': _trade.text.trim(),
                            'user_id': _userId,
                          }));
                  if (id != null) navigator.pop(true);
                }
              : null,
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}
