import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_preferences.dart';
import '../../core/auth_store.dart';
import '../../core/download_preferences_store.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/preferences_store.dart';
import '../../core/server_config_store.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_server_dialog.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

part 'settings_account_panels.dart';
part 'settings_dialogs.dart';
part 'settings_panel_widgets.dart';

/// 设置页。
///
/// 聚焦普通用户真正高频可调的配置项：账号信息、外观主题与默认启动页、
/// AI 阅读偏好（按服务器 origin + 账号双维度隔离）、服务器连接、下载位置与本地缓存清理。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.client,
    required this.onLoggedOut,
    this.onSwitchTab,
  });

  final NmClient client;
  final VoidCallback onLoggedOut;

  /// 可选切页回调（保留向后兼容）。
  final void Function(String tab)? onSwitchTab;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final DownloadService _downloadService = DownloadService();

  Map<String, dynamic> _user = const {};
  String _accountId = '';

  /// 展示偏好。初值在 [initState] 里同步取定，避免首帧 Switch 跳变。
  late Map<String, bool> _prefs;

  /// 「账号 ID 已复制」反馈，1.5 秒后复位。
  bool _copied = false;
  Timer? _copiedTimer;

  /// 自定义下载目录。null 表示使用默认（应用专属目录）。
  String? _downloadDir;
  String _defaultDownloadDir = '';

  /// 本机页面缓存统计。
  int _cacheCount = 0;
  int _cacheBytes = 0;
  bool _clearingCache = false;

  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    final accountId = AuthStore.instance.accountIdSync;
    _prefs = PreferencesStore.peek(accountId) ??
        Map<String, bool>.from(PreferencesStore.defaults);
    _downloadDir = DownloadPreferencesStore.peek(accountId);
    _load();
    _loadDownloadLocation();
    _measureCache();
  }

  Future<void> _loadDownloadLocation() async {
    final store = AuthStore.instance;
    final accountId = await store.accountId();
    final custom = await DownloadPreferencesStore.read(accountId);
    String defaultDir = '';
    try {
      defaultDir = (await _downloadService.defaultDirectory()).path;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _downloadDir = custom;
      _defaultDownloadDir = defaultDir;
    });
  }

  Future<void> _measureCache() async {
    final stat = await PageCache.measure();
    if (!mounted) return;
    setState(() {
      _cacheCount = stat.count;
      _cacheBytes = stat.bytes;
    });
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final store = AuthStore.instance;
    _user = await store.userInfo();
    _accountId = await store.accountId();

    final peeked = PreferencesStore.peek(_accountId);
    if (peeked != null && mounted && !_samePrefs(peeked, _prefs)) {
      setState(() => _prefs = peeked);
    }

    final prefs = await PreferencesStore.read(_accountId);
    if (!mounted) return;
    if (!_samePrefs(prefs, _prefs)) {
      setState(() => _prefs = prefs);
    }
    await _measureCache();
  }

  static bool _samePrefs(Map<String, bool> a, Map<String, bool> b) {
    for (final field in PreferencesStore.booleanFields) {
      if ((a[field] ?? false) != (b[field] ?? false)) return false;
    }
    return true;
  }

  String get _cacheDesc {
    if (_cacheCount == 0) return '当前无离线页面缓存';
    final sizeLabel = _cacheBytes < 1024
        ? '$_cacheBytes B'
        : '${(_cacheBytes / 1024).toStringAsFixed(1)} KB';
    return '$_cacheCount 项缓存 · $sizeLabel';
  }

  Future<void> _toggle(String field, bool value) async {
    final previous = Map<String, bool>.from(_prefs);
    setState(() => _prefs = {..._prefs, field: value});
    final ok = await PreferencesStore.write(_accountId, {field: value});
    if (!ok && mounted) {
      setState(() => _prefs = previous);
    }
  }

  Future<void> _clearCache() async {
    if (_clearingCache) return;
    setState(() => _clearingCache = true);
    try {
      await PageCache.clear();
      await _measureCache();
      if (!mounted) return;
      showNmSnackBar(context, '本地页面缓存已清理');
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  Future<void> _logout() async {
    await AuthStore.instance.clearLoginUser();
    if (!mounted) return;
    widget.onLoggedOut();
  }

  Future<void> _copyAccountId() async {
    if (_accountId.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _accountId));
    if (!mounted) return;
    showNmSnackBar(context, '账号 ID 已复制');
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      onRefresh: _load,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _generalPanel(),
          const SizedBox(height: NmSpace.lg),
          _aiPreferencePanel(),
          const SizedBox(height: NmSpace.lg),
          _serverAndStoragePanel(),
          const SizedBox(height: NmSpace.lg),
          _privacyPanel(),
          const SizedBox(height: NmSpace.lg),
          _accountPanel(),
          _versionBox(),
        ],
      ),
    );
  }
}
