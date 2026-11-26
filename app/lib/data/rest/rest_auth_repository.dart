import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/user.dart';
import '../cache/local_store.dart';
import '../repositories/auth_repository.dart';
import 'json.dart';

/// Sign-in against the backend: `POST /auth/login`, `POST /auth/register`,
/// `GET /me`. The token the server returns is kept in secure storage; signing
/// out forgets it (the server keeps no sessions, a JWT simply expires).
///
/// With a [LocalStore] the profile is remembered too, so the application
/// opens signed in without waiting for the network — and without it at all.
/// Whether the token is still valid shows on the first real request: a 401
/// there ends the session (see `apiClientProvider`).
class RestAuthRepository implements AuthRepository {
  const RestAuthRepository(this._api, [this._store]);

  final ApiClient _api;
  final LocalStore? _store;

  @override
  Future<User> signIn({required String email, required String password}) {
    return _session(
      _api.post('/auth/login', <String, Object>{
        'email': email,
        'password': password,
      }),
    );
  }

  @override
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
  }) {
    return _session(
      _api.post('/auth/register', <String, Object>{
        'name': name,
        'email': email,
        'password': password,
      }),
    );
  }

  Future<User> _session(Future<Map<String, dynamic>> request) async {
    final Map<String, dynamic> body = await request;
    await _api.tokens.write(body['token'] as String);
    final User user = Json.user(body['user'] as Map<String, dynamic>);
    await _store?.write(LocalStore.userKey, Json.userToJson(user));
    return user;
  }

  @override
  Future<void> signOut() async {
    await _api.tokens.clear();
    await _store?.forgetUser();
  }

  @override
  Future<User?> restore() async {
    if (await _api.tokens.read() == null) return null;

    final Object? remembered = _store?.read(LocalStore.userKey)?.data;
    if (remembered is Map<String, dynamic>) return Json.user(remembered);

    try {
      final User user = Json.user(await _api.get('/me'));
      await _store?.write(LocalStore.userKey, Json.userToJson(user));
      return user;
    } on ApiException catch (error) {
      // Expired or revoked: forget it. No connection: keep it for next time.
      if (error.statusCode == 401) await _api.tokens.clear();
      if (error.isNetwork) rethrow;
      return null;
    }
  }
}
