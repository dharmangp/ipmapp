import 'dart:typed_data';

import 'package:ipmapp/features/approvals/data/approvals_repository.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method.
class FakeApprovalsRepository implements ApprovalsRepository {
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

  var _files = 0;

  @override
  Future<String> uploadOptionFile(String firmId, String projectId, String itemId, String name, Uint8List bytes, String? mime) async {
    _record('uploadOptionFile', [firmId, projectId, itemId, name]);
    return approvalFilePath(firmId, projectId, itemId, name, 'f${_files++}');
  }

  @override
  Future<String> fileUrl(String path) async => 'https://example.test/$path';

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
