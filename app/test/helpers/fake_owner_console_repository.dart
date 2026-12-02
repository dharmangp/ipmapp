import 'package:ipmapp/features/firm/models/firm_status_summary.dart';
import 'package:ipmapp/features/owner_console/data/owner_console_repository.dart';

OwnerFirm ownerFirm(String id, String name, FirmStatus status) => OwnerFirm(
      id: id,
      name: name,
      status: status,
      planId: 'starter',
      coreUsers: 1,
      activeProjects: 2,
      membersTotal: 2,
      storageBytes: 5 * 1024 * 1024,
      ownerEmail: '$id@x.in',
      createdAt: DateTime(2026, 12, 1),
      trialEndsAt: DateTime(2026, 12, 15),
    );

class FakeOwnerConsoleRepository implements OwnerConsoleRepository {
  FakeOwnerConsoleRepository({List<OwnerFirm>? firms})
      : firms = firms ??
            [
              ownerFirm('f1', 'Mehta Interiors', FirmStatus.trial),
              ownerFirm('f2', 'O21 Design Studio', FirmStatus.freeForever),
              ownerFirm('f3', 'Kapoor Fitouts', FirmStatus.active),
            ];

  List<OwnerFirm> firms;
  Map<String, Object?> settings = {'seller_legal_name': null, 'seller_gstin': null, 'seller_state_code': null};
  final calls = <String, List<Object?>>{};

  void _record(String name, List<Object?> args) => calls.putIfAbsent(name, () => []).add(args);

  @override
  Future<List<OwnerFirm>> listFirms() async => firms;

  @override
  Future<List<PlanOption>> listPlans() async =>
      const [PlanOption(id: 'starter', name: 'Starter', aiMonthlyLimit: 100), PlanOption(id: 'growth', name: 'Growth', aiMonthlyLimit: 300)];

  @override
  Future<void> setPlanAiLimit(String planId, int limit) async => _record('setPlanAiLimit', [planId, limit]);

  @override
  Future<void> setStatus(String firmId, FirmStatus status) async => _record('setStatus', [firmId, status]);

  @override
  Future<void> extendTrial(String firmId, int days) async => _record('extendTrial', [firmId, days]);

  @override
  Future<void> setPlan(String firmId, String planId, int extraCoreUsers, int extraProjects) async =>
      _record('setPlan', [firmId, planId, extraCoreUsers, extraProjects]);

  @override
  Future<Map<String, dynamic>> exportFirm(String firmId) async {
    _record('exportFirm', [firmId]);
    return {'firm': {'id': firmId}};
  }

  @override
  Future<Map<String, Object?>> getSettings() async => settings;

  @override
  Future<void> setSetting(String key, Object? value) async => _record('setSetting', [key, value]);
}

extension OwnerFirmAi on OwnerFirm {
  OwnerFirm copyWithAi(int used) => OwnerFirm(
        id: id, name: name, status: status, planId: planId, coreUsers: coreUsers, activeProjects: activeProjects,
        membersTotal: membersTotal, storageBytes: storageBytes, ownerEmail: ownerEmail, createdAt: createdAt,
        trialEndsAt: trialEndsAt, aiUsedMonth: used);
}
