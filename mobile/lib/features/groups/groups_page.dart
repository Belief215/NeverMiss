import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 群聊来源页。对应 `frontend/src/components/GroupSources/GroupSources.vue`。
///
/// 版面顺序（与 H5 一致）：页头 → 来源健康卡 → 正在接收 → 已关闭接收
/// → 平台分布 → 页面说明卡。
///
/// **两处刻意的取舍**：
/// 1. **「添加来源」是死按钮**（维护者要求）：H5 点它会展开授权平台面板
///    （`auth-panel card-entrance`），但授权流程本身尚未接入（面板里每项都是
///    "待接入"）。因此这里只渲染按钮、点击不做任何事，等后续设计确定。
/// 2. 说明卡复用 [NmInfoCard]——H5 的 `.info-card` 与首页、洞察页共用同一个
///    `--nm-gradient-info-soft` 渐变，三处应保持同一视觉。
///
/// **样式依据**：本页有相当一部分类在组件内**没有**样式定义
/// （`source-health-hero` / `source-health-ring` / `source-add` 等），
/// 真正生效的是 `styles/workspace.scss` 里的全局覆盖。因此这里的取值以
/// **最终生效值**为准，而不是组件内被覆盖的那份——上一页（设置页）
/// 正是因为没有先确认覆盖关系而返工。
///
/// 关键行为（与 H5 一致）：
/// - 数字跳动 **900ms**（首页/洞察是 1000ms，H5 此处刻意不同）；
/// - 开关是**乐观更新 + 失败回滚**，并立即重算统计；
/// - 平台按 `platformConfig` 归一化，未命中回退 `Discover`。
class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key, required this.client});

  final NmClient client;

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  late final GroupSourcesApiFull _api = GroupSourcesApiFull(widget.client);

  bool _loading = true;
  String _error = '';

  List<Map<String, dynamic>> _groups = const [];
  int _sourceCount = 0;
  int _enabledCount = 0;
  int _memberCount = 0;

  /// 正在提交监控状态切换的群组 id（禁用开关，避免重复提交）。
  final Set<String> _updating = {};

  /// 已展开「来源信息」的群组 id。
  final Set<String> _expanded = {};

  /// 统计版本号。作为数字动画组件的 key，使每次重算都从当前值滚到新值，
  /// 而不是沿用上一次的动画状态。
  int _statsRevision = 0;

  /// 缓存是否已提供数据。为 true 时不显示加载态（避免切换时闪一下）。
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    // 先用缓存渲染，再后台刷新。
    _restoreFromCache();
    _load();
  }

  /// 从缓存恢复群组列表与统计。
  ///
  /// 群组项直接以 `Map` 形式缓存（与接口响应同构），无需额外序列化。
  void _restoreFromCache() {
    final list = PageCache.read<List<dynamic>>(CacheKeys.groupsList);
    final stats = PageCache.read<Map<String, dynamic>>(CacheKeys.groupsStats);
    if (list == null && stats == null) return;
    try {
      if (list != null) {
        _groups = [for (final g in list.whereType<Map<String, dynamic>>()) g];
      }
      if (stats != null) {
        _sourceCount = stats['sourceCount'] is int ? stats['sourceCount'] as int : _groups.length;
        _enabledCount = stats['monitoringEnabledCount'] is int
            ? stats['monitoringEnabledCount'] as int
            : _groups.where((g) => g['monitoringEnabled'] == true).length;
        _memberCount = stats['memberCount'] is int
            ? stats['memberCount'] as int
            : _sumMembers(_groups);
      }
      _fromCache = true;
      _loading = false;
      _statsRevision++;
    } catch (_) {
      _groups = const [];
      _fromCache = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      // 已有缓存时不显示加载态——那正是切换时"闪一下"的来源。
      _loading = !_fromCache;
      _error = '';
    });
    try {
      final data = await _api.list();
      final sources = (data['sources'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const <Map<String, dynamic>>[];
      final identities = (data['platformIdentities'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const <Map<String, dynamic>>[];
      final identityMap = <String, Map<String, dynamic>>{
        for (final i in identities) '${i['id']}': i,
      };
      final stats = data['stats'] as Map<String, dynamic>?;

      if (!mounted) return;
      final groups = [
        for (final source in sources) _toGroup(source, identityMap),
      ];
      setState(() {
        _groups = groups;
        // 统计以后端为准；缺失时回退到按列表计算（与 H5 相同）。
        _sourceCount =
            stats?['sourceCount'] is int ? stats!['sourceCount'] as int : groups.length;
        _enabledCount = stats?['monitoringEnabledCount'] is int
            ? stats!['monitoringEnabledCount'] as int
            : groups.where((g) => g['monitoringEnabled'] == true).length;
        _memberCount = stats?['memberCount'] is int
            ? stats!['memberCount'] as int
            : _sumMembers(groups);
        _statsRevision++;
        if (groups.isNotEmpty) _fromCache = true;
      });
      // 回写缓存供下次切换直接使用。
      _writeCache();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // 有缓存时不把错误铺满界面——用户手上的数据仍然可用。
        if (!_fromCache) _error = '$e';
        _groups = const [];
        _sourceCount = 0;
        _enabledCount = 0;
        _memberCount = 0;
        _statsRevision++;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _toGroup(
    Map<String, dynamic> source,
    Map<String, dynamic> identityMap,
  ) {
    final identityId = '${source['platformIdentityId'] ?? ''}';
    final identity = identityMap[identityId];
    final nickname = '${identity?['nickname'] ?? ''}';
    return {
      'id': '$identityId-${source['groupId']}',
      'groupId': '${source['groupId']}',
      'platformIdentityId': source['platformIdentityId'],
      'name': '${source['name'] ?? '未命名群组'}',
      'platform': '${source['platformTypeDesc'] ?? source['platformType'] ?? ''}',
      'description': '${source['description'] ?? ''}',
      'members': source['memberCount'],
      // 平台群聊的群主（**不是** NeverMiss 账号）。后端未同步到时为空串，
      // 此时卡片整项不显示——不写「群主：未知」这类占位，避免把"没数据"
      // 说成"没有群主"。
      'ownerName': '${source['ownerName'] ?? ''}'.trim(),
      'monitoringEnabled': source['monitoringEnabled'] == true,
      'dailyMessageCount': source['dailyMessageCount'],
      'extractedTaskCount': source['extractedTaskCount'],
      'prioritySignalCount': source['prioritySignalCount'],
      'sourceLabel': nickname.isNotEmpty ? '身份：$nickname' : '身份ID：$identityId',
    };
  }

  static int _sumMembers(List<Map<String, dynamic>> groups) {
    var total = 0;
    for (final g in groups) {
      final m = g['members'];
      if (m is int) total += m;
    }
    return total;
  }

  /// 切换接收状态。**乐观更新 + 失败回滚**（与 H5 一致）：
  /// 先改本地并重算统计，请求失败再恢复，避免界面停在一个并未保存的状态。
  Future<void> _toggleMonitoring(Map<String, dynamic> group) async {
    final id = '${group['id']}';
    if (_updating.contains(id)) return;

    final next = !(group['monitoringEnabled'] == true);
    setState(() {
      _updating.add(id);
      _groups = [
        for (final g in _groups)
          if ('${g['id']}' == id) {...g, 'monitoringEnabled': next} else g,
      ];
      _recalculateStats();
    });
    // **乐观更新必须同步写缓存**：否则切走再切回时，缓存里还是旧状态，
    // 界面会闪回一次"未修改"的样子（用户看到开关自己弹回去）。
    _writeCache();

    try {
      await _api.setMonitoring(
        '${group['groupId']}',
        platformIdentityId: group['platformIdentityId'],
        monitoringEnabled: next,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(next ? '已开启接收' : '已关闭接收')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _groups = [
          for (final g in _groups)
            if ('${g['id']}' == id) {...g, 'monitoringEnabled': !next} else g,
        ];
        _recalculateStats();
      });
      _writeCache();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('接收状态更新失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _updating.remove(id));
    }
  }

  /// 把当前群组列表与统计写入缓存。
  ///
  /// **乐观更新后也要调用**——否则切走再切回会看到旧状态。
  void _writeCache() {
    unawaited(PageCache.write(CacheKeys.groupsList, _groups));
    unawaited(PageCache.write(CacheKeys.groupsStats, {
      'sourceCount': _sourceCount,
      'monitoringEnabledCount': _enabledCount,
      'memberCount': _memberCount,
    }));
  }

  void _recalculateStats() {
    _sourceCount = _groups.length;
    _enabledCount = _groups.where((g) => g['monitoringEnabled'] == true).length;
    _memberCount = _sumMembers(_groups);
    _statsRevision++;
  }

  void _toggleDetails(String id) {
    setState(() {
      if (!_expanded.remove(id)) _expanded.add(id);
    });
  }

  List<Map<String, dynamic>> get _activeGroups =>
      _groups.where((g) => g['monitoringEnabled'] == true).toList();

  List<Map<String, dynamic>> get _inactiveGroups =>
      _groups.where((g) => g['monitoringEnabled'] != true).toList();

  /// 平台分布：按数量倒序，数量为 0 的平台不显示（与 H5 一致）。
  List<({PlatformConfig config, int count})> get _distribution {
    final rows = <({PlatformConfig config, int count})>[];
    for (final config in PlatformConfigs.all) {
      final count = _groups
          .where((g) => platformConfigOf(g['platform']).key == config.key)
          .length;
      if (count > 0) rows.add((config: config, count: count));
    }
    rows.sort((a, b) => b.count.compareTo(a.count));
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _sourceHealth(),
          const SizedBox(height: 16),
          _activeSection(),
          if (_inactiveGroups.isNotEmpty) ...[
            const SizedBox(height: 16),
            _inactiveSection(),
          ],
          const SizedBox(height: 16),
          _distributionCard(),
          const SizedBox(height: 16),
          const NmInfoCard(
            icon: Icons.groups_outlined,
            accent: NmTokens.blue600,
            title: '群组接收管理',
            description: '当前来源列表来自已绑定平台身份。关闭接收后，后端仍会处理数据，'
                '但当前客户端不再展示该群结果。',
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// 页头。移动端不加 padding-top。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.groups, size: 24, color: NmTokens.green600),
              const SizedBox(width: 8),
              Text(
                '已连接群组',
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
            padding: EdgeInsets.only(left: 32),
            child: Text(
              '管理群聊接收与数据可见范围',
              style: TextStyle(fontSize: 14, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// 来源健康卡。对应 `workspace.scss` 的 `.source-health-hero`：
  /// 绿色实底 + `radiusXl` + 左侧文案 + 右侧**圆形进度环** +
  /// 底部两个指标与「添加来源」按钮。
  Widget _sourceHealth() {
    final unavailable = _loading || _error.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.green600,
        border: Border.all(color: NmTokens.green600),
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        boxShadow: NmTokens.shadowCard,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SOURCE HEALTH',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: NmTokens.green100,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      '群聊，汇入工作台',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: NmTokens.textInverse,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _loading
                          ? '正在读取来源'
                          : _error.isNotEmpty
                              ? '来源信息暂不可用'
                              : '接收范围由你掌握',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: NmTokens.green100,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // `.source-health-ring`：82×82 圆形、绿底、白字大数字。
              Container(
                width: 82,
                height: 82,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.green700,
                  border: Border.all(color: NmTokens.green200),
                  shape: BoxShape.circle,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (unavailable)
                      const Text(
                        '—',
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          color: NmTokens.textInverse,
                        ),
                      )
                    else
                      _animated(
                        key: 'ring',
                        value: _enabledCount,
                        fontSize: 27,
                      ),
                    const SizedBox(height: 4),
                    const Text(
                      '接收中',
                      style: TextStyle(fontSize: 10, color: NmTokens.green100),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.only(top: 14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: NmTokens.green500)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      _healthMetric('来源关系', unavailable ? null : _sourceCount),
                      const SizedBox(width: 20),
                      _healthMetric('来源成员合计', unavailable ? null : _memberCount),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _addSourceButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 白字数字动画（健康卡内共用）。900ms 与 H5 一致。
  Widget _animated({
    required String key,
    required int value,
    required double fontSize,
  }) {
    return NmAnimatedNumber(
      // key 里带版本号：统计重算时重新挂载，从 0 滚到新值。
      key: ValueKey('$key-$_statsRevision'),
      value: value,
      duration: const Duration(milliseconds: 900),
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: NmTokens.textInverse,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  /// 底部指标。[value] 为 null 表示统计不可用，显示 `—` 而非 0。
  Widget _healthMetric(String label, int? value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (value == null)
          const Text(
            '—',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: NmTokens.textInverse,
            ),
          )
        else
          _animated(key: label, value: value, fontSize: 20),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: NmTokens.green100),
        ),
      ],
    );
  }

  /// 「添加来源」按钮。
  ///
  /// 样式取自 `workspace.scss` 的 `.source-add`（白底绿字胶囊）。
  ///
  /// **点击不做任何事**：授权流程未接入，维护者要求先做成死按钮。
  /// 刻意不弹「即将上线」之类的提示——那会给出实际不存在的承诺。
  Widget _addSourceButton() {
    return NmPressable(
      onTap: () {},
      child: Container(
        constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          borderRadius: BorderRadius.circular(NmTokens.radiusSm),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 16, color: NmTokens.green700),
            SizedBox(width: 6),
            Text(
              '添加来源',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NmTokens.green700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 「正在接收」分组。
  Widget _activeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          '正在接收',
          _badge(
            '${_activeGroups.length} 个群组',
            bg: NmTokens.green50,
            border: NmTokens.green100,
            fg: NmTokens.green700,
          ),
        ),
        if (_loading)
          _stateCard('正在加载群组来源')
        else if (_error.isNotEmpty)
          _stateCard(_error, isError: true, onRetry: _load)
        else if (_activeGroups.isEmpty)
          _stateCard('暂无正在接收的群组来源')
        else
          for (final group in _activeGroups) _groupCard(group, isActive: true),
      ],
    );
  }

  /// 「已关闭接收」分组。复用同一卡片，但不显示「来源信息」折叠区（与 H5 一致）。
  Widget _inactiveSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          '已关闭接收',
          _badge(
            '${_inactiveGroups.length} 个群组',
            bg: NmTokens.gray100,
            border: NmTokens.gray200,
            fg: NmTokens.gray700,
          ),
        ),
        for (final group in _inactiveGroups) _groupCard(group, isActive: false),
      ],
    );
  }

  Widget _sectionHeader(String title, Widget badge) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: NmTokens.textPrimary,
              ),
            ),
          ),
          badge,
        ],
      ),
    );
  }

  Widget _badge(
    String text, {
    required Color bg,
    required Color border,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }

  Widget _stateCard(String text, {bool isError = false, VoidCallback? onRetry}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: isError ? NmTokens.red50 : NmTokens.bgCard,
        border: Border.all(color: isError ? NmTokens.red100 : NmTokens.borderLight),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: NmTokens.textMuted),
          ),
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 14, color: NmTokens.textSecondary),
              label: const Text('重新加载', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
            ),
        ],
      ),
    );
  }

  /// 群组卡。
  ///
  /// 取值以 `workspace.scss` 的**全局覆盖**为准：
  /// `.groups-page .group-card { border-radius: var(--nm-radius-sm);
  /// box-shadow: none; }`——即**小圆角、无阴影**，而不是组件内写的
  /// 16px 圆角 + 阴影。
  Widget _groupCard(Map<String, dynamic> group, {required bool isActive}) {
    final id = '${group['id']}';
    final config = platformConfigOf(group['platform']);
    final description = '${group['description'] ?? ''}';
    final members = group['members'];
    final expanded = _expanded.contains(id);
    final updating = _updating.contains(id);

    return Opacity(
      // `.card-inactive { opacity: .72 }`
      opacity: isActive ? 1 : 0.72,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          border: Border.all(color: NmTokens.borderSoft),
          borderRadius: BorderRadius.circular(NmTokens.radiusSm),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // `.group-icon`：48×48、14 圆角、平台渐变底。
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: config.gradient,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(config.icon, size: 20, color: NmTokens.textInverse),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${group['name']}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: NmTokens.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      // 标签行：平台徽章 + 成员数 + 群主 + 来源身份。
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _platformBadge(config),
                          Text(
                            members is int ? '$members 人' : '成员数 --',
                            style:
                                const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                          ),
                          // 群主：这是**平台群聊**的群主，不是 NeverMiss 账号，
                          // 所以放在群聊卡片上，而不是设置页的账号区。
                          // 未同步到群主时整项不渲染（不显示「未知」占位）。
                          //
                          // 这里再判一次空串：缓存恢复路径（`_restoreFromCache`）
                          // 直接取缓存里的 Map，不经过 `_toGroup`，所以不能只依赖
                          // 映射时的 trim。
                          if ('${group['ownerName'] ?? ''}'.trim().isNotEmpty) ...[
                            const Text('•',
                                style: TextStyle(fontSize: 12, color: NmTokens.textMuted)),
                            const Icon(Icons.workspace_premium_outlined,
                                size: 13, color: NmTokens.orange700),
                            const SizedBox(width: 2),
                            Text(
                              '群主 ${group['ownerName']}',
                              style: const TextStyle(
                                  fontSize: 12, color: NmTokens.orange700),
                            ),
                          ],
                          // 「•」与身份只在「正在接收」显示（H5 的 compact 变体没有）。
                          if (isActive) ...[
                            const Text('•',
                                style: TextStyle(fontSize: 12, color: NmTokens.textMuted)),
                            Text(
                              '${group['sourceLabel']}',
                              style:
                                  const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // H5 开关用绿色（`color="var(--green-500)"`）并 `scale(0.8)`。
                //
                // 必须用 thumbColor / trackColor（WidgetStateProperty）：
                // 应用主题是 `ColorScheme.fromSeed`，它会覆盖
                // `activeThumbColor` / `activeTrackColor`——设置页已实测过
                // 这个坑（开关会渲染成主题推导色而非指定色）。
                Transform.scale(
                  scale: 0.8,
                  child: Switch(
                    value: group['monitoringEnabled'] == true,
                    onChanged: updating ? null : (_) => _toggleMonitoring(group),
                    thumbColor: WidgetStateProperty.resolveWith(
                      (states) => NmTokens.bgCard,
                    ),
                    trackColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? NmTokens.green500
                          : NmTokens.gray200,
                    ),
                    trackOutlineColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? NmTokens.green500
                          : NmTokens.gray200,
                    ),
                  ),
                ),
              ],
            ),
            // 「来源信息」折叠区只在「正在接收」分组显示（H5 同）。
            if (isActive) ...[
              NmPressable(
                onTap: () => _toggleDetails(id),
                child: Container(
                  constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
                  margin: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: NmTokens.borderSoft)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          expanded ? '收起来源信息' : '来源信息',
                          style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                        ),
                      ),
                      AnimatedRotation(
                        // `.source-chevron-open { transform: rotate(90deg) }`
                        turns: expanded ? 0.25 : 0,
                        duration: NmTokens.motionFast,
                        child: const Icon(Icons.chevron_right,
                            size: 16, color: NmTokens.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              if (expanded) _innerStats(group),
            ],
          ],
        ),
      ),
    );
  }

  /// 平台徽章。`.badge-platform`：平台色实底 + 白色图标与文字。
  Widget _platformBadge(PlatformConfig config) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: config.badgeBackground,
        border: Border.all(color: config.badgeBorder),
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 12, color: NmTokens.textInverse),
          const SizedBox(width: 6),
          Text(
            config.name,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: NmTokens.textInverse,
            ),
          ),
        ],
      ),
    );
  }

  /// 来源内部统计。
  ///
  /// 按全局覆盖实现：`.groups-page .inner-stats` 把组件内的灰底圆角改成了
  /// **透明底 + 无圆角 + 仅上边框**。
  Widget _innerStats(Map<String, dynamic> group) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.borderSoft)),
      ),
      child: Row(
        children: [
          _statCol('日均消息', group['dailyMessageCount']),
          _statCol('提取任务', group['extractedTaskCount']),
          _statCol('关键提醒', group['prioritySignalCount']),
        ],
      ),
    );
  }

  Widget _statCol(String label, Object? value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            // H5 `formatCount`：null 显示 `--`。0 是有效数据，两者含义不同。
            value is int ? '$value' : '--',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 平台分布。
  ///
  /// 全局覆盖把它从卡片改成**透明 + 仅上边框**：
  /// `.groups-page .dist-card { padding: 16px 0; border: 0;
  /// border-top: 1px solid var(--nm-divider); }`
  Widget _distributionCard() {
    final rows = _distribution;
    if (rows.isEmpty) return const SizedBox.shrink();
    final total = _groups.isEmpty ? 1 : _groups.length;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '平台分布',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          for (final row in rows) _distRow(row.config, row.count, total),
        ],
      ),
    );
  }

  Widget _distRow(PlatformConfig config, int count, int total) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // H5 用 `${tagColor}1A`（约 10% 不透明度）做浅底。
              color: config.tagColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(config.icon, size: 14, color: config.tagColor),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 76,
            child: Text(
              config.name,
              style: const TextStyle(fontSize: 14, color: NmTokens.gray700),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              child: Container(
                height: 8,
                color: NmTokens.gray200,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (count / total).clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: config.gradient),
                      borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 44,
            child: Text(
              '$count 个',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
