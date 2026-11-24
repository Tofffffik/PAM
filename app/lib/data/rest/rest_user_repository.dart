import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/user.dart';
import '../repositories/user_repository.dart';
import 'json.dart';

/// Public profiles from `GET /users/{id}`: a name and a photo, never a mail.
class RestUserRepository implements UserRepository {
  const RestUserRepository(this._api);

  final ApiClient _api;

  @override
  Future<User?> userById(String id) async {
    try {
      return Json.user(await _api.get('/users/$id'));
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }
}
