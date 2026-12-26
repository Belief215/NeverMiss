import 'package:flutter/painting.dart';

import 'auth_store.dart';
import 'download_preferences_store.dart';
import 'download_service.dart';
import 'nm_client.dart';
import 'page_cache.dart';
import 'preferences_store.dart';
import 'server_config_store.dart';

/// 切换服务器结果。
class ServerSwitchOutcome {
  const ServerSwitchOutcome({
    required this.changed,
    required this.loggedOut,
    required this.activeOrigin,
  });

  /// 服务器 origin 是否实际发生变化。
  final bool changed;

  /// 本次切换是否触发了旧会话退出登录。
  final bool loggedOut;

  /// 切换后生效的规范化 origin。
  final String activeOrigin;
}

/// 持久化回调签名（便于单测注入磁盘失败以验证回滚路径）。
typedef ServerOriginPersister = Future<String> Function({
  required bool resetToDefault,
  required String normalizedOrigin,
});

/// 服务器切换与防崩溃窗口协调器。
///
/// 严格执行如下切服顺序（origin 实际变化时）：
/// 1. `validate`：校验并规范化目标 origin（任何非法输入不触发后续清理）；
/// 2. `cancel_inflight`：取消所有在途 HTTP/SSE 请求与下载并重建会话级 `CancelToken`；
/// 3. `clear_auth_and_caches`：清理旧服登录态（JWT/用户信息）、全量 `PageCache`、
///    Flutter 图片缓存以及 `PreferencesStore` / `DownloadPreferencesStore` 内存缓存；
/// 4. `persist_origin`：持久化新 origin（若失败立即回滚旧配置、旧 `baseUrl` 与旧会话）；
/// 5. `set_base_url`：切换 `NmClient.baseUrl` 到新 origin；
/// 6. `navigate_login`：若原处于已登录状态，触发回到登录页回调。
///
/// 同 origin 保存（或恢复默认但当前已是默认 origin）不登出、不清登录态。
abstract final class ServerSwitchCoordinator {
  static Future<ServerSwitchOutcome> apply({
    required NmClient client,
    String? rawUrl,
    bool resetToDefault = false,
    required bool isLoggedIn,
    Future<void> Function()? onSwitchedToLogin,
    AuthStore? authStore,
    ServerOriginPersister? persist,
    void Function(String step)? onStep,
  }) async {
    final store = authStore ?? AuthStore.instance;
    final persistFn = persist ?? _defaultPersist;

    // 1. 校验与规范化（失败直接抛出，绝不破坏当前状态）
    onStep?.call('validate');
    final targetOrigin = resetToDefault
        ? ServerConfigStore.defaultBaseUrl
        : ServerUrlValidator.validateOrigin(rawUrl ?? '');

    final previousOrigin = ServerConfigStore.currentBaseUrl;
    final previousWasCustom = ServerConfigStore.isCustom;

    // 同 origin：不登出、不清缓存；若恢复默认且原先存了与默认相同的自定义值，仅清理冗余键
    if (targetOrigin == previousOrigin) {
      if (resetToDefault && previousWasCustom) {
        onStep?.call('persist_origin');
        await persistFn(resetToDefault: true, normalizedOrigin: targetOrigin);
      }
      client.setBaseUrl(targetOrigin);
      return ServerSwitchOutcome(
        changed: false,
        loggedOut: false,
        activeOrigin: targetOrigin,
      );
    }

    // 在进入破坏性清理前保留会话快照，供持久化失败时无损回滚
    final previousUser = isLoggedIn ? await store.snapshotLoginUser() : null;

    // 2. 取消所有在途请求、SSE 流与下载任务，并重建会话级 CancelToken
    onStep?.call('cancel_inflight');
    client.cancelActiveRequests('server_changed');
    DownloadService.cancelActiveDownloads('server_changed');

    // 3. 清理旧登录态、页面缓存、图片缓存与内存偏好（先清旧态再持久化新服，防旧 JWT 串发）
    onStep?.call('clear_auth_and_caches');
    if (isLoggedIn) {
      await store.clearLoginUser();
    }
    await PageCache.clearAll();
    PreferencesStore.clearMemory();
    DownloadPreferencesStore.clearMemory();
    _clearImageCache();

    // 4. 持久化新 origin（失败则完整回滚）
    onStep?.call('persist_origin');
    final String activeOrigin;
    try {
      activeOrigin = await persistFn(
        resetToDefault: resetToDefault,
        normalizedOrigin: targetOrigin,
      );
    } catch (e) {
      await _rollback(
        client: client,
        authStore: store,
        previousOrigin: previousOrigin,
        previousWasCustom: previousWasCustom,
        previousUser: previousUser,
      );
      if (e is ServerUrlException) rethrow;
      throw const ServerUrlException('保存服务器地址失败，已回滚原服务器配置');
    }

    // 5. 切换客户端 baseUrl
    onStep?.call('set_base_url');
    client.setBaseUrl(activeOrigin);

    // 6. 已登录切服后回到登录页
    if (isLoggedIn) {
      onStep?.call('navigate_login');
      if (onSwitchedToLogin != null) {
        await onSwitchedToLogin();
      }
    }

    return ServerSwitchOutcome(
      changed: true,
      loggedOut: isLoggedIn,
      activeOrigin: activeOrigin,
    );
  }

  static Future<String> _defaultPersist({
    required bool resetToDefault,
    required String normalizedOrigin,
  }) {
    return resetToDefault
        ? ServerConfigStore.reset()
        : ServerConfigStore.save(normalizedOrigin);
  }

  static Future<void> _rollback({
    required NmClient client,
    required AuthStore authStore,
    required String previousOrigin,
    required bool previousWasCustom,
    required Map<String, dynamic>? previousUser,
  }) async {
    try {
      if (previousWasCustom) {
        await ServerConfigStore.save(previousOrigin);
      } else {
        await ServerConfigStore.reset();
      }
    } catch (_) {
      // 回滚持久化尽力恢复，避免覆盖原始异常。
    }
    try {
      client.setBaseUrl(previousOrigin);
    } catch (_) {}

    if (previousUser != null) {
      try {
        await authStore.saveLoginUser(previousUser);
        final accountId = authStore.accountIdSync;
        await PreferencesStore.warmUp(accountId);
        await DownloadPreferencesStore.warmUp(accountId);
      } catch (_) {}
    }
  }

  static void _clearImageCache() {
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {
      // 纯 Dart 非 Widget 单测未初始化 PaintingBinding 时安全忽略。
    }
  }
}
