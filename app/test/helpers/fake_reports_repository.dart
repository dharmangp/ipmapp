import 'package:ipmapp/features/reports/data/reports_repository.dart';

/// Records every call. Return values come from [results] (a closure per method name, so the `Future` has the right
/// type); methods returning `Future<void>` need none. [failNext] throws once for a method.
class FakeReportsRepository implements ReportsRepository {
  final calls = <String, List<List<Object?>>>{};
  final results = <String, Object Function()>{};
  final failNext = <String, Object>{};
  final order = <String>[];

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString().replaceAll('Symbol("', '').replaceAll('")', '');
    order.add(name);
    calls.putIfAbsent(name, () => []).add([...invocation.positionalArguments, ...invocation.namedArguments.values]);
    final error = failNext.remove(name);
    if (error != null) return Future<Never>.error(error);
    final result = results[name];
    return result != null ? result() : Future<void>.value();
  }
}
