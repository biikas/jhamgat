import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

/// Backend base URL. The Android emulator reaches the host machine at 10.0.2.2.
/// Override with: flutter run --dart-define=API_BASE=http://192.168.1.10:8080
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:18080');

/// A failure the UI can explain: what happened, what was kept, the next safe step.
class ApiError implements Exception {
  final int status;
  final String code;
  final String message;
  final Map<String, dynamic> details;

  /// True when the request may or may not have reached the server (timeout after sending).
  final bool uncertain;

  ApiError(this.status, this.code, this.message, [this.details = const {}, this.uncertain = false]);

  bool get isNetwork => code == 'NETWORK';

  @override
  String toString() => message;
}

class Api {
  Api(this._tokenProvider, this._onSessionExpired);

  final String? Function() _tokenProvider;
  final void Function(String message) _onSessionExpired;

  late final Dio dio = Dio(BaseOptions(
    baseUrl: apiBase,
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 60),
    headers: {'Accept': 'application/json'},
  ))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      final t = _tokenProvider();
      if (t != null) o.headers['Authorization'] = 'Bearer $t';
      h.next(o);
    }));

  Map<String, String> get authHeaders {
    final t = _tokenProvider();
    return t == null ? {} : {'Authorization': 'Bearer $t'};
  }

  String fileUrl(dynamic id) => '$apiBase/api/files/$id';

  Future<dynamic> get(String path, [Map<String, dynamic>? query]) => _run(() => dio.get(path, queryParameters: query));

  /// A GET the server may hold open (live chat): waits up to [timeout] for the answer.
  Future<dynamic> longGet(String path, Map<String, dynamic>? query, {Duration timeout = const Duration(seconds: 40)}) =>
      _run(() => dio.get(path, queryParameters: query, options: Options(receiveTimeout: timeout)));

  Future<dynamic> post(String path, [Object? body]) => _run(() => dio.post(path, data: body ?? {}));

  Future<dynamic> put(String path, [Object? body]) => _run(() => dio.put(path, data: body ?? {}));

  Future<dynamic> patch(String path, [Object? body]) => _run(() => dio.patch(path, data: body ?? {}));

  Future<dynamic> delete(String path, [Object? body]) => _run(() => dio.delete(path, data: body));

  Future<String> getText(String path, [Map<String, dynamic>? query]) async {
    final r = await _run(() => dio.get(path, queryParameters: query, options: Options(responseType: ResponseType.plain)));
    return r.toString();
  }

  Future<Map<String, dynamic>> upload(String path, String filePath, Map<String, dynamic> fields,
      {void Function(double)? onProgress, String? contentType}) async {
    final form = FormData.fromMap({
      ...fields,
      'file': await MultipartFile.fromFile(filePath, contentType: contentType == null ? null : DioMediaType.parse(contentType)),
    });
    final r = await _run(() => dio.post(path, data: form, onSendProgress: (s, t) {
          if (t > 0 && onProgress != null) onProgress(s / t);
        }));
    return Map<String, dynamic>.from(r as Map);
  }

  Future<dynamic> _run(Future<Response> Function() call) async {
    try {
      final r = await call();
      return r.data;
    } on DioException catch (e) {
      final res = e.response;
      // ignore: avoid_print
      if (kDebugMode) print('[api] ${e.requestOptions.method} ${e.requestOptions.path} -> ${res?.statusCode} ${res?.data} ${e.type} ${e.error}');
      if (res != null) {
        final data = res.data;
        if (data is Map) {
          final code = (data['code'] ?? 'ERROR').toString();
          final err = ApiError(res.statusCode ?? 0, code, (data['message'] ?? 'Something went wrong.').toString(),
              Map<String, dynamic>.from((data['details'] as Map?) ?? {}));
          if (res.statusCode == 401) _onSessionExpired(err.message);
          throw err;
        }
        throw ApiError(res.statusCode ?? 0, 'ERROR', 'Something went wrong (${res.statusCode}). Nothing was changed; try again.');
      }
      final sent = e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout;
      throw ApiError(0, 'NETWORK',
          sent
              ? "We couldn't confirm whether that went through. Refresh to check before trying again."
              : "Can't reach Jhamgat. Check your connection; nothing you entered was lost.",
          const {}, sent);
    }
  }
}
