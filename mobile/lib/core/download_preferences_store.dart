import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 下载位置偏好。
///
/// **为什么不复用 `PreferencesStore`**：那个 store 的契约是
/// `Map<String, bool>` + `booleanFields` 白名单，只收布尔。下载位置是**字符串**，
/// 强行塞进去要么绕开白名单（破坏它"脏数据进不来"的保证），要么把类型放宽成
/// `Object`（让既有布尔字段失去类型保护）。因此这里单开一个存储，
/// 但**沿用同一套语义**：
///
/// - **按账号隔离**：key 含 accountId，无有效账号时读写一律失败，
///   绝不落共享 key——否则 A 的下载位置会泄漏成 B 的。
/// - **仅本机**：不宣称跨端同步（与展示偏好一致）。
/// - **损坏即回退**：解析失败时回退默认值，不抛出、不伪报。
class DownloadPreferencesStore {
  DownloadPreferencesStore._();

  static const String keyPrefix = 'nevermiss:download-prefs:v1:';

  /// 内存层：让首帧就能拿到值，避免设置页先显示默认值再跳变。
  static final Map<String, String?> _memory = {};

  /// 清除内存缓存（退出登录时调用，避免跨账号残留）。
  static void clearMemory() => _memory.clear();

  /// 无有效账号返回空串——调用方据此拒绝读写。
  static String scopedKey(String? accountId) {
    final id = (accountId ?? '').trim();
    return id.isEmpty ? '' : '$keyPrefix$id';
  }

  /// 读取自定义下载目录（绝对路径）。
  ///
  /// 返回 null 表示**用户未自定义**，调用方应使用默认目录
  /// （见 `DownloadLocation.defaultDirectory`）。
  static Future<String?> read(String? accountId) async {
    final key = scopedKey(accountId);
    if (key.isEmpty) return null;

    if (_memory.containsKey(key)) return _memory[key];

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      final path = _decode(raw);
      _memory[key] = path;
      return path;
    } catch (_) {
      // 读盘失败视为"未自定义"，不影响下载本身。
      _memory[key] = null;
      return null;
    }
  }

  /// 同步读取内存值（首帧用）。未预热时返回 null。
  static String? peek(String? accountId) {
    final key = scopedKey(accountId);
    return key.isEmpty ? null : _memory[key];
  }

  /// 预热内存层（启动时调用）。
  static Future<void> warmUp(String? accountId) async {
    await read(accountId);
  }

  /// 写入自定义目录。传 null 或空串表示**恢复默认**。
  ///
  /// 返回是否成功——调用方据此回滚 UI，不伪报成功。
  static Future<bool> write(String? accountId, String? path) async {
    final key = scopedKey(accountId);
    // 无账号时拒绝写入：落到共享 key 会让偏好跨账号串。
    if (key.isEmpty) return false;

    final normalized = _normalize(path);
    try {
      final prefs = await SharedPreferences.getInstance();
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

  static String? _normalize(String? path) {
    final trimmed = (path ?? '').trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 兼容两种历史形状：裸字符串与 `{"dir": "..."}`。
  /// 认不出来就当未自定义——宁可多一次选择，也不要用一个来路不明的路径去写盘。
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
