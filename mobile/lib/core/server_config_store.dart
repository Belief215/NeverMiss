import 'package:shared_preferences/shared_preferences.dart';

import 'runtime_config.dart';
import 'server_url_validator.dart';

/// 本机自定义服务器地址持久化存储（设备级，不绑定账号）。
///
/// 职责边界：
/// - 启动阶段调用 [warmUp] 预热磁盘值到内存，保证同步读取 [currentBaseUrl]；
/// - 未配置自定义地址（或磁盘值异常损坏）时安全回退至编译期 [RuntimeConfig.apiBaseUrl]；
/// - [save] 先经 [ServerUrlValidator.validateOrigin] 严格校验并规范化 origin 再落盘；
/// - [reset] 清除自定义覆盖并恢复编译期默认地址。
class ServerConfigStore {
  ServerConfigStore._();

  /// SharedPreferences 持久化键。
  static const String storageKey = 'nm_server_base_url';

  static String? _customBaseUrl;

  /// 编译期默认地址（经规范化；若编译参数本身非法则回退本地默认地址）。
  static String get defaultBaseUrl {
    try {
      return ServerUrlValidator.validateOrigin(RuntimeConfig.apiBaseUrl);
    } on ServerUrlException {
      return 'http://127.0.0.1:8080';
    }
  }

  /// 当前生效的规范化服务器 origin。
  static String get currentBaseUrl => _customBaseUrl ?? defaultBaseUrl;

  /// 当前是否使用了用户自定义服务器地址。
  static bool get isCustom => _customBaseUrl != null;

  /// 当前生效地址是否为明文 `http://`。
  static bool get isCleartext =>
      ServerUrlValidator.isCleartextOrigin(currentBaseUrl);

  /// 启动预热：从磁盘读取已保存的自定义地址；若损坏或不满足当前护栏则清理回退默认。
  static Future<String> warmUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(storageKey);
      if (stored == null || stored.trim().isEmpty) {
        _customBaseUrl = null;
        return currentBaseUrl;
      }
      try {
        final normalized = ServerUrlValidator.validateOrigin(stored);
        _customBaseUrl = normalized;
        if (normalized != stored) {
          await prefs.setString(storageKey, normalized);
        }
      } on ServerUrlException {
        _customBaseUrl = null;
        await prefs.remove(storageKey);
      }
    } catch (_) {
      _customBaseUrl = null;
    }
    return currentBaseUrl;
  }

  /// 校验并持久化自定义服务器地址，返回规范化后的 origin。
  ///
  /// 地址非法时抛出 [ServerUrlException] 且不改动既有配置。
  static Future<String> save(String rawUrl) async {
    final normalized = ServerUrlValidator.validateOrigin(rawUrl);
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(storageKey, normalized);
    if (!ok) {
      throw const ServerUrlException('保存服务器地址失败，请重试');
    }
    _customBaseUrl = normalized;
    return normalized;
  }

  /// 清除自定义地址并恢复编译期默认地址，返回恢复后的 origin。
  static Future<String> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
    _customBaseUrl = null;
    return currentBaseUrl;
  }

  /// 比对任意地址与当前生效地址是否为同一服务器（按规范化 origin 比对）。
  static bool isSameAsCurrent(String rawUrl) =>
      ServerUrlValidator.isSameOrigin(rawUrl, currentBaseUrl);

  /// 仅测试用：重置内存态，强制下一次 [warmUp] 重读磁盘。
  static void clearMemory() {
    _customBaseUrl = null;
  }
}
