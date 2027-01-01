import 'dart:convert';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../errors/app_exception.dart';
import '../storage/secure_session_storage.dart';

class ApiClient {
  ApiClient(this._storage, {Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: AppConfig.apiTimeout,
                receiveTimeout: AppConfig.apiTimeout,
                sendTimeout: AppConfig.apiTimeout,
                headers: {'Content-Type': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.followRedirects = false;
          if (options.extra['sessionResolved'] != true) {
            final session = await _storage.readSession();
            if (session != null && session.token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer ${session.token}';
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  final SecureSessionStorage _storage;
  final Dio _dio;
  final _pendingGets = <String, Future<Map<String, dynamic>>>{};

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: data);
      _pendingGets.clear();
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final session = await _storage.readSession();
    final keys = queryParameters?.keys.toList() ?? <String>[];
    keys.sort();
    // Coalesce only simultaneous reads for the same account. No stale response cache.
    final key = jsonEncode([
      session?.token,
      path,
      {for (final key in keys) key: queryParameters![key]},
    ]);
    final pending = _pendingGets[key];
    if (pending != null) return pending;
    final request = _get(path,
        queryParameters: queryParameters, sessionToken: session?.token);
    _pendingGets[key] = request;
    try {
      return await request;
    } finally {
      if (identical(_pendingGets[key], request)) {
        _pendingGets.remove(key);
      }
    }
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, dynamic>? queryParameters,
    String? sessionToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: queryParameters,
        options: Options(
          extra: {'sessionResolved': true},
          headers: {
            if (sessionToken != null && sessionToken.isNotEmpty)
              'Authorization': 'Bearer $sessionToken',
          },
        ),
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(path, data: data);
      _pendingGets.clear();
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> delete(String path) async {
    try {
      final response = await _dio.delete<Map<String, dynamic>>(path);
      _pendingGets.clear();
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }
}
