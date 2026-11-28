import 'package:ipmapp/features/firm/data/firm_repository.dart';
import 'package:ipmapp/features/firm/models/firm.dart';
import 'package:ipmapp/features/firm/models/firm_status_summary.dart';
import 'package:ipmapp/features/firm/state/active_firm_store.dart';

class FakeFirmRepository implements FirmRepository {
  FakeFirmRepository({this.firms = const [], this.platformAdmin = false});

  List<FirmSummary> firms;
  bool platformAdmin;
  Object? failMyFirms;
  final log = <String>[];

  @override
  Future<int> acceptPendingInvitations() async {
    log.add('accept');
    return 0;
  }

  @override
  Future<String?> bootstrapFromSignup() async {
    log.add('bootstrap');
    return null;
  }

  @override
  Future<List<FirmSummary>> myFirms() async {
    log.add('myFirms');
    final f = failMyFirms;
    if (f != null) throw f;
    return firms;
  }

  @override
  Future<bool> isPlatformAdmin() async {
    log.add('isPlatformAdmin');
    return platformAdmin;
  }

  @override
  Future<String> createFirm(String name, String? gstin) async {
    log.add('createFirm:$name');
    return 'new-firm';
  }

  @override
  Future<FirmStatusSummary> statusSummary(String firmId) => throw UnimplementedError();
}

class FakeActiveFirmStore implements ActiveFirmStore {
  FakeActiveFirmStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? id) async => value = id;
}
