import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'server_url_validator.dart';

/// 服务器健康检查结果（仅手动触发，不自动修改当前生效地址）。
class ServerHealthResult {
  const ServerHealthResult({
    required this.ok,
    required this.message,
    this.normalizedOrigin,
    this.statusCode,
  });

  /// 仅当 HTTP 200 且响应体 JSON 含 `status == "UP"` 时为 true。
  final bool ok;

  /// 面向用户的可读结果说明（连通时仅表述「已连通」，不夸大承诺业务身份）。
  final String message;

  /// 校验通过后的规范化 origin。
  final String? normalizedOrigin;

  /// 服务端返回的 HTTP 状态码（网络层失败或本地校验拦截时为 null）。
  final int? statusCode;
}

/// 独立短超时服务器健康探针（`GET <origin>/actuator/health`）。
///
/// 安全约束：
/// - 独立 `Dio` 实例，不挂业务拦截器，**不带 `Authorization` 或 `Cookie`**；
/// - `followRedirects: false` 禁止跟随任何重定向；
/// - 限制响应体上限为 64 KB（65536 字节），防异常/恶意响应撑爆内存；
/// - 永不配置 `badCertificateCallback`（严禁忽略 TLS 证书错误）；
/// - 仅在用户主动触发时调用，不做后台自动探测。
abstract final class ServerHealthChecker {
  static const int maxResponseBytes = 64 * 1024;
  static const Duration defaultTimeout = Duration(seconds: 4);

  static Future<ServerHealthResult> check(
    String candidateUrl, {
    Dio? probeDio,
    Duration timeout = defaultTimeout,
  }) async {
    final String normalized;
    try {
      normalized = ServerUrlValidator.validateOrigin(candidateUrl);
    } on ServerUrlException catch (e) {
      return ServerHealthResult(ok: false, message: e.message);
    }

    final ownsDio = probeDio == null;
    final dio = probeDio ??
        Dio(
          BaseOptions(
            connectTimeout: timeout,
            receiveTimeout: timeout,
            sendTimeout: timeout,
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );

    try {
      final response = await dio.get<ResponseBody>(
        '$normalized/actuator/health',
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          validateStatus: (_) => true,
          // 显式只声明 Accept，严禁附带 Authorization / Cookie。
          headers: const {'Accept': 'application/json'},
        ),
      );

      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        return ServerHealthResult(
          ok: false,
          normalizedOrigin: normalized,
          statusCode: status,
          message: '服务器返回重定向（HTTP $status），已拦截',
        );
      }
      if (status != 200) {
        return ServerHealthResult(
          ok: false,
          normalizedOrigin: normalized,
          statusCode: status,
          message: '连接失败（HTTP $status）',
        );
      }

      final declaredLength = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      if (declaredLength != null && declaredLength > maxResponseBytes) {
        return ServerHealthResult(
          ok: false,
          normalizedOrigin: normalized,
          statusCode: status,
          message: '健康检查响应体超过 64 KB 上限',
        );
      }

      final body = response.data;
      if (body == null) {
        return ServerHealthResult(
          ok: false,
          normalizedOrigin: normalized,
          statusCode: status,
          message: '健康检查返回空响应',
        );
      }

      final buffer = BytesBuilder(copy: false);
      var totalBytes = 0;
      await for (final chunk in body.stream.timeout(timeout)) {
        totalBytes += chunk.length;
        if (totalBytes > maxResponseBytes) {
          return ServerHealthResult(
            ok: false,
            normalizedOrigin: normalized,
            statusCode: status,
            message: '健康检查响应体超过 64 KB 上限',
          );
        }
        buffer.add(chunk);
      }

      final decoded = _decodeJsonMap(buffer.takeBytes());
      if (decoded != null && decoded['status'] == 'UP') {
        return ServerHealthResult(
          ok: true,
          normalizedOrigin: normalized,
          statusCode: status,
          message: '已连通',
        );
      }

      return ServerHealthResult(
        ok: false,
        normalizedOrigin: normalized,
        statusCode: status,
        message: '服务未就绪（响应未包含 status=UP）',
      );
    } on TimeoutException {
      return ServerHealthResult(
        ok: false,
        normalizedOrigin: normalized,
        message: '连接超时，请检查服务器地址与端口',
      );
    } on DioException catch (e) {
      return ServerHealthResult(
        ok: false,
        normalizedOrigin: normalized,
        message: _describeProbeError(e),
      );
    } catch (_) {
      return ServerHealthResult(
        ok: false,
        normalizedOrigin: normalized,
        message: '连接测试失败，请检查地址与网络',
      );
    } finally {
      if (ownsDio) {
        dio.close(force: true);
      }
    }
  }

  static Map<String, dynamic>? _decodeJsonMap(Uint8List bytes) {
    try {
      final text = utf8.decode(bytes);
      final parsed = jsonDecode(text);
      return parsed is Map<String, dynamic> ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  static String _describeProbeError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '连接超时，请检查服务器地址与端口';
      case DioExceptionType.badCertificate:
        return 'TLS 证书校验失败，请检查服务器 HTTPS 证书';
      case DioExceptionType.connectionError:
        return '无法连接到服务器';
      default:
        return '连接测试失败，请检查服务器地址';
    }
  }
}
