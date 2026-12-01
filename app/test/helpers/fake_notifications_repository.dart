import 'dart:async';

import 'package:ipmapp/features/notifications/data/notifications_repository.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method. Push counts into [unread]
/// to drive [unreadStream].
class FakeNotificationsRepository implements NotificationsRepository {
  final calls = <String, List<List<Object?>>>{};
  final results = <String, Object Function()>{};
  final failNext = <String, Object>{};
  final order = <String>[];
  final unread = StreamController<int>.broadcast(sync: true);
  int? _last;

  FakeNotificationsRepository() {
    unread.stream.listen((n) => _last = n);
  }

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  void _record(String name, List<Object?> args) {
    order.add(name);
    calls.putIfAbsent(name, () => []).add(args);
  }

  @override
  Stream<int> unreadStream(String firmId) async* {
    _record('unreadStream', [firmId]);
    if (_last != null) yield _last!;
    yield* unread.stream;
  }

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
