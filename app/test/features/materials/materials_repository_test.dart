import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('catalogue, vendors and stores are requested A to Z', () async {
    final urls = <Uri>[];
    final client = SupabaseClient('http://localhost:54321', 'test-key',
        httpClient: MockClient((r) async {
          urls.add(r.url);
          return http.Response('[]', 200, headers: {'content-type': 'application/json'}, request: r);
        }));
    final repo = SupabaseMaterialsRepository(client);
    await repo.listCatalog('f1');
    await repo.listVendors('f1');
    await repo.listStores('f1');
    expect(urls, hasLength(3));
    for (final u in urls) {
      expect(u.queryParameters['order'], startsWith('name.asc'), reason: '$u');
    }
  });
}
