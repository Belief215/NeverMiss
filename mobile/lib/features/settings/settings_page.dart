import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/download_preferences_store.dart';
import '../../core/download_service.dart';
import '../../core/preferences_store.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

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

  /// 选择下载目录。
  ///
  /// 用输入框而不是系统目录选择器：应用专属目录下系统选择器能选到的地方
  /// 未必可写，而引入目录选择器需要额外依赖（本轮只批准了 path_provider）。
  Future<void> _editDownloadDir() async {
    final controller = TextEditingController(text: _downloadDir ?? '');
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('设置下载位置'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _defaultDownloadDir.isEmpty
                  ? '留空则使用默认目录。'
                  : '留空则使用默认目录：\n$_defaultDownloadDir',
              style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '自定义目录绝对路径',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(''),
            child: const Text('恢复默认'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    final accountId = AuthStore.instance.accountIdSync;
    final ok = await DownloadPreferencesStore.write(accountId, result);
    if (!mounted) return;
    if (!ok) {
      // 不伪报成功：写失败就让用户知道，并保留原值。
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('下载位置保存失败')),
      );
      return;
    }
    setState(() => _downloadDir = (result.trim().isEmpty ? null : result.trim()));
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

  /// 数据使用说明抽屉。五段边界与 H5 `SettingsDataUsageSheet` 逐条一致。
  ///
  /// 这些文案是产品对用户的**事实承诺**，不能自行改写或省略：
  /// 特别是"不抽取文件正文"与"退出登录不删除对话记录"两句，
  /// 改错会直接造成用户对数据边界的误解。
  Future<void> _showDataUsage() async {
    const sections = <(String, String)>[
      ('本机偏好', 'AI 展示偏好保存在当前设备，并按账号区分，不会同步到其他设备。'),
      ('模型处理', '对话及回答所需的业务上下文会发送到当前部署配置的模型服务。'),
      ('来源范围', '关闭来源接收会影响当前账号可查看的内容，不会停止组织侧采集与 AI 处理，也不会删除已有记录。'),
      ('文件内容', '当前内置文件查询工具读取文件名称等元信息，不抽取文件正文。你主动粘贴的内容仍会随对话发送。'),
      ('对话记录', '对话记录保存在服务端。退出登录不会删除记录；会话删除在助理页管理。'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NmTokens.bgCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: NmTokens.borderLight,
                    borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  ),
                ),
              ),
              const Text(
                '数据使用说明',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: NmTokens.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              for (final (title, text) in sections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        text,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.7,
                          color: NmTokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 退出确认。对齐 H5 `SmartModal`：标题「退出当前账号？」、
  /// 说明「云端记录将保留。」、动作「取消 / 退出」。
  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出当前账号？'),
        content: const Text('云端记录将保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: NmTokens.red600),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _logout();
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _accountCard(),
          const SizedBox(height: 24),
          _aiPreferencePanel(),
          const SizedBox(height: 20),
          _downloadPanel(),
          const SizedBox(height: 20),
          _boundaryPanel(),
          const SizedBox(height: 20),
          _logoutZone(),
          const SizedBox(height: 16),
          // 说明卡移到底部，与首页 / 洞察页的页面说明卡位置一致。
          _boundaryNote(),
          const SizedBox(height: 8),
          _versionBox(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// 页头。移动端不加 padding-top。
  ///
  /// 英文 eyebrow（`CONTROL CENTER`）按维护者要求**不迁移**。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // H5 `.title-mark`：30×30 深色圆角方块。
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray900,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: const Icon(Icons.settings, size: 17, color: NmTokens.textInverse),
              ),
              const SizedBox(width: 10),
              Text(
                '设置',
                style: TextStyle(
                  fontSize: NmTokens.headerTitleSize,
                  fontWeight: NmTokens.headerTitleWeight,
                  color: NmTokens.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Padding(
            padding: EdgeInsets.only(left: 40),
            child: Text(
              '把 NeverMiss 调整成你的工作节奏',
              style: TextStyle(fontSize: 14, color: NmTokens.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  /// 账号卡。
  ///
  /// **深色底**（`gray-900`）+ 大圆角 + elevated 阴影 + 白字——这是 H5
  /// 第二段 scoped 样式（`.account-section { background: var(--settings-ink) }`）
  /// 的最终形态，覆盖了前面那份白底定义。
  Widget _accountCard() {
    final nickname = '${_user['nickname'] ?? ''}';
    final mobile = '${_user['mobile'] ?? ''}';
    final displayName = nickname.isEmpty ? '当前账号' : _maskIfPhone(nickname);
    final maskedMobile = mobile.isEmpty ? '未提供手机号' : _maskPhone(mobile);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NmTokens.gray900,
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        boxShadow: NmTokens.shadowElevated,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 身份行：头像 + 昵称/手机号 + 登录状态
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // H5 `.avatar-box`：60×60、gray-700 底、2px 边框（圆角方形）。
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray700,
                  borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                  border: Border.all(color: NmTokens.gray700, width: 2),
                ),
                child: const Icon(Icons.person, size: 26, color: NmTokens.textInverse),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.textInverse,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      maskedMobile,
                      style: const TextStyle(fontSize: 13, color: NmTokens.gray400),
                    ),
                  ],
                ),
              ),
              // 角色徽章：gray-700 底 + 灰边框（H5 `.role-badge` 的第二段覆盖）。
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: NmTokens.gray700,
                  border: Border.all(color: NmTokens.gray700),
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_outlined, size: 12, color: NmTokens.orange600),
                    SizedBox(width: 4),
                    Text(
                      'Owner',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.orange600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 账号 ID 行。刻意**不画分隔线**（维护者要求）——那条约等于给
          // 身份区加了下划线，纯装饰。
          Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '账号 ID',
                        style: TextStyle(fontSize: 12, color: NmTokens.gray500),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        _accountId.isEmpty ? '暂不可用' : _accountId,
                        style: const TextStyle(
                          fontSize: 12,
                          color: NmTokens.gray400,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_accountId.isNotEmpty)
                  NmPressable(
                    soft: true,
                    onTap: _copyAccountId,
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _copied ? NmTokens.green600 : NmTokens.gray700,
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      child: Icon(
                        _copied ? Icons.check : Icons.copy_outlined,
                        size: 16,
                        color: NmTokens.textInverse,
                      ),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.lock_outline, size: 13, color: NmTokens.gray500),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  '账号信息仅用于识别你的工作区',
                  style: TextStyle(fontSize: 11, color: NmTokens.gray500),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// AI 阅读偏好面板。对应 H5 `.control-panel.ai-pulse-panel`。
  ///
  /// 面板是**扁平**的：透明底、无圆角无阴影，只有上下分隔线。
  /// 面板标题旁不再有英文 eyebrow（`AI DISPLAY`）。
  Widget _aiPreferencePanel() {
    return _panel(
      title: 'AI 阅读偏好',
      desc: '两个偏好只保存在当前设备，随时可以调整。',
      orbitIcon: Icons.auto_awesome,
      children: [
        _preferenceItem(
          first: true,
          icon: Icons.chat_bubble_outline,
          title: '回答时展开思考过程',
          enabled: _prefs['expandThinkingWhileStreaming'] ?? true,
          onChanged: (v) => _toggle('expandThinkingWhileStreaming', v),
        ),
        _preferenceItem(
          icon: Icons.insights_outlined,
          title: '洞察分析默认展开',
          enabled: _prefs['expandInsightReasoningByDefault'] ?? false,
          onChanged: (v) => _toggle('expandInsightReasoningByDefault', v),
        ),
      ],
    );
  }

  /// 下载位置面板。
  ///
  /// 位置**仅本机、按账号隔离**，与展示偏好同一套语义（不跨设备同步）。
  /// 文件写入应用专属目录——Android 10+ 下第三方应用无法直接写公共
  /// 「下载」，要写得接 MediaStore 或申请敏感权限，代价与风险都不划算。
  Widget _downloadPanel() {
    final custom = _downloadDir;
    final desc = custom == null || custom.isEmpty
        ? (_defaultDownloadDir.isEmpty ? '应用专属目录' : _defaultDownloadDir)
        : custom;
    return _panel(
      title: '下载位置',
      desc: '下载的文件保存在当前设备，按账号区分，不会同步到其他设备。',
      orbitIcon: Icons.download_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.folder_outlined,
          iconColor: NmTokens.orange600,
          title: '文件保存位置',
          desc: desc,
          onTap: _editDownloadDir,
        ),
      ],
    );
  }

  /// 数据边界面板。对应 H5 `.control-panel.quick-panel`。
  Widget _boundaryPanel() {
    return _panel(
      title: '数据边界',
      desc: '你可以随时查看来源和处理规则。',
      orbitIcon: Icons.shield_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.groups_outlined,
          iconColor: NmTokens.green600,
          title: '管理数据来源',
          desc: _sourceDesc,
          descIsError: _statsError,
          onTap: _goGroups,
        ),
        if (_statsError)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton.icon(
              onPressed: _loadSources,
              icon: const Icon(Icons.refresh, size: 14, color: NmTokens.textSecondary),
              label: const Text('重新获取来源', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
            ),
          ),
        _quickLink(
          icon: Icons.verified_user_outlined,
          iconColor: NmTokens.indigo600,
          title: '数据使用说明',
          desc: '模型、文件与对话的处理范围',
          onTap: _showDataUsage,
        ),
      ],
    );
  }

  /// 面板外壳。H5 `.control-panel`：
  /// `padding: 0; border: 0; border-top/bottom: 1px solid divider;
  /// border-radius: 0; background: transparent; box-shadow: none;`
  Widget _panel({
    required String title,
    required String desc,
    required IconData orbitIcon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: NmTokens.divider),
          bottom: BorderSide(color: NmTokens.divider),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: NmTokens.textPrimary,
                  ),
                ),
              ),
              // H5 `.panel-orbit`：38×38 灰色圆角方块。
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray100,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(orbitIcon, size: 18, color: NmTokens.gray700),
              ),
            ],
          ),
          // H5 `.panel-desc { margin-top: calc(--nm-page-padding-x / 2) }` = 8px。
          const SizedBox(height: 8),
          Text(
            desc,
            style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
          ),
          // H5 `.preference-stack { margin-top: --nm-page-padding-x }` = 16px。
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  /// 偏好项。H5 `.preference-item`：上分隔线、无底色、min-height 62。
  /// 开启时只把图标块从 `gray-100` 变为 `orange-50`。
  Widget _preferenceItem({
    required IconData icon,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    bool first = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        // 首项不画上分隔线：它紧跟在描述下方，那条线看起来像给描述加的下划线。
        // 后续各项保留，作为行间分隔。
        border: first
            ? null
            : const Border(top: BorderSide(color: NmTokens.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled ? NmTokens.orange50 : NmTokens.gray100,
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(icon, size: 18, color: NmTokens.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  enabled ? '默认展开' : '默认收起',
                  style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
                ),
              ],
            ),
          ),
          // 维护者要求开关用黑色。
          //
          // 必须用 `thumbColor` / `trackColor`（MaterialStateProperty）而**不是**
          // `activeThumbColor` / `activeTrackColor`：应用主题是
          // `ColorScheme.fromSeed` 生成的，它会覆盖后者的推导结果——
          // 实测开关呈现为绿色 (103,194,138)，而非指定的 gray900。
          Switch(
            value: enabled,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.bgCard
                  : NmTokens.bgCard,
            ),
            trackColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.gray900
                  : NmTokens.gray200,
            ),
            trackOutlineColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.gray900
                  : NmTokens.gray200,
            ),
          ),
        ],
      ),
    );
  }

  /// 快捷入口行。H5 `.quick-link`：上分隔线、min-height 62、无底色。
  Widget _quickLink({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
    required VoidCallback onTap,
    bool descIsError = false,
    bool first = false,
  }) {
    return NmPressable(
      soft: true,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          // 同 _preferenceItem：首项不画上分隔线。
          border: first
              ? null
              : const Border(top: BorderSide(color: NmTokens.divider)),
        ),
        child: Row(
          children: [
            // H5 `.quick-icon`：36×36 圆角方块，淡色底。
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: NmTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 12,
                      color: descIsError ? NmTokens.orange700 : NmTokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 17, color: NmTokens.textPlaceholder),
          ],
        ),
      ),
    );
  }

  /// 页面说明卡。与首页「AI 智能驱动」、洞察页「智能过滤已开启」共用
  /// [NmInfoCard]（三者在 H5 里共用同一个渐变 token），位置也一致——放页面底部。
  ///
  /// 主题色沿用设置页的橙色（维护者要求"主题色不变"）。
  Widget _boundaryNote() {
    return const NmInfoCard(
      icon: Icons.lock_outline,
      accent: NmTokens.orange600,
      title: '你的数据，由你决定',
      description: '来源开关控制当前账号可查看的内容，不会停止组织侧采集；'
          '本机偏好不会改变云端数据。',
    );
  }

  /// 退出登录。H5 `.logout-row`：**白底 + red-100 边框 + 大圆角**，
  /// 标题用 `red-700`。二次确认由 [_confirmLogout] 负责。
  Widget _logoutZone() {
    return NmPressable(
      soft: true,
      onTap: _confirmLogout,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          border: Border.all(color: NmTokens.red100),
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: NmTokens.red50,
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
              child: const Icon(Icons.logout, size: 18, color: NmTokens.red600),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '退出当前账号',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: NmTokens.red700,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '云端记录将保留',
                    style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 17, color: NmTokens.textPlaceholder),
          ],
        ),
      ),
    );
  }

  /// 版本信息。H5 `.version-box`：居中、品牌名 + 版本号。
  Widget _versionBox() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.only(top: 20, bottom: 16),
        child: Column(
          children: [
            Text(
              'NeverMiss',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NmTokens.textMuted,
              ),
            ),
            SizedBox(height: 2),
            Text(
              '版本信息不可用',
              style: TextStyle(fontSize: 11, color: NmTokens.textPlaceholder),
            ),
          ],
        ),
      ),
    );
  }

  /// 手机号脱敏：11 位隐藏中间四位；非标准长度保守遮蔽主体，不原样暴露。
  static String _maskPhone(String value) {
    if (value.length >= 11) {
      return '${value.substring(0, 3)}****${value.substring(7)}';
    }
    if (value.length <= 4) return value;
    final head = value.substring(0, 2);
    final tail = value.substring(value.length - 2);
    return '$head${'*' * (value.length - 4).clamp(1, 99)}$tail';
  }

  /// 昵称若本身就是手机号，同样按手机号规则脱敏——
  /// 只对副标题脱敏而放过昵称，等于把号码换个地方露出来。
  static String _maskIfPhone(String value) =>
      RegExp(r'^\d{7,}$').hasMatch(value) ? _maskPhone(value) : value;
}
