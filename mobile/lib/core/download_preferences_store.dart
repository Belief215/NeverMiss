import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'server_config_store.dart';
import 'server_url_validator.dart';

/// 下载位置偏好（本机存储，按 `originHash + accountId` 双维度隔离）。
///
/// - **跨服与跨账号隔离**：`v2:<originHash>:<accountId>`，无有效账号时读写失败；
/// - **存量零丢失升级**：默认服务器首次读不到 `v2` 键时，一次性回退读取历史
///   `v1:<accountId>` 并迁移落盘、删除旧键；切到其他自托管服务器时不误继承默认服旧键；
/// - **损坏即回退**：解析失败回退未自定义，不抛出、不伪报。
class DownloadPreferencesStore {
  DownloadPreferencesStore._();

  /// 历史 v1 前缀（仅用于默认服务器存量升级一次性回退迁移）。
  static const String keyPrefix = 'nevermiss:download-prefs:v1:';

  /// v2 跨服隔离前缀（`nevermiss:download-prefs:v2:<originHash>:<accountId>`）。
  static const String scopedKeyPrefix = 'nevermiss:download-prefs:v2:';

  /// 内存层：让首帧就能拿到值，避免设置页先显示默认值再跳变。
  static final Map<String, String?> _memory = {};

  /// 清除内存缓存（退出登录或切换服务器时调用，避免跨账号/跨服残留）。
  static void clearMemory() => _memory.clear();

  /// 历史 v1 键名（仅默认服务器迁移回退使用）。
  static String legacyKey(String? accountId) {
    final id = (accountId ?? '').trim();
    return id.isEmpty ? '' : '$keyPrefix$id';
  }

  /// 当前（或指定）服务器 + 账号的 v2 隔离键；无有效账号返回空串。
  static String scopedKey(String? accountId, {String? origin}) {
    final id = (accountId ?? '').trim();
    if (id.isEmpty) return '';
    final hash = ServerConfigStore.originHash(origin);
    return '$scopedKeyPrefix$hash:$id';
  }

  /// 读取自定义下载目录（绝对路径）；返回 null 表示未自定义。
  static Future<String?> read(String? accountId, {String? origin}) async {
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return null;

    if (_memory.containsKey(key)) return _memory[key];

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw != null) {
        final path = _decode(raw);
        _memory[key] = path;
        return path;
      }

      if (_isDefaultOrigin(origin)) {
        final oldKey = legacyKey(accountId);
        final legacyRaw = oldKey.isEmpty ? null : prefs.getString(oldKey);
        if (legacyRaw != null) {
          final path = _decode(legacyRaw);
          if (path != null) {
            await prefs.setString(key, jsonEncode({'dir': path}));
          }
          if (oldKey.isNotEmpty) {
            await prefs.remove(oldKey);
          }
          _memory[key] = path;
          return path;
        }
      }

      _memory[key] = null;
      return null;
    } catch (_) {
      _memory[key] = null;
      return null;
    }
  }

  /// 同步读取内存值（首帧用）。未预热时返回 null。
  static String? peek(String? accountId, {String? origin}) {
    final key = scopedKey(accountId, origin: origin);
    return key.isEmpty ? null : _memory[key];
  }

  /// 预热内存层（启动时调用）。
  static Future<void> warmUp(String? accountId, {String? origin}) async {
    await read(accountId, origin: origin);
  }

  /// 写入自定义目录。传 null 或空串表示**恢复默认**。
  static Future<bool> write(
    String? accountId,
    String? path, {
    String? origin,
  }) async {
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return false;

    final normalized = _normalize(path);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_isDefaultOrigin(origin)) {
        final oldKey = legacyKey(accountId);
        if (oldKey.isNotEmpty) await prefs.remove(oldKey);
      }
      if (normalized == null) {
        await prefs.remove(key);
        _memory[key] = null;
        return true;
      }
      await prefs.setString(key, jsonEncode({'dir': normalized}));
      _memory[key] = normalized;
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isDefaultOrigin(String? origin) {
    final target = origin ?? ServerConfigStore.currentBaseUrl;
    return ServerUrlValidator.isSameOrigin(
      target,
      ServerConfigStore.defaultBaseUrl,
    );
  }

  static String? _normalize(String? path) {
    final trimmed = (path ?? '').trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 兼容两种历史形状：裸字符串与 `{"dir": "..."}`。
  static String? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['dir'] is String) {
        return _normalize(decoded['dir'] as String);
      }
      if (decoded is String) return _normalize(decoded);
    } catch (_) {
      // 非 JSON：不猜测，视为未自定义。
    }
    return null;
  }
}
