import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/auth_store.dart';
import '../core/runtime_config.dart';
import 'nm_exception.dart';

/// Mirrors `frontend/src/utils/request.js`.
///
/// Three behaviours are load-bearing and must not be "simplified":
///
/// 1. **Query parameter sanitisation.** `undefined` / `null` must be dropped,
///    but **empty strings must be preserved** — several endpoints use `""` to
///    mean "all / unrestricted".
///
/// 2. **Envelope unwrapping.** Every response is `Result<T>`; only
///    `code == 200` is success and the payload lives in `data`.
///
/// 3. **Global 401 session expiry.** When an authenticated non-`/auth/` request
///    receives HTTP 401 or envelope `code == 401`, the client clears local
///    credentials via [AuthStore.clearLoginUser] and fires [onUnauthorized]
///    once (guarded against concurrent parallel requests).
class NmClient {
  NmClient({
    Dio? dio,
    AuthStore? authStore,
    this.onUnauthorized,
  })  : _authStore = authStore ?? AuthStore.instance,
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
  final Future<void> Function()? onUnauthorized;
  bool _handlingUnauthorized = false;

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

    if (status == 401) {
      await _notifyUnauthorizedIfNeeded(path, sentToken: token);
      throw NmException(_messageOf(body) ?? '登录已过期，请重新登录');
    }

    if (status < 200 || status >= 300) {
      throw NmException(_messageOf(body) ?? 'HTTP $status');
    }

    if (body is Map && body.containsKey('code')) {
      final code = body['code'];
      if (code == 200) {
        return body['data'] as T;
      }
      if (code == 401) {
        await _notifyUnauthorizedIfNeeded(path, sentToken: token);
        throw NmException(_messageOf(body) ?? '登录已过期，请重新登录');
      }
      throw NmException(_messageOf(body) ?? '请求失败');
    }

    return body as T;
  }

  Future<void> _notifyUnauthorizedIfNeeded(
    String path, {
    required String sentToken,
  }) async {
    if (sentToken.isEmpty || _isAuthPath(path) || _handlingUnauthorized) {
      return;
    }
    _handlingUnauthorized = true;
    try {
      // 并发请求或重新登录后，若该过期令牌已被清理/替换，则忽略陈旧 401，避免重复触发登出。
      final currentToken = await _authStore.token();
      if (currentToken != sentToken) {
        return;
      }
      await _authStore.clearLoginUser();
      final cb = onUnauthorized;
      if (cb != null) {
        await cb();
      }
    } finally {
      _handlingUnauthorized = false;
    }
  }

  static bool _isAuthPath(String path) {
    final normalized = path.trim();
    return normalized == '/auth' || normalized.startsWith('/auth/');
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
    final status = response.statusCode ?? 0;
    if (status == 401) {
      await _notifyUnauthorizedIfNeeded(path, sentToken: token);
      throw NmException('登录已过期，请重新登录');
    }
    if (status < 200 || status >= 300) {
      throw NmException('HTTP $status');
    }
    final body = response.data;
    if (body == null) throw NmException('当前环境不支持流式响应');
    return response;
  }
}
