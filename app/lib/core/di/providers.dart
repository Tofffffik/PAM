import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cache/cached_repositories.dart';
import '../../data/cache/local_store.dart';
import '../../data/mock/mock_auth_repository.dart';
import '../../data/mock/mock_booking_repository.dart';
import '../../data/mock/mock_route_repository.dart';
import '../../data/mock/mock_store.dart';
import '../../data/mock/mock_user_repository.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/booking_repository.dart';
import '../../data/repositories/route_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../data/rest/rest_auth_repository.dart';
import '../../data/rest/rest_booking_repository.dart';
import '../../data/rest/rest_route_repository.dart';
import '../../data/rest/rest_user_repository.dart';
import '../../features/auth/domain/session_controller.dart';
import '../../shared/state/connection.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';
import '../network/token_storage.dart';

/// Wiring of the application's dependencies.
///
/// Screens and notifiers ask for the repository interfaces only. Which
/// implementation answers is decided here and nowhere else: the backend when
/// the build has an `API_URL`, the mock data otherwise (see [ApiConfig]).

/// The backend address, or `null` for the mock data.
final Provider<String?> apiBaseUrlProvider = Provider<String?>(
  (Ref ref) => ApiConfig.baseUrl,
);

/// The HTTP client, or `null` when the application runs on mock data.
/// A 401 on a request that carried a token ends the session.
final Provider<ApiClient?> apiClientProvider = Provider<ApiClient?>((Ref ref) {
  final String? baseUrl = ref.watch(apiBaseUrlProvider);
  if (baseUrl == null) return null;
  final ApiClient api = ApiClient(
    baseUrl: baseUrl,
    tokens: const SecureTokenStorage(),
  );
  api.onUnauthorized = () {
    api.tokens.clear();
    ref.read(localStoreProvider)?.forgetUser();
    ref.read(sessionProvider.notifier).expire();
  };
  return api;
});

/// How long a mock call takes, imitating the network. Tests override it with
/// `Duration.zero`.
final Provider<Duration> mockLatencyProvider = Provider<Duration>(
  (Ref ref) => const Duration(milliseconds: 350),
);

/// The mock database. One per provider container.
final Provider<MockStore> mockStoreProvider = Provider<MockStore>(
  (Ref ref) => MockStore(),
);

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>((Ref ref) {
      final ApiClient? api = ref.watch(apiClientProvider);
      if (api != null) {
    return RestAuthRepository(api, ref.watch(localStoreProvider));
  }
      return MockAuthRepository(latency: ref.watch(mockLatencyProvider));
    });

final Provider<UserRepository> userRepositoryProvider =
    Provider<UserRepository>((Ref ref) {
      final ApiClient? api = ref.watch(apiClientProvider);
      if (api != null) return RestUserRepository(api);
      return MockUserRepository(
        ref.watch(mockStoreProvider),
        latency: ref.watch(mockLatencyProvider),
      );
    });

final Provider<RouteRepository> routeRepositoryProvider =
    Provider<RouteRepository>((Ref ref) {
      final ApiClient? api = ref.watch(apiClientProvider);
      if (api != null) {
    final RouteRepository remote = RestRouteRepository(api);
    final LocalStore? store = ref.watch(localStoreProvider);
    // Remembered on the device: the board still opens without a network.
    return store == null
        ? remote
        : CachedRouteRepository(remote, store, ref.read(offlineProvider.notifier));
  }
      return MockRouteRepository(
        ref.watch(mockStoreProvider),
        latency: ref.watch(mockLatencyProvider),
      );
    });

final Provider<BookingRepository> bookingRepositoryProvider =
    Provider<BookingRepository>((Ref ref) {
      final ApiClient? api = ref.watch(apiClientProvider);
      if (api != null) {
    final BookingRepository remote = RestBookingRepository(api);
    final LocalStore? store = ref.watch(localStoreProvider);
    return store == null
        ? remote
        : CachedBookingRepository(
            remote,
            store,
            ref.read(offlineProvider.notifier),
          );
  }
      return MockBookingRepository(
        ref.watch(mockStoreProvider),
        latency: ref.watch(mockLatencyProvider),
      );
    });
