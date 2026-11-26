import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carpool/core/di/providers.dart';
import 'package:carpool/core/network/api_client.dart';
import 'package:carpool/core/network/api_exception.dart';
import 'package:carpool/core/network/token_storage.dart';
import 'package:carpool/core/router/app_router.dart';
import 'package:carpool/data/cache/cached_repositories.dart';
import 'package:carpool/data/cache/local_store.dart';
import 'package:carpool/data/repositories/booking_repository.dart';
import 'package:carpool/data/repositories/route_repository.dart';
import 'package:carpool/data/rest/json.dart';
import 'package:carpool/data/rest/rest_auth_repository.dart';
import 'package:carpool/features/auth/domain/session_controller.dart';
import 'package:carpool/features/search/domain/search_query.dart';
import 'package:carpool/main.dart';
import 'package:carpool/shared/demo_data.dart';
import 'package:carpool/shared/models/booking.dart';
import 'package:carpool/shared/models/route.dart' as model;
import 'package:carpool/shared/models/user.dart';
import 'package:carpool/shared/state/connection.dart';

import 'support/fake_adapter.dart';

const ApiException offline = ApiException(
  code: ApiException.network,
  message: 'no route to host',
);

/// Answers from a fixed list, or fails like a dropped connection.
class FakeRoutes implements RouteRepository {
  FakeRoutes(this.routes);

  List<model.Route> routes;
  Object? failure;

  @override
  Future<List<model.Route>> fetchRoutes() async {
    if (failure != null) throw failure!;
    return routes;
  }

  @override
  Future<model.Route?> findRoute(String id) async {
    if (failure != null) throw failure!;
    return routes.where((model.Route r) => r.id == id).firstOrNull;
  }

  @override
  Future<model.Route> publish(RouteDraft draft) => throw UnimplementedError();
}

class FakeBookings implements BookingRepository {
  FakeBookings(this.bookings);

  List<Booking> bookings;
  Object? failure;

  @override
  Future<List<Booking>> fetchBookings({required String passengerId}) async {
    if (failure != null) throw failure!;
    return bookings;
  }

  @override
  Future<Booking> book({
    required String routeId,
    required String passengerId,
    required int seats,
  }) => throw UnimplementedError();

  @override
  Future<Booking> cancel(String bookingId) => throw UnimplementedError();
}

class RecordingListener implements ConnectionListener {
  final List<String> events = <String>[];

  @override
  void online() => events.add('online');

  @override
  void showingCopyFrom(DateTime savedAt) => events.add('copy $savedAt');
}

