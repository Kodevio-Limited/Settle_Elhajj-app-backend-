import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_env.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Thin Dio wrapper around the Settle REST API.
class ApiClient {
  ApiClient({Dio? dio, String? baseUrl}) {
    _dio = dio ??
        Dio(BaseOptions(
          baseUrl: baseUrl ?? AppEnv.apiBaseUrl,
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 12),
          sendTimeout: const Duration(seconds: 12),
          headers: {'Accept': 'application/json'},
          contentType: 'application/json',
        ));
  }

  late final Dio _dio;
  String? token;

  Map<String, dynamic> get _authHeaders =>
      token == null || token!.isEmpty ? const {} : {'Authorization': 'Token $token'};

  Never _throwFor(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String message = 'Something went wrong. Please try again.';
    if (data is Map && data['detail'] != null) {
      message = data['detail'].toString();
    } else if (data is Map && data['error'] != null) {
      message = data['error'].toString();
    } else if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      message = 'That took too long. Check your connection and try again.';
    } else if (e.type == DioExceptionType.connectionError) {
      message = "Couldn't reach Settle. Check your connection and try again.";
    } else if (status == 401) {
      message = 'Please sign in again.';
    } else if (status == 404) {
      message = 'We could not find that content.';
    }
    throw ApiException(message, statusCode: status);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get(path, queryParameters: query, options: Options(headers: _authHeaders));
      return res.data;
    } on DioException catch (e) {
      _throwFor(e);
    }
  }

  Future<dynamic> post(String path, {Object? data}) async {
    try {
      final res = await _dio.post(path, data: data, options: Options(headers: _authHeaders));
      return res.data;
    } on DioException catch (e) {
      _throwFor(e);
    }
  }

  Future<dynamic> patch(String path, {Object? data}) async {
    try {
      final res = await _dio.patch(path, data: data, options: Options(headers: _authHeaders));
      return res.data;
    } on DioException catch (e) {
      _throwFor(e);
    }
  }

  Future<List<int>> getBytes(String path) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        options: Options(headers: _authHeaders, responseType: ResponseType.bytes),
      );
      return res.data ?? const <int>[];
    } on DioException catch (e) {
      _throwFor(e);
    }
  }

  Future<dynamic> delete(String path) async {
    try {
      final res = await _dio.delete(path, options: Options(headers: _authHeaders));
      return res.data;
    } on DioException catch (e) {
      _throwFor(e);
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
