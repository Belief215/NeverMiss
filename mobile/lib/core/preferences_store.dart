import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'server_config_store.dart';
import 'server_url_validator.dart';

/// 本机展示偏好。复刻已下线的 H5 `utils/preferences.js`。
///
/// 四条约束在这里逐条落地：
/// - **仅本机**，不宣称跨端同步；
/// - **按服务器 origin 哈希 + 账号双维度隔离**（`v2:<originHash>:<accountId>`），
///   防止跨服同 `accountId` 互相串偏好；无有效账号时返回失败，绝不落共享 key；
/// - **存量零丢失升级**：在默认服务器下首次读取缺失 `v2` 键时，一次性回退读取
///   旧键 `v1:<accountId>` 并迁移落盘，随后清理旧键；
/// - **严格布尔 + 字段独立**：只接受真正的 bool；一个字段损坏不影响另一个；
///   写入时先合并现值，禁止改第二个开关时丢掉第一个。
class PreferencesStore {
  PreferencesStore._();

  /// 历史 v1 前缀（仅用于默认服务器存量升级一次性回退迁移）。
  static const String keyPrefix = 'nevermiss:preferences:v1:';

  /// v2 跨服隔离前缀（`nevermiss:preferences:v2:<originHash>:<accountId>`）。
  static const String scopedKeyPrefix = 'nevermiss:preferences:v2:';

  static const Map<String, bool> defaults = {
    'expandThinkingWhileStreaming': true,
    'expandInsightReasoningByDefault': false,
    'expandDailySummaryByDefault': false,
  };

  /// 白名单：只读写这些字段，避免脏数据进入存储。
  static List<String> get booleanFields => defaults.keys.toList(growable: false);

  /// 内存层：让**首帧**就能拿到真实偏好，消除 Switch 重播动画。
  static final Map<String, Map<String, bool>> _memory = {};

  /// 启动时预热某账号在当前（或指定）服务器下的偏好到内存。
  static Future<void> warmUp(String? accountId, {String? origin}) async {
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return;
    _memory[key] = await _readFromDisk(accountId, origin: origin);
  }

  /// **同步**读取已预热的偏好；未预热时返回 null（调用方回退到默认值）。
  static Map<String, bool>? peek(String? accountId, {String? origin}) {
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return null;
    final cached = _memory[key];
    return cached == null ? null : Map<String, bool>.from(cached);
  }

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

  static Future<Map<String, bool>> read(
    String? accountId, {
    String? origin,
  }) async {
    final result = await _readFromDisk(accountId, origin: origin);
    final key = scopedKey(accountId, origin: origin);
    if (key.isNotEmpty) _memory[key] = result;
    return Map<String, bool>.from(result);
  }

  static Future<Map<String, bool>> _readFromDisk(
    String? accountId, {
    String? origin,
  }) async {
    final result = Map<String, bool>.from(defaults);
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return result;

    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(key);
    var migratedFromLegacy = false;

    if (raw == null && _isDefaultOrigin(origin)) {
      final oldKey = legacyKey(accountId);
      final legacyRaw = oldKey.isEmpty ? null : prefs.getString(oldKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        raw = legacyRaw;
        migratedFromLegacy = true;
      }
    }

    if (raw != null && raw.isNotEmpty) {
      _parseInto(raw, result);
    }

    if (migratedFromLegacy) {
      final oldKey = legacyKey(accountId);
      await prefs.setString(key, jsonEncode(result));
      if (oldKey.isNotEmpty) {
        await prefs.remove(oldKey);
      }
    }

    return result;
  }

  static void _parseInto(String raw, Map<String, bool> target) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      // 逐字段独立判断：坏字段不牵连好字段。
      for (final field in booleanFields) {
        final value = decoded[field];
        if (value is bool) target[field] = value;
      }
    } catch (_) {
      // 损坏的数据回退默认值，不抛出、不伪报。
    }
  }

  static bool _isDefaultOrigin(String? origin) {
    final target = origin ?? ServerConfigStore.currentBaseUrl;
    return ServerUrlValidator.isSameOrigin(
      target,
      ServerConfigStore.defaultBaseUrl,
    );
  }

  /// 合并写入。返回是否成功，供调用方回滚 UI——不伪报成功。
  static Future<bool> write(
    String? accountId,
    Map<String, bool> patch, {
    String? origin,
  }) async {
    final key = scopedKey(accountId, origin: origin);
    if (key.isEmpty) return false;

    try {
      final current = await read(accountId, origin: origin);
      final next = Map<String, bool>.from(current);
      for (final field in booleanFields) {
        final value = patch[field];
        if (value is bool) next[field] = value;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(next));
      if (_isDefaultOrigin(origin)) {
        final oldKey = legacyKey(accountId);
        if (oldKey.isNotEmpty) await prefs.remove(oldKey);
      }
      _memory[key] = Map<String, bool>.from(next);
      return true;
    } catch (_) {
      return false;
    }
  }
}
