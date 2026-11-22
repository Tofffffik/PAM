/// Where the backend lives, passed at build time:
///
/// ```
/// flutter run --dart-define=API_URL=http://10.0.2.2:8080
/// ```
///
/// `10.0.2.2` is the host computer as the Android emulator sees it; Windows,
/// the browser and the iOS simulator reach it as `localhost`. Without the
/// define the application runs on its built-in mock data, as it did before
/// the backend existed — the tests rely on that.
abstract final class ApiConfig {
  static const String _url = String.fromEnvironment('API_URL');

  /// The backend address without a trailing slash, or `null` for mock data.
  static String? get baseUrl {
    if (_url.isEmpty) return null;
    return _url.endsWith('/') ? _url.substring(0, _url.length - 1) : _url;
  }
}
