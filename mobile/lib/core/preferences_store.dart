import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 本机展示偏好。复刻已下线的 H5 `utils/preferences.js`。
///
/// 三条约束在这里逐条落地：
/// - **仅本机**，不宣称跨端同步；key 含 accountId。
/// - **按账号隔离**：无有效账号时返回失败，绝不落共享 key，
///   否则 A 账号的偏好会泄漏给 B 账号。
/// - **严格布尔 + 字段独立**：只接受真正的 bool；一个字段损坏不影响另一个；
///   写入时先合并现值，禁止改第二个开关时丢掉第一个。
class PreferencesStore {
  PreferencesStore._();

  static const String keyPrefix = 'nevermiss:preferences:v1:';

  static const Map<String, bool> defaults = {
    'expandThinkingWhileStreaming': true,
    'expandInsightReasoningByDefault': false,
  };

  /// 白名单：只读写这些字段，避免脏数据进入存储。
  static List<String> get booleanFields => defaults.keys.toList(growable: false);

  /// 内存层：让**首帧**就能拿到真实偏好。
  ///
  /// `read()` 是异步的（要读 SharedPreferences），而设置页首帧就只能拿到
  /// 默认值——等真实值到达后 `setState`，开关的值与首帧不同，
  /// **Switch 会因此播放一次滑动动画**，且每次进入页面都重播。
  ///
  /// 这里用内存缓存把"首次读盘"提前到启动阶段（见 [warmUp]），
  /// 使页面首帧即为真实值，从根上消除该动画；而不是去禁用开关动画
  /// （那会让用户手动切换时也失去反馈）。
  static final Map<String, Map<String, bool>> _memory = {};

  /// 启动时预热某账号的偏好到内存。
  static Future<void> warmUp(String? accountId) async {
    final key = scopedKey(accountId);
    if (key.isEmpty) return;
    _memory[key] = await _readFromDisk(accountId);
  }

  /// **同步**读取已预热的偏好；未预热时返回 null（调用方回退到默认值）。
  ///
  /// 返回 null 与返回默认值是两种语义：前者表示"还不知道"，
  /// 后者表示"读到了，就是默认值"。调用方据此决定是否等异步结果。
  static Map<String, bool>? peek(String? accountId) {
    final key = scopedKey(accountId);
    if (key.isEmpty) return null;
    final cached = _memory[key];
    return cached == null ? null : Map<String, bool>.from(cached);
  }

  /// 清除内存缓存（退出登录时调用，避免跨账号残留）。
  static void clearMemory() => _memory.clear();

  /// 无有效账号返回空串——调用方据此拒绝读写，而不是落到共享 key。
  static String scopedKey(String? accountId) {
    final id = (accountId ?? '').trim();
    return id.isEmpty ? '' : '$keyPrefix$id';
  }

  static Future<Map<String, bool>> read(String? accountId) async {
    final result = await _readFromDisk(accountId);
    // 顺便更新内存缓存，使后续 peek 能拿到最新值。
    final key = scopedKey(accountId);
    if (key.isNotEmpty) _memory[key] = result;
    return Map<String, bool>.from(result);
  }

  static Future<Map<String, bool>> _readFromDisk(String? accountId) async {
    final result = Map<String, bool>.from(defaults);
    final key = scopedKey(accountId);
    if (key.isEmpty) return result;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return result;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return result;
      // 逐字段独立判断：坏字段不牵连好字段。
      for (final field in booleanFields) {
        final value = decoded[field];
        if (value is bool) result[field] = value;
      }
    } catch (_) {
      // 损坏的数据回退默认值，不抛出、不伪报。
    }
    return result;
  }

  /// 合并写入。返回是否成功，供调用方回滚 UI——不伪报成功。
  static Future<bool> write(String? accountId, Map<String, bool> patch) async {
    final key = scopedKey(accountId);
    if (key.isEmpty) return false;

    try {
      final current = await read(accountId);
      final next = Map<String, bool>.from(current);
      for (final field in booleanFields) {
        final value = patch[field];
        if (value is bool) next[field] = value;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(next));
      // 内存同步更新，避免切换后 peek 拿到旧值。
      _memory[key] = Map<String, bool>.from(next);
      return true;
    } catch (_) {
      return false;
    }
  }
}
