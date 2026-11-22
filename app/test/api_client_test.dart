import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:carpool/core/network/api_client.dart';
import 'package:carpool/core/network/api_exception.dart';
import 'package:carpool/core/network/token_storage.dart';

/// Answers every request with [reply] and remembers what was sent.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.reply);

  final ResponseBody Function(RequestOptions options) reply;
  final List<RequestOptions> sent = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sent.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object? body) {
  return ResponseBody.fromString(
    body == null ? '' : jsonEncode(body),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json; charset=utf-8'],
    },
  );
}

void main() {
  test('a stored token goes into the Authorization header', () async {
    final FakeAdapter adapter = FakeAdapter(
      (_) => json(200, <String, Object>{'status': 'ok'}),
    );
    final ApiClient api = ApiClient(
      baseUrl: 'http://api.test',
      tokens: MemoryTokenStorage('abc.def.ghi'),
      adapter: adapter,
    );

    await api.get('/health');

    expect(adapter.sent.single.headers['Authorization'], 'Bearer abc.def.ghi');
  });

  test('without a token no Authorization header is sent', () async {
    final FakeAdapter adapter = FakeAdapter(
      (_) => json(200, <String, Object>{'status': 'ok'}),
    );
    final ApiClient api = ApiClient(
      baseUrl: 'http://api.test',
      tokens: MemoryTokenStorage(),
      adapter: adapter,
    );

    await api.get('/health');

    expect(adapter.sent.single.headers.containsKey('Authorization'), isFalse);
  });

  test(
    'the template error format becomes an ApiException with details',
    () async {
      final ApiClient api = ApiClient(
        baseUrl: 'http://api.test',
        tokens: MemoryTokenStorage('t'),
        adapter: FakeAdapter(
          (_) => json(409, <String, Object>{
            'error': <String, Object>{
              'code': 'NOT_ENOUGH_SEATS',
              'message': 'Only 1 seat(s) left on this route',
              'details': <String, Object>{'seatsLeft': 1},
            },
          }),
        ),
      );

      await expectLater(
        api.post('/bookings', <String, Object>{'routeId': 1, 'seats': 2}),
        throwsA(
          isA<ApiException>()
              .having((ApiException e) => e.statusCode, 'status', 409)
              .having((ApiException e) => e.code, 'code', 'NOT_ENOUGH_SEATS')
              .having(
                (ApiException e) => e.details['seatsLeft'],
                'seatsLeft',
                1,
              ),
        ),
      );
    },
  );

  test('no answer at all is a network error', () async {
    final ApiClient api = ApiClient(
      baseUrl: 'http://api.test',
      tokens: MemoryTokenStorage(),
      adapter: FakeAdapter(
        (RequestOptions options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'refused',
        ),
      ),
    );

    await expectLater(
      api.get('/routes'),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.isNetwork,
          'network',
          isTrue,
        ),
      ),
    );
  });

  test(
    'a rejected token ends the session, a failed sign-in does not',
    () async {
      int expired = 0;
      answering401(String? token) => ApiClient(
        baseUrl: 'http://api.test',
        tokens: MemoryTokenStorage(token),
        adapter: FakeAdapter(
          (_) => json(401, <String, Object>{
            'error': <String, Object>{
              'code': 'UNAUTHORIZED',
              'message': 'Missing or invalid token',
            },
          }),
        ),
        onUnauthorized: () => expired += 1,
      );

      await expectLater(
        answering401('old').get('/me'),
        throwsA(isA<ApiException>()),
      );
      expect(expired, 1);

      // Wrong password: also a 401, but there was no session to end.
      await expectLater(
        answering401(null).post('/auth/login', <String, Object>{}),
        throwsA(isA<ApiException>()),
      );
      expect(expired, 1);
    },
  );
}
