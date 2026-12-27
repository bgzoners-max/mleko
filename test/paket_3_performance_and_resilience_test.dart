import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mleko/models/category.dart';
import 'package:mleko/providers/categories_provider.dart';
import 'package:mleko/services/catalog/mixins/product_stats_mixin.dart';
import 'package:mleko/services/services.dart';

class _MockHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest req, String body) handler;
  _MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request is http.Request ? request.body : '';
    final res = await handler(request, body);
    return http.StreamedResponse(
      Stream.value(utf8.encode(res.body)),
      res.statusCode,
      request: request,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        ...res.headers,
      },
    );
  }
}

class _TestStatsService with ProductStatsMixin {
  @override
  final SupabaseClient client;
  _TestStatsService(this.client);
}

class _FakeOrdersService extends Fake implements OrdersService {}

class _FakeSupabaseService extends Fake implements SupabaseService {}

class _CountingQueueService extends OrderQueueService {
  int getPendingCalls = 0;

  @override
  Future<List<PendingOrder>> getPendingOrders({
    bool onlyUnsynced = true,
    String? buyerId,
  }) async {
    getPendingCalls++;
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Paket 3: Offline Recovery & Sync Deadlock Fix', () {
    test('ConnectivityService automatically recovers after transient network failure',
        () async {
      var probeCount = 0;
      final service = ConnectivityService(
        initialOnline: true,
        recoveryBackoff: const [
          Duration(milliseconds: 25),
          Duration(milliseconds: 40),
        ],
        reachabilityChecker: () async {
          probeCount++;
          // Prvi probe pada, drugi prolazi
          return probeCount >= 2;
        },
      )..reportNetworkFailure(const SocketException('Temporary timeout'));
      expect(service.isOffline, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 140));

      expect(probeCount, greaterThanOrEqualTo(2));
      expect(service.isOnline, isTrue);

      service.dispose();
    });

    test('SyncManager.syncPendingOrders(forceReachabilityCheck: true) unblocks offline state',
        () async {
      var reachable = false;
      final connectivity = ConnectivityService(
        initialOnline: false,
        enableOfflineRecoveryProbe: false,
        reachabilityChecker: () async => reachable,
      );
      final queue = _CountingQueueService();
      final manager = SyncManager(
        queueService: queue,
        ordersService: _FakeOrdersService(),
        connectivity: connectivity,
      );

      // Dok je mreža zaista nedostupna, forceReachabilityCheck ne uspeva
      await manager.syncPendingOrders(forceReachabilityCheck: true);
      expect(connectivity.isOffline, isTrue);

      // Kada mreža postane dostupna, forceReachabilityCheck vraća ONLINE i pokreće sync
      reachable = true;
      final callsBefore = queue.getPendingCalls;
      await manager.syncPendingOrders(forceReachabilityCheck: true);
      expect(connectivity.isOnline, isTrue);
      expect(queue.getPendingCalls, greaterThan(callsBefore));

      manager.dispose();
      connectivity.dispose();
    });
  });

  group('Paket 3: ProductStatsMixin.getCategoryCounts RPC', () {
    test('uses single get_product_category_counts RPC call and maps zero counts',
        () async {
      var httpCalls = 0;
      String? capturedPath;
      Map<String, dynamic>? capturedBody;

      final supabase = SupabaseClient(
        'https://fake.supabase.co',
        'fake-key',
        httpClient: _MockHttpClient((req, body) async {
          httpCalls++;
          capturedPath = req.url.path;
          capturedBody = jsonDecode(body) as Map<String, dynamic>;
          return http.Response.bytes(
            utf8.encode(jsonEncode([
              {'category': 'Sir i kačkavalj', 'product_count': 7},
              {'category': 'Med', 'product_count': 3},
            ])),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final stats = _TestStatsService(supabase);
      final counts = await stats.getCategoryCounts(
        categoryNames: const ['Sir i kačkavalj', 'Med', 'Rakija'],
        region: 'Valjevo',
        availableNow: true,
        searchQuery: 'domaci',
      );

      expect(httpCalls, equals(1));
      expect(capturedPath, contains('/rest/v1/rpc/get_product_category_counts'));
      expect(capturedBody?['p_region'], equals('Valjevo'));
      expect(capturedBody?['p_available_now'], isTrue);
      expect(capturedBody?['p_query'], equals('domaci'));
      expect(counts, equals({'Sir i kačkavalj': 7, 'Med': 3, 'Rakija': 0}));
    });
  });

  group('Paket 3: ChatTypingHandler In-Memory Expiry (0 DB polling)', () {
    test('defers room attach until listen and expires typing users without DB polling',
        () async {
      var fetchCalls = 0;
      final supabase = SupabaseClient(
        'https://fake.supabase.co',
        'fake-key',
        httpClient: _MockHttpClient((req, body) async {
          if (req.url.path.contains('/rest/v1/conversation_typing')) {
            fetchCalls++;
            return http.Response('[]', 200);
          }
          return http.Response('[]', 200);
        }),
      );

      final handler = ChatTypingHandler(
        client: supabase,
        staleThreshold: const Duration(milliseconds: 70),
        cleanupInterval: const Duration(milliseconds: 25),
      );

      // Pre listen() ne sme da zauzme sobu niti da šalje DB upit
      final stream = handler.watchTypingUsers('conv-typing-1');
      expect(handler.roomManager.activeRoomCount, equals(0));
      expect(fetchCalls, equals(0));

      final emissions = <Set<String>>[];
      final sub = stream.listen(emissions.add);
      await pumpEventQueue();

      expect(handler.roomManager.activeRoomCount, equals(1));
      expect(fetchCalls, equals(1));

      // Simuliraj realtime typing event
      final room = handler.roomManager.getOrCreateRoom(supabase, 'conv-typing-1');
      for (final cb in List.of(room.onTypingCallbacks)) {
        cb(
          PostgresChangePayload(
            schema: 'public',
            table: 'conversation_typing',
            commitTimestamp: DateTime.now(),
            eventType: PostgresChangeEvent.update,
            newRecord: {'user_id': 'seller-1', 'is_typing': true},
            oldRecord: const {},
            errors: null,
          ),
        );
      }
      await pumpEventQueue();
      expect(emissions.last, equals({'seller-1'}));

      // Sačekaj da lokalni tajmer očisti zastareli typing status BEZ dodatnog DB upita
      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(emissions.last, isEmpty);
      expect(fetchCalls, equals(1)); // strogo 0 polling upita ka bazi!

      await sub.cancel();
      expect(handler.roomManager.activeRoomCount, equals(0));
    });
  });

  group('Paket 3: CategoriesProvider cached getters', () {
    test('returns identical cached topCategories list without re-allocating', () {
      final provider = CategoriesProvider(service: _FakeSupabaseService())
        ..setCategoriesForTesting(const [
          Category(id: '1', name: 'Mlečni', order: 1),
          Category(id: '2', name: 'Sir', parentId: '1', order: 2),
          Category(id: '3', name: 'Med', order: 3),
        ]);

      final first = provider.topCategories;
      final second = provider.topCategories;
      expect(identical(first, second), isTrue);
      expect(first.map((c) => c.name).toList(), equals(['Mlečni', 'Med']));

      provider.dispose();
    });
  });
}
