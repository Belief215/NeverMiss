import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/auth_store.dart';
import 'nm_exception.dart';
import 'server_config_store.dart';
import 'server_health_checker.dart';
import 'server_url_validator.dart';

export 'server_health_checker.dart' show ServerHealthResult;
export 'server_url_validator.dart' show ServerUrlException, ServerUrlValidator;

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
        _dio = _configureDio(dio);

  static Dio _configureDio(Dio? injected) {
    if (injected == null) {
      return Dio(
        BaseOptions(
          baseUrl: ServerConfigStore.currentBaseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 30),
          followRedirects: false,
          headers: const {'Content-Type': 'application/json'},
          // We inspect status ourselves so non-2xx can carry the server's
          // own `msg` instead of a generic Dio error string.
          validateStatus: (_) => true,
        ),
      );
    }
    if (injected.options.baseUrl.isEmpty) {
      injected.options.baseUrl = ServerConfigStore.currentBaseUrl;
    }
    injected.options.followRedirects = false;
    return injected;
  }

  final Dio _dio;
  final AuthStore _authStore;
  final Future<void> Function()? onUnauthorized;
  bool _handlingUnauthorized = false;
  CancelToken _sessionCancelToken = CancelToken();

  /// 当前生效的服务器根地址（`baseUrl`）。
  String get baseUrl => _dio.options.baseUrl;

  /// 更新当前客户端目标服务器地址（经方案 A 护栏校验并规范化，
  /// 同时对普通 [request] 与流式 [stream] 立即生效）。
  String setBaseUrl(String rawUrl) {
    final normalized = ServerUrlValidator.validateOrigin(rawUrl);
    _dio.options.baseUrl = normalized;
    return normalized;
  }

  /// 取消当前会话所有在途请求与 SSE 流，并生成新的会话令牌（供切服前调用）。
  void cancelActiveRequests([String reason = 'server_changed']) {
    if (!_sessionCancelToken.isCancelled) {
      _sessionCancelToken.cancel(reason);
    }
    _sessionCancelToken = CancelToken();
  }

  /// 将调用方令牌与会话级令牌合并，确保切服时即便调用方自带 CancelToken 也能立即中断。
  CancelToken _bindCancelToken(CancelToken? caller) {
    if (caller == null) return _sessionCancelToken;
    final combined = CancelToken();
    void link(CancelToken source) {
      if (source.isCancelled) {
        if (!combined.isCancelled) combined.cancel(source.cancelError?.error);
        return;
      }
      source.whenCancel.then((err) {
        if (!combined.isCancelled) combined.cancel(err.error);
      });
    }

    link(caller);
    link(_sessionCancelToken);
    return combined;
  }

  /// 手动探测候选服务器 `/actuator/health` 连通性（独立短超时、无凭据、不改当前地址）。
  static Future<ServerHealthResult> checkHealth(
    String candidateUrl, {
    Dio? probeDio,
    Duration timeout = ServerHealthChecker.defaultTimeout,
  }) =>
      ServerHealthChecker.check(
        candidateUrl,
        probeDio: probeDio,
        timeout: timeout,
      );

  static final RegExp _schemeLikePath = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');

  /// 出站前统一校验实际目标 URL（拦截被篡改的 `baseUrl` 或绝对地址绕过）。
  void _assertOutboundAllowed(String path) {
    final trimmedPath = path.trim();
    try {
      if (_schemeLikePath.hasMatch(trimmedPath) ||
          trimmedPath.startsWith('//')) {
        ServerUrlValidator.validateOutboundUrl(trimmedPath);
        return;
      }
      final origin = ServerUrlValidator.validateOrigin(_dio.options.baseUrl);
      final normalizedPath =
          trimmedPath.startsWith('/') ? trimmedPath : '/$trimmedPath';
      ServerUrlValidator.validateOutboundUrl('$origin$normalizedPath');
    } on ServerUrlException catch (e) {
      throw NmException(e.message);
    }
  }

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
    CancelToken? cancelToken,
  }) async {
    _assertOutboundAllowed(path);
    final token = await _authStore.token();
    final isGet = method.toUpperCase() == 'GET';

    final Response<dynamic> response;
    try {
      response = await _dio.request<dynamic>(
        path,
        queryParameters: isGet ? sanitizeQuery(params) : null,
        data: isGet ? null : data,
        cancelToken: _bindCancelToken(cancelToken),
        options: Options(
          method: method.toUpperCase(),
          followRedirects: false,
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

    if (status >= 300 && status < 400) {
      throw NmException('服务器返回重定向（HTTP $status），已拦截');
    }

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
      case DioExceptionType.badCertificate:
        return 'TLS 证书校验失败，请检查服务器 HTTPS 证书';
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
    _assertOutboundAllowed(path);
    final token = await _authStore.token();
    final Response<ResponseBody> response;
    try {
      response = await _dio.post<ResponseBody>(
        path,
        data: jsonEncode(data),
        cancelToken: _bindCancelToken(cancelToken),
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          headers: {
            'Accept': 'text/event-stream',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      throw NmException(_describeDioError(e));
    }
    final status = response.statusCode ?? 0;
    if (status == 401) {
      await _notifyUnauthorizedIfNeeded(path, sentToken: token);
      throw NmException('登录已过期，请重新登录');
    }
    if (status >= 300 && status < 400) {
      throw NmException('服务器返回重定向（HTTP $status），已拦截');
    }
    if (status < 200 || status >= 300) {
      throw NmException('HTTP $status');
    }
    final body = response.data;
    if (body == null) throw NmException('当前环境不支持流式响应');
    return response;
  }
}
