import 'package:dio/dio.dart';

class AppException implements Exception {
  const AppException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  final String code;
  final String message;
  final int? statusCode;

  factory AppException.fromDio(DioException error) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final err = data['error'];
      if (err is Map<String, dynamic>) {
        return AppException(
          code: (err['code'] as String?) ?? 'API_ERROR',
          message: (err['message'] as String?) ?? 'Request failed',
          statusCode: statusCode,
        );
      }
      final dgMessage = data['err_msg'] as String?;
      final dgCode = data['err_code'] as String?;
      if (dgMessage != null && dgMessage.isNotEmpty) {
        return AppException(
          code: dgCode ?? 'DEEPGRAM_ERROR',
          message: dgMessage,
          statusCode: statusCode,
        );
      }
    } else if (data is String && data.trim().isNotEmpty && statusCode != null) {
      return AppException(
        code: 'HTTP_$statusCode',
        message: data.trim(),
        statusCode: statusCode,
      );
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return AppException(
          code: 'TIMEOUT',
          message: 'Connection timed out. Please check your network.',
          statusCode: statusCode,
        );
      case DioExceptionType.connectionError:
        return const AppException(
          code: 'NETWORK_UNAVAILABLE',
          message: 'Unable to reach Swaram servers.',
        );
      default:
        return AppException(
          code: 'HTTP_ERROR',
          message: error.message ?? 'Unexpected network error',
          statusCode: statusCode,
        );
    }
  }

  @override
  String toString() => 'AppException($code): $message';
}
