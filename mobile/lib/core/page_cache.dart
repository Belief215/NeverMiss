import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 页面数据的本地缓存。
///
/// ## 为什么需要它
///
/// 主壳层只构建当前 tab 的页面（切走即销毁），因此每次切回都会重新
/// `initState` → 重新请求。用户看到的是：统计数据从 `—` 跳成数字、
/// 列表短暂空白后再闪现。助理页尤其明显——有会话记录时切换会明显闪一下。
///
/// 这里采用**先读缓存、再后台刷新**（stale-while-revalidate）：
/// - 进入页面时**同步**从缓存取出上次的数据立刻渲染，用户看不到空白与跳变；
/// - 同时发起网络请求，成功后写入缓存并更新界面；
/// - 用户对"数据来自缓存还是网络"无感。
///
/// ## 与 H5 的关系
///
/// H5 用 `v-if` 切换、同样每次重建，但它把数据留在了组件外的 store 里；
/// Flutter 这边用持久化缓存达到同一效果，且**跨冷启动仍然有效**。
///
/// ## 隔离
///
/// 所有键都带账号前缀：同一台设备切换账号时，**不能**让 A 的数据短暂出现在
/// B 的界面上——那属于跨账号数据泄漏，即使只有一瞬。
class PageCache {
  PageCache._();

  static const _prefix = 'nm_page_cache';

  /// 账号标识。未登录时用 `anon`，仍可缓存（例如登录页自身的数据）。
  static String _scope = 'anon';

  /// 由登录态变更处调用，切换缓存作用域。
  ///
  /// 同时**清空内存缓存**，避免上一账号的内容残留到新账号的界面。
  static void setAccount(String accountId) {
    final next = accountId.isEmpty ? 'anon' : accountId;
    if (next == _scope) return;
    _scope = next;
    // `_memory` 与 `_hydrated` 必须一起清：只清内存会让 `_hydrated` 残留旧键，
    // 于是切回来后 `read` 以为已预热、直接从空内存取值，缓存等于失效。
    _memory.clear();
    _hydrated.clear();
  }

  /// 内存层。持久化读取是异步的，而首帧渲染需要同步取值，
  /// 因此首次读盘后把结果留在内存里供后续同步读取。
  static final Map<String, Object?> _memory = {};

  /// 已完成首轮读盘的键（用于区分"没缓存"与"还没读"）。
  static final Set<String> _hydrated = {};

  static String _key(String name) => '$_prefix:$_scope:$name';

  /// **同步**读取缓存。未读过盘时返回 null 并触发一次异步预热。
  ///
  /// 这是"首帧就能拿到数据"的关键：`SharedPreferences` 的读取是异步的，
  /// 若在 `initState` 里 await，首帧仍是空白。这里先返回内存值，
  /// 冷启动时的第一次调用会预热，后续切换即刻命中。
  static T? read<T>(String name) {
    final key = _key(name);
    if (_hydrated.contains(key)) {
      final value = _memory[key];
      return value is T ? value : null;
    }
    // 预热：读盘后写入内存。不在这里 await——首帧不能等。
    _hydrate(name);
    return null;
  }

  /// 预热指定缓存项到内存。
  static Future<void> warmUp(Iterable<String> names) async {
    for (final name in names) {
      await _hydrate(name);
    }
  }

  static Future<void> _hydrate(String name) async {
    final key = _key(name);
    if (_hydrated.contains(key)) return;
    // 先标记，避免并发重复读盘。
    _hydrated.add(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return;
      _memory[key] = jsonDecode(raw);
    } catch (_) {
      // 损坏的缓存视为无缓存：宁可多一次请求，也不能让页面崩在反序列化上。
      _memory.remove(key);
    }
  }

  /// 写入缓存（同时更新内存与磁盘）。
  ///
  /// 序列化失败时**只跳过缓存**，不影响主流程——缓存是优化，不是正确性依赖。
  static Future<void> write(String name, Object? value) async {
    final key = _key(name);
    if (value == null) {
      _memory.remove(key);
      _hydrated.add(key);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
      return;
    }
    try {
      final encoded = jsonEncode(value);
      // 内存与磁盘同时更新，并且**标记为已预热**：否则随后的 read 会因
      // "_hydrated 未包含该键"而去异步读盘并返回 null——刚写进去的值读不出来。
      _memory[key] = jsonDecode(encoded);
      _hydrated.add(key);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, encoded);
    } catch (_) {
      // 无法序列化的内容不缓存。
      _memory.remove(key);
    }
  }

  /// 统计当前账号在本地磁盘上的页面缓存条目数与字节大小。
  static Future<({int count, int bytes})> measure() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = '$_prefix:$_scope:';
      var count = 0;
      var bytes = 0;
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(prefix)) continue;
        final raw = prefs.getString(key);
        if (raw == null) continue;
        count++;
        bytes += utf8.encode(raw).length;
      }
      return (count: count, bytes: bytes);
    } catch (_) {
      return (count: 0, bytes: 0);
    }
  }

  /// 清空**当前账号**的页面缓存。退出登录或手动清理缓存时调用。
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = '$_prefix:$_scope:';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
    _memory.removeWhere((k, _) => k.startsWith(prefix));
    _hydrated.removeWhere((k) => k.startsWith(prefix));
  }

  /// 清空本机所有账号的页面缓存（切换服务器时调用，杜绝跨服同 accountId 缓存串读）。
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = '$_prefix:';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
    _memory.clear();
    _hydrated.clear();
    _scope = 'anon';
  }
}

/// 各页面缓存项的键名。
///
/// 集中在这里而不是散落在各页，便于一眼看清"哪些数据被缓存了"，
/// 也避免键名拼写不一致导致缓存永不命中。
abstract final class CacheKeys {
  // 首页
  static const homeTasks = 'home.tasks';
  static const homeSummary = 'home.summary';
  static const homeFiles = 'home.files';
  static const homeSchedule = 'home.schedule';

  // 洞察
  static const insightTasks = 'insights.tasks';
  static const insightStats = 'insights.stats';

  // 历史
  static const historyRows = 'history.rows';
  static const historyTotal = 'history.total';
  static const historyStats = 'history.stats';
  static const historyQuery = 'history.query';

  // 群聊
  static const groupsList = 'groups.list';
  static const groupsStats = 'groups.stats';

  // 助理
  static const assistantSessions = 'assistant.sessions';

  // 设置
  static const settingsSources = 'settings.sources';

  /// 冷启动时预热的键。只包含**首屏可见**的数据，
  /// 避免启动时做大量无谓读盘。
  static const warmUp = <String>[
    homeTasks,
    homeSummary,
    homeFiles,
    homeSchedule,
    insightTasks,
    insightStats,
    historyRows,
    historyTotal,
    historyStats,
    groupsList,
    groupsStats,
    assistantSessions,
    settingsSources,
  ];
}
