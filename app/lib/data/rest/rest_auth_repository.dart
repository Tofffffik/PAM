import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/user.dart';
import '../repositories/auth_repository.dart';
import 'json.dart';

/// Sign-in against the backend: `POST /auth/login`, `POST /auth/register`,
/// `GET /me`. The token the server returns is kept in secure storage; signing
/// out forgets it (the server keeps no sessions, a JWT simply expires).
class RestAuthRepository implements AuthRepository {
  const RestAuthRepository(this._api);

  final ApiClient _api;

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
    return Json.user(body['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> signOut() => _api.tokens.clear();

  @override
  Future<User?> restore() async {
    if (await _api.tokens.read() == null) return null;
    try {
      return Json.user(await _api.get('/me'));
    } on ApiException catch (error) {
      // Expired or revoked: forget it. No connection: keep it for next time.
      if (error.statusCode == 401) await _api.tokens.clear();
      if (error.isNetwork) rethrow;
      return null;
    }
  }
}