Future<LocalStore> freshStore([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return LocalStore(await SharedPreferences.getInstance());
}

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'ru';
    await initializeDateFormatting('ru');
  });

  group('routes on the device', () {
    test(
      'a successful load is saved, a lost connection returns the copy',
      () async {
        final LocalStore store = await freshStore();
        final RecordingListener listener = RecordingListener();
        final FakeRoutes remote = FakeRoutes(demoRoutes.take(3).toList());
        final CachedRouteRepository repo = CachedRouteRepository(
          remote,
          store,
          listener,
        );

        expect(await repo.fetchRoutes(), hasLength(3));
        final DateTime savedAt = store.read(LocalStore.routesKey)!.savedAt;

        remote.failure = offline;
        final List<model.Route> copy = await repo.fetchRoutes();

        expect(copy.map((model.Route r) => r.id), <String>['r1', 'r2', 'r3']);
        expect(copy.first.fromCity, demoRoutes.first.fromCity);
        expect(copy.first.departureAt, demoRoutes.first.departureAt);
        expect(listener.events, <String>['online', 'copy $savedAt']);
        expect((await repo.findRoute('r2'))!.toCity, demoRoutes[1].toCity);
      },
    );

    test(
      'without a saved copy the lost connection is reported as is',
      () async {
        final FakeRoutes remote = FakeRoutes(<model.Route>[])
          ..failure = offline;
        final CachedRouteRepository repo = CachedRouteRepository(
          remote,
          await freshStore(),
          RecordingListener(),
        );

        await expectLater(repo.fetchRoutes(), throwsA(offline));
      },
    );

    test('a server refusal is never hidden behind the copy', () async {
      final LocalStore store = await freshStore();
      final FakeRoutes remote = FakeRoutes(demoRoutes);
      final CachedRouteRepository repo = CachedRouteRepository(
        remote,
        store,
        RecordingListener(),
      );
      await repo.fetchRoutes();

      remote.failure = const ApiException(
        code: 'UNAUTHORIZED',
        message: 'expired',
        statusCode: 401,
      );

      await expectLater(repo.fetchRoutes(), throwsA(isA<ApiException>()));
    });
  });

  test('bookings are kept per account', () async {
    final LocalStore store = await freshStore();
    final FakeBookings remote = FakeBookings(demoBookings.take(2).toList());
    final CachedBookingRepository repo = CachedBookingRepository(
      remote,
      store,
      RecordingListener(),
    );

    await repo.fetchBookings(passengerId: 'u1');
    remote.failure = offline;

    expect(await repo.fetchBookings(passengerId: 'u1'), hasLength(2));
    await expectLater(repo.fetchBookings(passengerId: 'u2'), throwsA(offline));
  });

  group('session on the device', () {
    test(
      'a remembered profile opens the app without asking the server',
      () async {
        final LocalStore store = await freshStore();
        await store.write(LocalStore.userKey, Json.userToJson(demoCurrentUser));
        final FakeAdapter adapter = FakeAdapter((_) => throw offline);
        final RestAuthRepository auth = RestAuthRepository(
          ApiClient(
            baseUrl: 'http://api.test',
            tokens: MemoryTokenStorage('t'),
            adapter: adapter,
          ),
          store,
        );

        final User? user = await auth.restore();

        expect(user!.id, demoCurrentUser.id);
        expect(adapter.sent, isEmpty);
      },
    );

    test(
      'signing out forgets the profile and bookings, keeps the routes',
      () async {
        final LocalStore store = await freshStore();
        await store.write(LocalStore.userKey, Json.userToJson(demoCurrentUser));
        await store.write(LocalStore.bookingsKey('u1'), <Object>[]);
        await store.write(LocalStore.routesKey, <Object>[]);
        final MemoryTokenStorage tokens = MemoryTokenStorage('t');

        await RestAuthRepository(
          ApiClient(baseUrl: 'http://api.test', tokens: tokens),
          store,
        ).signOut();

        expect(store.read(LocalStore.userKey), isNull);
        expect(store.read(LocalStore.bookingsKey('u1')), isNull);
        expect(store.read(LocalStore.routesKey), isNotNull);
        expect(await tokens.read(), isNull);
      },
    );
  });

  test('the cities of the last search are remembered', () async {
    final LocalStore store = await freshStore();
    ProviderContainer open() {
      final ProviderContainer c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      return c;
    }

    final ProviderContainer first = open();
    first.read(searchProvider.notifier)
      ..setFrom('Кагул')
      ..setTo('Кишинёв');

    final SearchQuery restored = open().read(searchProvider);
    expect(restored.from, 'Кагул');
    expect(restored.to, 'Кишинёв');
  });

  testWidgets('a copy from the device is announced above the sections', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final LocalStore store = await freshStore();
    final DateTime savedAt = DateTime.now().copyWith(hour: 9, minute: 5);
    await store.write(
      LocalStore.routesKey,
      demoRoutes.map(Json.routeToJson).toList(),
      now: savedAt,
    );

    await tester.pumpWidget(
      ProviderScope(
        retry: (int count, Object error) => null,
        overrides: [
          localStoreProvider.overrideWithValue(store),
          mockLatencyProvider.overrideWithValue(Duration.zero),
          sessionProvider.overrideWith(
            () => SessionController(demoCurrentUser),
          ),
          initialLocationProvider.overrideWithValue(null),
          routeRepositoryProvider.overrideWith(
            (Ref ref) => CachedRouteRepository(
              FakeRoutes(<model.Route>[])..failure = offline,
              store,
              ref.read(offlineProvider.notifier),
            ),
          ),
        ],
        child: const CarPoolApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Нет соединения. Данные от 09:05'), findsOneWidget);
    // The board still shows the saved routes.
    expect(find.text('17:40'), findsOneWidget);
  });
}
