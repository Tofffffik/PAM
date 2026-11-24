import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/user.dart';
import '../repositories/user_repository.dart';
import 'json.dart';

/// Public profiles from `GET /users/{id}`: a name and a photo, never a mail.
/// The photo goes up through the template's `POST /files` and is attached to
/// the profile with `PUT /me/avatar`.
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

  @override
  bool get supportsPhotos => true;

  @override
  Future<User> setPhoto({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final Map<String, dynamic> file = await _api.upload(
      '/files',
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
    );
    return Json.user(
      await _api.put('/me/avatar', <String, Object>{
        'fileId': file['id'] as int,
      }),
    );
  }
}
