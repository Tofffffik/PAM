import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'token_storage.dart';

/// The one HTTP client of the application.
///
/// - puts `Authorization: Bearer <token>` on every request once signed in;
/// - turns every failure into an [ApiException] in the template's format;
/// - reports a 401 on an authenticated request through [onUnauthorized]:
///   the token expired or was revoked, the session has to end.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.tokens,
    HttpClientAdapter? adapter,
    this.onUnauthorized,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: baseUrl,
           connectTimeout: const Duration(seconds: 8),
           receiveTimeout: const Duration(seconds: 15),
           contentType: Headers.jsonContentType,
           responseType: ResponseType.json,
         ),
       ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
    _dio.interceptors.add(
      InterceptorsWrapper(onRequest: _authorize, onError: _translate),
    );
  }

  final Dio _dio;

  /// Where the JWT lives; the auth repository writes it, every request reads it.
  final TokenStorage tokens;

  /// Called when the server rejects the stored token.
  void Function()? onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  /// Absolute address of a path the API returns, e.g. `/files/3`.
  String resolve(String path) =>
      path.startsWith('http') ? path : '$baseUrl$path';

  Future<void> _authorize(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final String? token = await tokens.read();
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  void _translate(DioException error, ErrorInterceptorHandler handler) {
    final ApiException failure = ApiException.fromDio(error);
    final bool hadToken = error.requestOptions.headers.containsKey(
      'Authorization',
    );
    if (failure.statusCode == 401 && hadToken) onUnauthorized?.call();
    handler.reject(
      DioException(
        requestOptions: error.requestOptions,
        response: error.response,
        type: error.type,
        error: failure,
      ),
    );
  }

  Future<T> _send<T>(Future<Response<dynamic>> Function() request) async {
    try {
      final Response<dynamic> response = await request();
      return response.data as T;
    } on DioException catch (error) {
      final Object? inner = error.error;
      throw inner is ApiException ? inner : ApiException.fromDio(error);
    }
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, Object?>? query}) {
    return _send(() => _dio.get<dynamic>(path, queryParameters: query));
  }

  Future<Map<String, dynamic>> post(String path, [Object? body]) {
    return _send(
      () => _dio.post<dynamic>(path, data: body ?? <String, Object?>{}),
    );
  }

  Future<Map<String, dynamic>> put(String path, Object? body) {
    return _send(() => _dio.put<dynamic>(path, data: body));
  }

  Future<void> delete(String path) {
    return _send<dynamic>(() => _dio.delete<dynamic>(path));
  }

  /// `POST /files` of the template: multipart, field `file`.
  Future<Map<String, dynamic>> upload(
    String path, {
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) {
    final List<String> type = mimeType.split('/');
    final FormData form = FormData.fromMap(<String, Object>{
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: DioMediaType(
          type.first,
          type.length > 1 ? type[1] : 'octet-stream',
        ),
      ),
    });
    return _send(() => _dio.post<dynamic>(path, data: form));
  }
}
