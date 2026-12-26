import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/preferences_store.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_swipe_action.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'insight_detail_sheet.dart';
import 'nm_insight_widgets.dart';

part 'insights_card_section.dart';
part 'insights_signal_board.dart';

/// AI 洞察页。对应 `frontend/src/components/AIInsightsCenter/AIInsightsCenter.vue`。
///
/// 按 H5 逐项对齐结构、样式与动画。版面顺序：
/// 页头 → Today's Signal 信号板 → 筛选条 → 待处理信号卡片列表
/// → 加载更多 → 智能过滤说明卡。
///
/// **两处刻意的偏离（维护者授权）**：
/// 1. **筛选条重新设计**：H5 的横向滚动 chip 在 480px 下必然溢出，末尾
///    「紧急」看不到；改为等宽分段控件，见 [NmSegmentedFilter]。
/// 2. **空态保留 Flutter 版设计**（图标 + 标题 + 解释），不照搬 H5 纯文字。
class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key, required this.client});

  final NmClient client;

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  late final InsightApi _api = InsightApi(widget.client);

  bool _loading = true;
  bool _listError = false;

  InsightStats? _stats;
  bool _statsLoading = true;
  bool _statsError = false;
  List<ExtractedItem> _tasks = const [];
  int _page = 1;
  int _total = 0;
  bool _loadingMore = false;
  static const int _pageSize = 20;

  String _filter = 'ALL';
  int _requestVersion = 0;
  final Set<String> _archiving = {};
  final NmSwipeGroupController _swipeGroup = NmSwipeGroupController(null);

  @override
  void dispose() {
    _swipeGroup.dispose();
    super.dispose();
  }

  /// 展开态：默认偏好 + 按条目 ID 的显式 override（Spec 6.3）。
  /// 手动操作优先于默认偏好，分页追加与刷新都不重置。
  final Set<String> _expandedOverrides = {};
  final Set<String> _collapsedOverrides = {};

  /// 分析依据的默认展开偏好。H5 从本机偏好读取
  /// （`getExpandInsightReasoningByDefault`，按账号隔离）。
  /// 这里保持同一语义：偏好决定默认态，手动操作优先。
  bool _expandByDefault = false;

  @override
  void initState() {
    super.initState();
    // 先用缓存渲染，再后台刷新——用户看不到空白与 `—` → 数字的跳变。
    _restoreFromCache();
    _loadPreference();
    _load();
  }

  /// 缓存是否已提供数据。为 true 时不显示加载态（避免切换时闪一下）。
  bool _fromCache = false;

  void _restoreFromCache() {
    final tasks = PageCache.read<List<dynamic>>(CacheKeys.insightTasks);
    final stats = PageCache.read<Map<String, dynamic>>(CacheKeys.insightStats);
    if (tasks == null && stats == null) return;
    try {
      if (tasks != null) {
        _tasks = [
          for (final t in tasks.whereType<Map<String, dynamic>>())
            ExtractedItem.fromJson(t),
        ];
      }
      if (stats != null) _stats = InsightStats.tryParse(stats);
      _fromCache = true;
      _loading = false;
    } catch (_) {
      // 缓存结构不兼容时忽略，走正常请求。
      _tasks = const [];
      _stats = null;
      _fromCache = false;
    }
  }

  Future<void> _loadPreference() async {
    final accountId = await AuthStore.instance.accountId();
    final prefs = await PreferencesStore.read(accountId);
    if (!mounted) return;
    setState(() {
      _expandByDefault = prefs['expandInsightReasoningByDefault'] ?? false;
    });
  }

  /// H5 `filterList`：六项，含「交付物」。
  static const _filters = <String, String>{
    'ALL': '全部',
    'DEADLINE': '截止日期',
    'TASK': '任务',
    'SCHEDULE': '日程',
    'FILE': '交付物',
    'URGENT': '紧急',
  };

  Future<void> _load() async {
    final version = ++_requestVersion;
    final activeFilter = _filter;
    setState(() {
      // 已有缓存时不显示加载态——那正是切换时"闪一下"的来源。
      _loading = !(_fromCache && _tasks.isNotEmpty);
      _statsLoading = !(_fromCache && _stats != null);
      _listError = false;
      _page = 1;
      _loadingMore = false;
    });
    try {
      final results = await Future.wait([
        _api.stats().then<Object?>((v) => v).catchError((_) => null),
        _api
            .tasksPage(filterType: activeFilter, current: 1, size: _pageSize)
            .then<Object?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted || version != _requestVersion) return;

      final statsRaw = results[0];
      final pageRaw = results[1];

      setState(() {
        // 统计非法值 → 明确错误态；若已有缓存统计则保留旧值并轻提示。
        final parsedStats = statsRaw is Map<String, dynamic>
            ? InsightStats.tryParse(statsRaw)
            : null;
        if (parsedStats != null) {
          _stats = parsedStats;
          _statsError = false;
        } else if (_stats == null) {
          _statsError = true;
        }

        if (pageRaw is Map<String, dynamic>) {
          final dto = PageDto<ExtractedItem>.fromJson(
            pageRaw,
            ExtractedItem.fromJson,
          );
          _tasks = dto.rows;
          _total = pageRaw['total'] is int ? pageRaw['total'] as int : dto.rows.length;
        } else if (!(_fromCache && _tasks.isNotEmpty && activeFilter == 'ALL')) {
          _tasks = const [];
          _total = 0;
          _listError = true;
        } else {
          showNmSnackBar(context, '洞察刷新失败，已保留上次数据');
        }
        if (_tasks.isNotEmpty || _stats != null) _fromCache = true;
      });

      // 回写缓存：统计常写；列表仅在「全部」筛选下写，避免子筛选污染默认全量缓存。
      if (_stats != null) {
        unawaited(PageCache.write(CacheKeys.insightStats, _stats!.toJson()));
      }
      if (activeFilter == 'ALL' && pageRaw is Map<String, dynamic>) {
        unawaited(PageCache.write(
          CacheKeys.insightTasks,
          [for (final t in _tasks) t.toJson()],
        ));
      }
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() {
          _loading = false;
          _statsLoading = false;
        });
      }
    }
  }

  bool get _hasMore => _total > _tasks.length;

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final version = _requestVersion;
    final nextPage = _page + 1;
    setState(() => _loadingMore = true);
    try {
      final pageRaw = await _api.tasksPage(
        filterType: _filter,
        current: nextPage,
        size: _pageSize,
      );
      if (!mounted || version != _requestVersion) return;
      final dto = PageDto<ExtractedItem>.fromJson(
        pageRaw,
        ExtractedItem.fromJson,
      );
      final existingIds = {for (final t in _tasks) t.id};
      final appended = [
        for (final r in dto.rows)
          if (r.id == null || !existingIds.contains(r.id)) r,
      ];
      setState(() {
        _page = nextPage;
        _tasks = [..._tasks, ...appended];
        _total = pageRaw['total'] is int ? pageRaw['total'] as int : _tasks.length;
      });
    } catch (_) {
      if (!mounted) return;
      showNmSnackBar(context, '加载更多失败，请重试');
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _reloadStats() async {
    setState(() {
      _statsLoading = true;
      _statsError = false;
    });
    try {
      final raw = await _api.stats();
      if (!mounted) return;
      setState(() => _stats = InsightStats.tryParse(raw));
      if (_stats == null) setState(() => _statsError = true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _statsError = true);
    } finally {
      if (mounted) setState(() => _statsLoading = false);
    }
  }

  void _switchFilter(String key) {
    if (_filter == key) return;
    setState(() {
      _filter = key;
      _tasks = const [];
      _total = 0;
      _page = 1;
    });
    _load();
  }

  /// H5 `isInsightExpanded`：显式 override 优先，否则用默认偏好。
  bool _isExpanded(ExtractedItem item) {
    final id = '${item.id}';
    if (_expandedOverrides.contains(id)) return true;
    if (_collapsedOverrides.contains(id)) return false;
    return _expandByDefault;
  }

  void _toggleExpanded(ExtractedItem item) {
    final id = '${item.id}';
    setState(() {
      if (_isExpanded(item)) {
        _expandedOverrides.remove(id);
        _collapsedOverrides.add(id);
      } else {
        _collapsedOverrides.remove(id);
        _expandedOverrides.add(id);
      }
    });
  }

  Future<bool> _archive(ExtractedItem item) async {
    final id = item.id;
    if (id == null || _archiving.contains('$id')) return false;
    setState(() => _archiving.add('$id'));
    try {
      await _api.archiveTask(id);
      if (!mounted) return false;
      // 归档成功后本地移除并刷新统计，避免数字与列表不一致。
      setState(() => _tasks = _tasks.where((t) => t.id != id).toList());
      await _reloadStats();
      return true;
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('标记处理失败，请重试')),
      );
      return false;
    } finally {
      if (mounted) setState(() => _archiving.remove('$id'));
    }
  }

  Future<void> _openDetail(ExtractedItem item) async {
    await InsightDetailSheet.show(
      context,
      client: widget.client,
      insight: item,
      onArchive: () => _archive(item),
    );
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
          _signalBoard(),
          const SizedBox(height: NmSpace.md),
          NmSegmentedFilter(
            options: _filters,
            active: _filter,
            accent: c.brand,
            onChanged: _switchFilter,
          ),
          const SizedBox(height: NmSpace.xl),
          NmSectionHeader(
            title: '待处理信号',
            icon: Icons.auto_awesome_outlined,
            accent: c.brand,
            trailing: NmBadge(
              label: '${_tasks.length} 条',
              tone: NmBadgeTone.neutral,
            ),
          ),
          _list(),
          const SizedBox(height: NmSpace.md),
        ],
      ),
    );
  }
}
