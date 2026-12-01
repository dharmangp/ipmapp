import 'dart:typed_data';

import 'package:ipmapp/features/transport/data/transport_repository.dart';
import 'package:ipmapp/features/transport/models/transport.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method.
class FakeTransportRepository implements TransportRepository {
  final calls = <String, List<List<Object?>>>{};
  final results = <String, Object Function()>{};
  final failNext = <String, Object>{};
  final order = <String>[];
  var _photos = 0;

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  void _record(String name, List<Object?> args) {
    order.add(name);
    calls.putIfAbsent(name, () => []).add(args);
  }

  @override
  Future<String> uploadTransportPhoto(String firmId, String requestId, Uint8List bytes) async {
    _record('uploadTransportPhoto', [firmId, requestId]);
    return transportPhotoPath(firmId, requestId, 'p${_photos++}');
  }

  /// Picks the id out of `results['listTransportRequests']`, as the real repository does.
  @override
  Future<TransportRequest> getTransportRequest(String firmId, String id) async {
    _record('getTransportRequest', [firmId, id]);
    final all = await (results['listTransportRequests']!() as Future<List<TransportRequest>>);
    return all.firstWhere((r) => r.id == id);
  }

  @override
  Future<String> photoUrl(String path) async => 'https://example.test/$path';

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
