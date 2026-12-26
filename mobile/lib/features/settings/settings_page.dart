import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/download_preferences_store.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/preferences_store.dart';
import '../../core/server_config_store.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_server_dialog.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

part 'settings_account_panels.dart';
part 'settings_dialogs.dart';
part 'settings_panel_widgets.dart';

/// 设置页。对应 `frontend/src/components/AISettings/AISettings.vue`。
///
/// P0 切片选它的原因：无流式、无分页、无文件下载，但覆盖四类核心链路——
/// 真实登录态读取、真实接口（来源统计）、本机偏好读写、退出登录。
///
/// 与 H5 对齐的行为：
/// - 来源统计非法值进错误态并可重试，**不静默显示 0**。
/// - 偏好按账号隔离；写入失败要回滚 UI，不伪报成功。
/// - 改一个开关不能丢掉另一个（写入是合并语义，见 PreferencesStore.write）。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.client,
    required this.onLoggedOut,
    this.onSwitchTab,
  });

  final NmClient client;
  final VoidCallback onLoggedOut;

  /// 切换到其他 tab。用于 H5 的「管理数据来源」→ 跳到「群聊」页。
  /// 由主壳层注入，避免设置页直接依赖导航结构。
  final void Function(String tab)? onSwitchTab;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final GroupSourcesApi _sourcesApi = GroupSourcesApi(widget.client);

  /// 用于解析默认下载目录（取不到时只是展示为空，不影响下载）。
  final DownloadService _downloadService = DownloadService();

  Map<String, dynamic> _user = const {};
  String _accountId = '';

  SourceStats? _stats;
  bool _statsLoading = false;
  bool _statsError = false;

  /// 展示偏好。初值在 [initState] 里同步取定，见那里的说明。
  late Map<String, bool> _prefs;

  /// 「账号 ID 已复制」反馈。对应 H5 的 `copied`——1.5 秒后复位。
  bool _copied = false;
  Timer? _copiedTimer;

  /// 自定义下载目录。null 表示使用默认（应用专属目录）。
  String? _downloadDir;

  /// 默认下载目录的展示文本（异步解析，拿到前显示占位）。
  String _defaultDownloadDir = '';

  /// 供拆分出的 part 扩展安全触发状态更新，避免跨扩展直接调用受保护的 `setState`。
  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    // **首帧就取真实偏好**，而不是先用默认值再异步纠正。
    //
    // 之前写成 `PreferencesStore.peek(null)`——null 账号直接返回 null，
    // 于是永远回退默认值，修复形同虚设。这里必须用**已预热的账号**
    // （`hasLoginUser()` 在显示工作台之前已写入）。
    final accountId = AuthStore.instance.accountIdSync;
    _prefs = PreferencesStore.peek(accountId) ??
        Map<String, bool>.from(PreferencesStore.defaults);
    // 下载目录偏好同为**本机、按账号隔离**，同样先取内存值避免首帧跳变。
    _downloadDir = DownloadPreferencesStore.peek(accountId);
    _load();
    _loadDownloadLocation();
  }

  /// 读取下载位置：自定义目录 + 默认目录的实际路径。
  Future<void> _loadDownloadLocation() async {
    final store = AuthStore.instance;
    final accountId = await store.accountId();
    final custom = await DownloadPreferencesStore.read(accountId);
    String defaultDir = '';
    try {
      defaultDir = (await _downloadService.defaultDirectory()).path;
    } catch (_) {
      // 取不到默认目录不影响展示已保存的自定义值。
    }
    if (!mounted) return;
    setState(() {
      _downloadDir = custom;
      _defaultDownloadDir = defaultDir;
    });
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    // 先用缓存渲染来源统计，再走网络刷新。
    _restoreSourcesFromCache();
    final store = AuthStore.instance;
    _user = await store.userInfo();
    _accountId = await store.accountId();

    // 同步缓存若已有值且与当前不同，立即纠正（正常情况下 initState 已取对，
    // 这里是兜底）。
    final peeked = PreferencesStore.peek(_accountId);
    if (peeked != null && mounted && !_samePrefs(peeked, _prefs)) {
      setState(() => _prefs = peeked);
    }

    // 异步读盘只在**值确实不同**时才 setState。
    //
    // 若无条件 setState，即使值没变也会重建一次 Switch——而 `Switch` 内部
    // 的位置动画由组件自身驱动，重建会让它重新走一遍过渡，表现为"进入页面
    // 就有动画"。值相同时不重建，动画自然不会出现。
    final prefs = await PreferencesStore.read(_accountId);
    if (!mounted) return;
    if (!_samePrefs(prefs, _prefs)) {
      setState(() => _prefs = prefs);
    }
    await _loadSources();
  }

  static bool _samePrefs(Map<String, bool> a, Map<String, bool> b) {
    for (final field in PreferencesStore.booleanFields) {
      if ((a[field] ?? false) != (b[field] ?? false)) return false;
    }
    return true;
  }

  /// H5 `goGroups`：跳转到「群聊」页（数据来源在那里管理）。
  void _goGroups() => widget.onSwitchTab?.call('groups');

  /// 缓存是否已提供来源统计。为 true 时不显示"正在加载来源…"。
  bool _sourcesFromCache = false;

  void _restoreSourcesFromCache() {
    final cached = PageCache.read<Map<String, dynamic>>(CacheKeys.settingsSources);
    if (cached == null) return;
    // 与接口同一校验口径：两个值均为非负整数，且开启数不大于总数。
    // 非法缓存直接丢弃——宁可多一次请求，也不能显示一个不可能的数字。
    final count = cached['sourceCount'];
    final enabled = cached['monitoringEnabledCount'];
    if (count is! int || enabled is! int) return;
    if (count < 0 || enabled < 0 || enabled > count) return;
    _stats = SourceStats(sourceCount: count, monitoringEnabledCount: enabled);
    _sourcesFromCache = true;
    _statsLoading = false;
  }

  Future<void> _loadSources() async {
    if (_statsLoading) return;
    setState(() {
      // 有缓存时不再显示加载态，描述文案直接显示上次的统计。
      _statsLoading = !_sourcesFromCache;
      _statsError = false;
    });
    try {
      final stats = await _sourcesApi.fetchStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _sourcesFromCache = true;
      });
      unawaited(PageCache.write(CacheKeys.settingsSources, {
        'sourceCount': stats.sourceCount,
        'monitoringEnabledCount': stats.monitoringEnabledCount,
      }));
    } catch (_) {
      if (!mounted) return;
      // 失败进错误态，保留重试入口；不清空已有数据也不伪装成 0。
      setState(() => _statsError = true);
    } finally {
      if (mounted) setState(() => _statsLoading = false);
    }
  }

  String get _sourceDesc {
    if (_statsLoading) return '正在加载来源…';
    if (_statsError) return '来源信息暂不可用';
    final stats = _stats;
    if (stats == null) return '加载中…';
    if (stats.sourceCount == 0) return '尚无数据来源';
    return '${stats.sourceCount} 个来源 · ${stats.monitoringEnabledCount} 个已开启接收';
  }

  Future<void> _toggle(String field, bool value) async {
    final previous = Map<String, bool>.from(_prefs);
    // 乐观更新；写入失败则回滚，与 H5 的“不伪报成功”一致。
    setState(() => _prefs = {..._prefs, field: value});
    final ok = await PreferencesStore.write(_accountId, {field: value});
    if (!ok && mounted) {
      setState(() => _prefs = previous);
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
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('账号 ID 已复制')));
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
          _accountCard(),
          const SizedBox(height: NmSpace.xl),
          _serverPanel(),
          const SizedBox(height: NmSpace.xl),
          _aiPreferencePanel(),
          const SizedBox(height: NmSpace.xl),
          _downloadPanel(),
          const SizedBox(height: NmSpace.xl),
          _boundaryPanel(),
          const SizedBox(height: NmSpace.xl),
          _logoutZone(),
          const SizedBox(height: NmSpace.lg),
          _boundaryNote(),
          _versionBox(),
        ],
      ),
    );
  }
}
