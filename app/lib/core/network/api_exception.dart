import 'package:dio/dio.dart';

/// A failed call to the backend, in the template's error format:
/// `{"error": {"code": "...", "message": "...", "details": {...}}}`.
///
/// Failures that never reached the server get codes of their own, so a
/// screen tells «нет соединения» apart from «неверный пароль».
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.details = const <String, Object?>{},
  });

  /// The request did not reach the server or got no answer.
  static const String network = 'NETWORK';

  /// The server answered with something that is not the error format.
  static const String unexpected = 'UNEXPECTED';

  /// `VALIDATION_ERROR`, `UNAUTHORIZED`, `NOT_FOUND`, `EMAIL_TAKEN`,
  /// `FORBIDDEN`, `OWN_ROUTE`, `NOT_ENOUGH_SEATS`, … or one of the two above.
  final String code;

  /// The server's own text, in English; screens show their own wording.
  final String message;

  /// HTTP status, absent when there was no answer at all.
  final int? statusCode;

  /// Extra fields some refusals carry, e.g. `seatsLeft`.
  final Map<String, Object?> details;

  bool get isNetwork => code == network;

  /// Reads the error format from a failed Dio request.
  factory ApiException.fromDio(DioException error) {
    final Response<dynamic>? response = error.response;
    if (response == null) {
      return ApiException(
        code: network,
        message: error.message ?? error.type.name,
      );
    }
    final Object? body = response.data;
    if (body is Map && body['error'] is Map) {
      final Map<dynamic, dynamic> payload =
          body['error'] as Map<dynamic, dynamic>;
      final Object? details = payload['details'];
      return ApiException(
        code: '${payload['code'] ?? unexpected}',
        message: '${payload['message'] ?? ''}',
        statusCode: response.statusCode,
        details: details is Map
            ? details.map(
                (dynamic k, dynamic v) => MapEntry<String, Object?>('$k', v),
              )
            : const <String, Object?>{},
      );
    }
    return ApiException(
      code: unexpected,
      message: 'HTTP ${response.statusCode}',
      statusCode: response.statusCode,
    );
  }

  @override
  String toString() => 'ApiException($statusCode $code: $message)';
}
