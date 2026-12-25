import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

part 'groups_card_widgets.dart';
part 'groups_health_sections.dart';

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
    final c = context.nmColors;
    return NmPage(
      onRefresh: _load,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _sourceHealth(),
          const SizedBox(height: NmSpace.xl),
          _activeSection(),
          if (_inactiveGroups.isNotEmpty) ...[
            const SizedBox(height: NmSpace.xl),
            _inactiveSection(),
          ],
          const SizedBox(height: NmSpace.xl),
          _distributionCard(),
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                NmSpace.md,
                NmSpace.lg,
                NmSpace.md,
                NmSpace.md,
              ),
              child: Text(
                '关闭接收仅隐藏当前客户端展示，不会停止组织侧采集与处理',
                textAlign: TextAlign.center,
                style: NmTextStyles.caption.copyWith(color: c.inkPlaceholder),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
