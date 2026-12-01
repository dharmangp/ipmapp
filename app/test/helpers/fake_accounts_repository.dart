import 'dart:typed_data';

import 'package:ipmapp/features/accounts/data/accounts_repository.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method.
class FakeAccountsRepository implements AccountsRepository {
  final calls = <String, List<List<Object?>>>{};
  final results = <String, Object Function()>{};
  final failNext = <String, Object>{};
  final order = <String>[];

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  void _record(String name, List<Object?> args) {
    order.add(name);
    calls.putIfAbsent(name, () => []).add(args);
  }

  @override
  Future<String> uploadExpensePhoto(String firmId, String expenseId, int index, Uint8List bytes) async {
    _record('uploadExpensePhoto', [firmId, expenseId, index]);
    return expensePhotoPath(firmId, expenseId, index);
  }

  @override
  Future<String> uploadBillPhoto(String firmId, String billId, int index, Uint8List bytes) async {
    _record('uploadBillPhoto', [firmId, billId, index]);
    return billPhotoPath(firmId, billId, index);
  }

  @override
  Future<String> uploadLogo(String firmId, Uint8List bytes) async {
    _record('uploadLogo', [firmId]);
    return '$firmId/logo.png';
  }

  @override
  String logoUrl(String path) => 'https://example.test/$path';

  @override
  Future<Uint8List?> downloadLogo(String? path) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString().replaceAll('Symbol("', '').replaceAll('")', '');
    _record(name, [...invocation.positionalArguments, ...invocation.namedArguments.values]);
    final error = failNext.remove(name);
    if (error != null) return Future<Never>.error(error);
    final result = results[name];
    return result != null ? result() : Future<void>.value();
  }
}
