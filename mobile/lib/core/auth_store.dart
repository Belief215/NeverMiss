import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'page_cache.dart';
import 'preferences_store.dart';
import 'download_preferences_store.dart';

/// 登录态存储。复刻 `frontend/src/utils/runtime.js` 的存储契约。
///
/// 保留 H5 版的字段名（`accountId` / `token` / `userInfo` …），使两端在
/// 同一账号下的行为可对照；`hasLoginUser` 的三重校验（accountId + token +
/// userInfo.accountId 一致）也一并复刻，避免出现“有 token 但账号不匹配”的
/// 半登录态。
class AuthStore {
  AuthStore._();

  static final AuthStore instance = AuthStore._();

  static const _kAccountId = 'accountId';
  static const _kMobile = 'mobile';
  static const _kNickname = 'nickname';
  static const _kToken = 'token';
  static const _kTokenType = 'tokenType';
  static const _kUserId = 'userId';
  static const _kTenantId = 'tenantId';

  /// `userInfo` 在 H5 中存在 localStorage（JSON 字符串）。这里存 JSON 字符串
  /// 而非结构化对象，是为了在两端之间保持同一表示。
  static const _kUserInfo = 'userInfo';

  Map<String, dynamic> _cachedUser = const {};
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUserInfo);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) _cachedUser = decoded;
      } catch (_) {
        // 损坏的 userInfo 视为未登录，不抛异常——与 H5 的 hasLoginUser 行为一致。
        _cachedUser = const {};
      }
    }
    _loaded = true;
  }

  Future<String> token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kToken) ?? '';
  }

  Future<String> accountId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kAccountId) ?? '';
  }

  Future<Map<String, dynamic>> userInfo() async {
    await _ensureLoaded();
    return _cachedUser;
  }

  /// 与 `hasLoginUser()` 等价：三者齐备且账号一致。
  /// 已登录账号的内存副本。
  ///
  /// 供**需要在首帧同步拿到账号**的场景使用（设置页要用它取偏好缓存，
  /// 否则首帧只能拿默认值，开关会因此播放一次动画）。
  String _cachedAccountId = '';

  /// **同步**返回当前账号；未预热时为空串。
  String? get accountIdSync => _cachedAccountId.isEmpty ? null : _cachedAccountId;

  /// 预热账号到内存。应在启动时、判断登录态之后调用。
  Future<void> warmUpAccountId() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedAccountId = prefs.getString(_kAccountId) ?? '';
  }

  Future<bool> hasLoginUser() async {
    final prefs = await SharedPreferences.getInstance();
    final accountId = prefs.getString(_kAccountId) ?? '';
    final token = prefs.getString(_kToken) ?? '';
    _cachedAccountId = accountId;
    if (accountId.isEmpty || token.isEmpty) return false;
    final user = await userInfo();
    return user.isNotEmpty && '${user['accountId'] ?? ''}' == accountId;
  }

  /// 生成当前完整登录态的只读快照，供切换服务器持久化失败时无损回滚。
  Future<Map<String, dynamic>?> snapshotLoginUser() async {
    if (!await hasLoginUser()) return null;
    final prefs = await SharedPreferences.getInstance();
    final current = await userInfo();
    return <String, dynamic>{
      ...current,
      'accountId': prefs.getString(_kAccountId) ?? '${current['accountId'] ?? ''}',
      'mobile': prefs.getString(_kMobile) ?? '${current['mobile'] ?? ''}',
      'nickname': prefs.getString(_kNickname) ?? '${current['nickname'] ?? ''}',
      'token': prefs.getString(_kToken) ?? '${current['token'] ?? ''}',
      'tokenType': prefs.getString(_kTokenType) ?? '${current['tokenType'] ?? 'Bearer'}',
    };
  }

  /// 保存登录结果。对应 `saveLoginUser()`：accountId 缺失即视为无效响应。
  Future<bool> saveLoginUser(Map<String, dynamic> user) async {
    final accountId = '${user['accountId'] ?? ''}';
    if (accountId.isEmpty) return false;

    final platformIdentities =
        (user['platformIdentities'] as List?) ?? const <dynamic>[];

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserId);
    await prefs.remove(_kTenantId);
    await prefs.setString(_kAccountId, accountId);
    await prefs.setString(_kMobile, '${user['mobile'] ?? ''}');
    await prefs.setString(_kNickname, '${user['nickname'] ?? ''}');
    await prefs.setString(_kToken, '${user['token'] ?? ''}');
    await prefs.setString(_kTokenType, '${user['tokenType'] ?? 'Bearer'}');
    await prefs.setStringList(
      'platformIdentities',
      platformIdentities.map((e) => jsonEncode(e)).toList(),
    );

    final merged = <String, dynamic>{
      ...user,
      'accountId': accountId,
      'platformIdentities': platformIdentities,
    };
    await prefs.setString(_kUserInfo, jsonEncode(merged));
    _cachedUser = merged;
    _cachedAccountId = accountId;
    _loaded = true;
    // 切换页面缓存作用域。**在 AuthStore 内部挂钩**而不是调用方各自处理，
    // 这样所有登录路径都自动生效，不会漏——漏掉的后果是上一账号的数据
    // 短暂出现在新账号界面上（跨账号数据泄漏）。
    PageCache.setAccount(accountId);
    return true;
  }

  /// 仅测试用：重置内存缓存以模拟进程冷重启重新读盘。
  void clearMemoryForTest() {
    _cachedUser = const {};
    _cachedAccountId = '';
    _loaded = false;
  }

  Future<void> clearLoginUser() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      _kAccountId,
      _kUserId,
      _kTenantId,
      _kMobile,
      _kNickname,
      _kToken,
      _kTokenType,
      'platformIdentities',
      _kUserInfo,
    ]) {
      await prefs.remove(key);
    }
    _cachedUser = const {};
    _cachedAccountId = '';
    _loaded = true;
    // 退出登录：清空当前账号的页面缓存与偏好内存缓存，并切回匿名作用域。
    // 云端记录会被保留（这与缓存无关），但本机不应留下可见数据。
    await PageCache.clear();
    PageCache.setAccount('');
    PreferencesStore.clearMemory();
    // 下载位置偏好同理：内存里不能留下上一账号的目录。
    DownloadPreferencesStore.clearMemory();
  }
}
