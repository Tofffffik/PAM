import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:carpool/core/network/api_client.dart';
import 'package:carpool/core/network/api_exception.dart';
import 'package:carpool/core/network/token_storage.dart';
import 'package:carpool/data/repositories/booking_repository.dart';
import 'package:carpool/data/repositories/route_repository.dart';
import 'package:carpool/data/rest/rest_auth_repository.dart';
import 'package:carpool/data/rest/rest_booking_repository.dart';
import 'package:carpool/data/rest/rest_route_repository.dart';
import 'package:carpool/data/rest/rest_user_repository.dart';
import 'package:carpool/shared/models/booking.dart';
import 'package:carpool/shared/models/route.dart' as model;
import 'package:carpool/shared/models/user.dart';

import 'support/fake_adapter.dart';

/// A route as `GET /routes` returns it.
Map<String, Object> routeJson(int id, {int taken = 1, int driverId = 2}) {
  return <String, Object>{
    'id': id,
    'driverId': driverId,
    'driverName': 'Виктор Русу',
    'fromCity': 'Кишинёв',
    'toCity': 'Бэлць',
    'departureAt': '2026-11-27T15:40:00.0000000Z',
    'seatsTotal': 4,
    'seatsTaken': taken,
    'freeSeats': 4 - taken,
    'price': 180,
    'createdAt': '2026-11-20T10:00:00.0000000Z',
  };
}

ResponseBody refusal(int status, String code, [Map<String, Object>? details]) {
  return json(status, <String, Object>{
    'error': <String, Object>{
      'code': code,
      'message': code,
      ...?(details == null ? null : <String, Object>{'details': details}),
    },
  });
}

(ApiClient, FakeAdapter) client(
  ResponseBody Function(RequestOptions options) reply, {
  TokenStorage? tokens,
}) {
  final FakeAdapter adapter = FakeAdapter(reply);
  return (
    ApiClient(
      baseUrl: 'http://api.test',
      tokens: tokens ?? MemoryTokenStorage('t'),
      adapter: adapter,
    ),
    adapter,
  );
}

Map<String, dynamic> sentBody(RequestOptions options) {
  final Object? data = options.data;
  return (data is String ? jsonDecode(data) : data) as Map<String, dynamic>;
}

