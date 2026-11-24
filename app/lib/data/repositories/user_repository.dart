import 'dart:typed_data';

import '../../shared/models/user.dart';

/// Looking up the people behind routes and bookings.
abstract interface class UserRepository {
  /// The user with [id], or `null` when there is no such user.
  Future<User?> userById(String id);

  /// Whether this implementation can store a profile photo. The backend
  /// can; the mock data has nowhere to serve the picture from.
  bool get supportsPhotos;

  /// Uploads [bytes] as the signed-in user's photo and returns their
  /// profile with the new [User.avatarUrl].
  Future<User> setPhoto({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  });
}
