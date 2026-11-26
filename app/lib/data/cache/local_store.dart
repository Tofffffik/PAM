import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the application keeps on the device between launches: the last
/// routes and bookings it loaded, the signed-in user's profile and the last
/// search. Plain JSON in shared preferences — none of it is secret; the JWT
/// itself lives apart, in secure storage.
class LocalStore {
  LocalStore(this._prefs);

  final SharedPreferences _prefs;

  static const String routesKey = 'cache.routes';
  static const String userKey = 'cache.user';
  static const String searchFromKey = 'search.from';
  static const String searchToKey = 'search.to';
  static const String _bookingsPrefix = 'cache.bookings.';

  static String bookingsKey(String passengerId) =>
      '$_bookingsPrefix$passengerId';

  /// A cached copy: the data and when it was saved.
  CachedJson? read(String key) {
    final String? raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final Map<String, dynamic> wrapper =
          jsonDecode(raw) as Map<String, dynamic>;
      return CachedJson(
        data: wrapper['data'],
        savedAt: DateTime.parse(wrapper['savedAt'] as String),
      );
    } on Object {
      // A copy written by an older build that cannot be read: as if absent.
      return null;
    }
  }

  Future<void> write(String key, Object? data, {DateTime? now}) {
    return _prefs.setString(
      key,
      jsonEncode(<String, Object?>{
        'savedAt': (now ?? DateTime.now()).toIso8601String(),
        'data': data,
      }),
    );
  }

  String? readString(String key) => _prefs.getString(key);

  Future<void> writeString(String key, String value) =>
      _prefs.setString(key, value);

  /// Signing out on a shared phone: the next person must not see the
  /// previous one's profile or bookings. Routes are public and stay.
  Future<void> forgetUser() async {
    await _prefs.remove(userKey);
    for (final String key in _prefs.getKeys().toList()) {
      if (key.startsWith(_bookingsPrefix)) await _prefs.remove(key);
    }
  }
}

class CachedJson {
  const CachedJson({required this.data, required this.savedAt});

  final Object? data;
  final DateTime savedAt;
}

/// The device storage, opened in `main()` before the first screen. `null`
/// in tests that do not need it: everything then works, just without
/// remembering anything.
final Provider<LocalStore?> localStoreProvider = Provider<LocalStore?>(
  (Ref ref) => null,
);