void main() {
  group('routes', () {
    test(
      'JSON becomes the model: string ids, local time, server-counted seats',
      () async {
        final (ApiClient api, _) = client(
          (_) => json(200, routeJson(7, taken: 3)),
        );

        final model.Route route = (await RestRouteRepository(api)
            .findRoute('7'))!;

        expect(route.id, '7');
        expect(route.driverId, '2');
        expect(route.departureAt.isUtc, isFalse);
        expect(route.departureAt, DateTime.utc(2026, 11, 27, 15, 40).toLocal());
        expect(route.seatsTaken, 3);
        expect(route.freeSeats, 1);
        expect(route.price, 180.0);
      },
    );

    test('every page is fetched until the total is reached', () async {
      final (ApiClient api, FakeAdapter adapter) = client((RequestOptions o) {
        final int page = o.queryParameters['page'] as int;
        return json(200, <String, Object>{
          'items': page == 1
              ? <Object>[routeJson(1), routeJson(2)]
              : <Object>[routeJson(3)],
          'page': page,
          'limit': 100,
          'total': 3,
        });
      });

      final List<model.Route> routes = await RestRouteRepository(api)
          .fetchRoutes();

      expect(routes.map((model.Route r) => r.id), <String>['1', '2', '3']);
      expect(adapter.sent, hasLength(2));
    });

    test('a missing route is null, not an error', () async {
      final (ApiClient api, _) = client((_) => refusal(404, 'NOT_FOUND'));

      expect(await RestRouteRepository(api).findRoute('99'), isNull);
    });

    test('publishing sends UTC time and no driver id', () async {
      final (ApiClient api, FakeAdapter adapter) = client(
        (_) => json(201, routeJson(11, taken: 0, driverId: 1)),
      );

      await RestRouteRepository(api).publish(
        RouteDraft(
          driverId: '1',
          fromCity: 'Кишинёв',
          toCity: 'Комрат',
          departureAt: DateTime(2026, 11, 28, 17, 40),
          seatsTotal: 3,
          price: 150,
        ),
      );

      final Map<String, dynamic> body = sentBody(adapter.sent.single);
      expect(body['departureAt'], endsWith('Z'));
      expect(
        DateTime.parse(body['departureAt'] as String),
        DateTime(2026, 11, 28, 17, 40).toUtc(),
      );
      expect(body.containsKey('driverId'), isFalse);
    });

    test(
      'a draft the server rejects is an ArgumentError, as with the mock',
      () async {
        final (ApiClient api, _) = client(
          (_) => refusal(400, 'VALIDATION_ERROR'),
        );

        await expectLater(
          RestRouteRepository(api).publish(
            RouteDraft(
              driverId: '1',
              fromCity: 'Кишинёв',
              toCity: 'Комрат',
              departureAt: DateTime(2026, 11, 28),
              seatsTotal: 3,
              price: 150,
            ),
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('bookings', () {
    Future<BookingRefused> refusedBy(ResponseBody answer) async {
      final (ApiClient api, _) = client((_) => answer);
      try {
        await RestBookingRepository(api)
            .book(routeId: '1', passengerId: '1', seats: 2);
      } on BookingRefused catch (refused) {
        return refused;
      }
      fail('the booking was not refused');
    }

    test('409 codes become the same refusals the mock throws', () async {
      final BookingRefused seats = await refusedBy(
        refusal(409, 'NOT_ENOUGH_SEATS', <String, Object>{'seatsLeft': 1}),
      );
      expect(seats.reason, BookingRefusal.notEnoughSeats);
      expect(seats.seatsLeft, 1);

      expect(
        (await refusedBy(refusal(409, 'OWN_ROUTE'))).reason,
        BookingRefusal.ownRoute,
      );
      expect(
        (await refusedBy(refusal(409, 'ROUTE_DEPARTED'))).reason,
        BookingRefusal.departed,
      );
      expect(
        (await refusedBy(refusal(404, 'NOT_FOUND'))).reason,
        BookingRefusal.routeNotFound,
      );
    });

    test('a dropped connection is not a refusal', () async {
      final (ApiClient api, _) = client(
        (RequestOptions o) =>
            throw DioException.connectionError(requestOptions: o, reason: 'x'),
      );

      await expectLater(
        RestBookingRepository(api)
            .book(routeId: '1', passengerId: '1', seats: 1),
        throwsA(
          isA<ApiException>().having(
            (ApiException e) => e.isNetwork,
            'network',
            isTrue,
          ),
        ),
      );
    });

    test('a booking is sent with a numeric route id and read back', () async {
      final (ApiClient api, FakeAdapter adapter) = client(
        (_) => json(201, <String, Object>{
          'id': 12,
          'routeId': 7,
          'passengerId': 1,
          'seats': 2,
          'status': 'active',
          'createdAt': '2026-11-25T09:00:00.0000000Z',
          'route': routeJson(7, taken: 3),
        }),
      );

      final Booking booking = await RestBookingRepository(api)
          .book(routeId: '7', passengerId: '1', seats: 2);

      expect(sentBody(adapter.sent.single), <String, Object>{
        'routeId': 7,
        'seats': 2,
      });
      expect(booking.id, '12');
      expect(booking.routeId, '7');
      expect(booking.isActive, isTrue);
    });
  });

  group('session', () {
    test('signing in keeps the token, signing out forgets it', () async {
      final MemoryTokenStorage tokens = MemoryTokenStorage();
      final (ApiClient api, _) = client(
        (_) => json(200, <String, Object>{
          'token': 'jwt-token',
          'user': <String, Object>{
            'id': 1,
            'email': 'andrei.munteanu@student.utm.md',
            'name': 'Андрей Мунтяну',
          },
        }),
        tokens: tokens,
      );
      final RestAuthRepository auth = RestAuthRepository(api);

      final User user = await auth.signIn(
        email: 'andrei.munteanu@student.utm.md',
        password: 'Demo1234',
      );

      expect(user.id, '1');
      expect(await tokens.read(), 'jwt-token');
      await auth.signOut();
      expect(await tokens.read(), isNull);
    });

    test('an expired token is forgotten on restore', () async {
      final MemoryTokenStorage tokens = MemoryTokenStorage('old');
      final (ApiClient api, _) = client(
        (_) => refusal(401, 'UNAUTHORIZED'),
        tokens: tokens,
      );

      expect(await RestAuthRepository(api).restore(), isNull);
      expect(await tokens.read(), isNull);
    });

    test(
      'no connection on restore keeps the token for the next launch',
      () async {
        final MemoryTokenStorage tokens = MemoryTokenStorage('kept');
        final (ApiClient api, _) = client(
          (RequestOptions o) => throw DioException.connectionError(
            requestOptions: o,
            reason: 'x',
          ),
          tokens: tokens,
        );

        await expectLater(
          RestAuthRepository(api).restore(),
          throwsA(isA<ApiException>()),
        );
        expect(await tokens.read(), 'kept');
      },
    );
  });

  test('a photo goes to /files, then its id to /me/avatar', () async {
    final (ApiClient api, FakeAdapter adapter) = client((RequestOptions o) {
      if (o.path == '/files') {
        return json(201, <String, Object>{
          'id': 5,
          'url': '/files/5',
          'name': 'me.jpg',
          'size': 3,
          'mimeType': 'image/jpeg',
        });
      }
      return json(200, <String, Object>{
        'id': 1,
        'name': 'Андрей Мунтяну',
        'avatarUrl': '/files/5',
      });
    });

    final User user = await RestUserRepository(api).setPhoto(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      filename: 'me.jpg',
      mimeType: 'image/jpeg',
    );

    expect(
      adapter.sent.map((RequestOptions o) => '${o.method} ${o.path}'),
      <String>['POST /files', 'PUT /me/avatar'],
    );
    expect(adapter.sent.first.data, isA<FormData>());
    expect(sentBody(adapter.sent.last), <String, Object>{'fileId': 5});
    expect(user.avatarUrl, '/files/5');
    expect(user.email, isEmpty);
  });
}
