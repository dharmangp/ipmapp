import 'dart:typed_data';

import 'package:ipmapp/features/labour/data/labour_repository.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method.
class FakeLabourRepository implements LabourRepository {
  final calls = <String, List<List<Object?>>>{};
  final results = <String, Object Function()>{};
  final failNext = <String, Object>{};

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  /// Awaited before each upload, so a test can hold a flush mid-way.
  Future<void> Function()? beforeUpload;

  @override
  Future<String> uploadPunchPhoto(String firmId, String punchId, int index, Uint8List bytes) async {
    await beforeUpload?.call();
    calls.putIfAbsent('uploadPunchPhoto', () => []).add([firmId, punchId, index]);
    return '$firmId/attendance/$punchId/$index.jpg';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString().replaceAll('Symbol("', '').replaceAll('")', '');
    calls.putIfAbsent(name, () => []).add([...invocation.positionalArguments, ...invocation.namedArguments.values]);
    final error = failNext.remove(name);
    if (error != null) return Future<Never>.error(error);
    final result = results[name];
    return result != null ? result() : Future<void>.value();
  }
}
