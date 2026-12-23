import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/auth_store.dart';
import '../core/runtime_config.dart';
import 'nm_exception.dart';

/// Mirrors `frontend/src/utils/request.js`.
///
/// Two behaviours are load-bearing and must not be "simplified":
///
/// 1. **Query parameter sanitisation.** `undefined` / `null` must be dropped,
///    but **empty strings must be preserved** — several endpoints use `""` to
///    mean "all / unrestricted". Historically the H5 client sent the literal
///    string `"undefined"` for unset dates, and the backend failed to parse it
///    as `LocalDate`, taking the whole History page down. Dio already skips
///    nulls, so the real risk here is accidentally dropping empty strings.
///
/// 2. **Envelope unwrapping.** Every response is `Result<T>`; only
///    `code == 200` is success and the payload lives in `data`.
class NmClient {
  NmClient({Dio? dio, AuthStore? authStore})
      : _authStore = authStore ?? AuthStore.instance,
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: RuntimeConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {'Content-Type': 'application/json'},
              // We inspect status ourselves so non-2xx can carry the server's
              // own `msg` instead of a generic Dio error string.
              validateStatus: (_) => true,
            ));

  final Dio _dio;
  final AuthStore _authStore;

  /// Drops null (and, defensively, the literal strings "null"/"undefined"
  /// produced by buggy callers) while keeping empty strings and zero.
  static Map<String, dynamic> sanitizeQuery(Map<String, dynamic>? params) {
    final out = <String, dynamic>{};
    if (params == null) return out;
    params.forEach((key, value) {
      if (value == null) return;
      // Keep "" and 0: they are meaningful. Only reject the stringified
      // sentinels that caused the historical History page failure.
      if (value is String && (value == 'undefined' || value == 'null')) return;
      out[key] = value;
    });
    return out;
  }

  Future<T> request<T>(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? params,
    Object? data,
    Map<String, String>? headers,
  }) async {
    final token = await _authStore.token();
    final isGet = method.toUpperCase() == 'GET';

    final Response<dynamic> response;
    try {
      response = await _dio.request<dynamic>(
        path,
        queryParameters: isGet ? sanitizeQuery(params) : null,
        data: isGet ? null : data,
        options: Options(
          method: method.toUpperCase(),
          headers: {
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            ...?headers,
          },
        ),
      );
    } on DioException catch (e) {
      throw NmException(_describeDioError(e));
    }

    final status = response.statusCode ?? 0;
    final body = response.data;

    if (status < 200 || status >= 300) {
      throw NmException(_messageOf(body) ?? 'HTTP $status');
    }

    if (body is Map && body.containsKey('code')) {
      final code = body['code'];
      if (code == 200) {
        return body['data'] as T;
      }
      throw NmException(_messageOf(body) ?? '请求失败');
    }

    return body as T;
  }

  static String? _messageOf(Object? body) {
    if (body is Map) {
      final msg = body['msg'] ?? body['message'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    return null;
  }

  static String _describeDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '请求超时，请检查网络';
      case DioExceptionType.connectionError:
        return '无法连接到服务器';
      default:
        // Server-authored text (if any) beats a generic message.
        final server = _messageOf(e.response?.data);
        return server ?? (e.message ?? '网络请求失败');
    }
  }

  /// Raw streaming request (no envelope handling) — used by the SSE assistant.
  Future<Response<ResponseBody>> stream(
    String path, {
    required Object data,
    CancelToken? cancelToken,
  }) async {
    final token = await _authStore.token();
    final response = await _dio.post<ResponseBody>(
      path,
      data: jsonEncode(data),
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {
          'Accept': 'text/event-stream',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        validateStatus: (_) => true,
      ),
    );
    if ((response.statusCode ?? 0) < 200 || (response.statusCode ?? 0) >= 300) {
      throw NmException('HTTP ${response.statusCode}');
    }
    final body = response.data;
    if (body == null) throw NmException('当前环境不支持流式响应');
    return response;
  }
}
