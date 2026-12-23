import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/preferences_store.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'insight_detail_sheet.dart';
import 'nm_insight_widgets.dart';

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

  String _filter = 'ALL';
  final Set<String> _archiving = {};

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
    setState(() {
      // 已有缓存时不显示加载态——那正是切换时"闪一下"的来源。
      _loading = !_fromCache;
      _statsLoading = !_fromCache;
      _listError = false;
    });
    try {
      final results = await Future.wait([
        _api.stats().then<Object?>((v) => v).catchError((_) => null),
        _api
            .tasksPage(filterType: _filter)
            .then<Object?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted) return;

      final statsRaw = results[0];
      final pageRaw = results[1];

      setState(() {
        // 统计非法值 → 明确错误态；**不静默降级为 0**。
        _stats = statsRaw is Map<String, dynamic> ? InsightStats.tryParse(statsRaw) : null;
        _statsError = statsRaw == null || _stats == null;

        if (pageRaw is Map<String, dynamic>) {
          _tasks = PageDto<ExtractedItem>.fromJson(pageRaw, ExtractedItem.fromJson).rows;
        } else {
          _tasks = const [];
          _listError = true;
        }
        if (_tasks.isNotEmpty || _stats != null) _fromCache = true;
      });

      // 回写缓存供下次切换直接使用。**失败不影响主流程**——缓存是优化。
      if (_stats != null) {
        unawaited(PageCache.write(CacheKeys.insightStats, _stats!.toJson()));
      }
      unawaited(PageCache.write(
        CacheKeys.insightTasks,
        [for (final t in _tasks) t.toJson()],
      ));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _statsLoading = false;
        });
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
    setState(() => _filter = key);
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

  Future<void> _archive(ExtractedItem item) async {
    final id = item.id;
    if (id == null || _archiving.contains('$id')) return;
    setState(() => _archiving.add('$id'));
    try {
      await _api.archiveTask(id);
      if (!mounted) return;
      // 归档成功后本地移除并刷新统计，避免数字与列表不一致。
      setState(() => _tasks = _tasks.where((t) => t.id != id).toList());
      await _reloadStats();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('标记处理失败，请重试')),
      );
    } finally {
      if (mounted) setState(() => _archiving.remove('$id'));
    }
  }

  Future<void> _openDetail(ExtractedItem item) async {
    await InsightDetailSheet.show(context, client: widget.client, insight: item);
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _signalBoard(),
          const SizedBox(height: 16),
          NmSegmentedFilter(
            options: _filters,
            active: _filter,
            accent: NmTokens.purple600,
            onChanged: _switchFilter,
          ),
          const SizedBox(height: 16),
          const Text(
            '待处理信号',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _list(),
          const SizedBox(height: 16),
          _infoCard(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// 页头。H5 `.header` / `.title-row` / `.page-subtitle`。
  /// 移动端不加 padding-top（H5 的 16px 是为避开浏览器视口）。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 24, color: NmTokens.purple600),
              const SizedBox(width: 8),
              Text(
                'AI 智能洞察中心',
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
              '群聊关键信息智能提取',
              style: TextStyle(fontSize: 14, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// Today's Signal 信号板。H5 `.signal-board`：紫色实底 + 左侧大数字 +
  /// 右侧两行指标 + 状态点/重试。
  Widget _signalBoard() {
    final stats = _stats;
    final unavailable = _statsLoading || _statsError;
    final placeholder = '—';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.purple700,
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        border: Border.all(color: NmTokens.purple700),
      ),
      child: Row(
        // 不能用 CrossAxisAlignment.stretch：Row 的高度由子元素决定，
        // 在 NmPage 的 Column 里拿到的是无界高度，stretch 会抛
        // BoxConstraints 断言并导致整块不渲染。两侧各自 mainAxisAlignment
        // 居中即可（H5 的 .signal-board 用 align-items: stretch，
        // 但其子元素自带 justify-content: center，视觉等价）。
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  "TODAY'S SIGNAL",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: NmTokens.purple200,
                  ),
                ),
                const SizedBox(height: 4),
                if (unavailable)
                  const Text(
                    '—',
                    style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: NmTokens.textInverse,
                    ),
                  )
                else
                  NmAnimatedNumber(
                    value: stats?.insights ?? 0,
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: NmTokens.textInverse,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                const SizedBox(height: 4),
                const Text(
                  '条值得留意的洞察',
                  style: TextStyle(fontSize: 12, color: NmTokens.purple100),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // H5 `.signal-side`：两行指标 + 状态。
          SizedBox(
            width: 132,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _statRow(
                  '高优先级',
                  // 传**数值**而非已格式化的字符串，才能做数字跳动。
                  // 三个指标都应跳动——此前只有左侧大数字有动画，右侧两个
                  // 是静态文本，属于实现遗漏。
                  value: unavailable ? null : (stats?.highPriority ?? 0),
                  placeholder: placeholder,
                ),
                const SizedBox(height: 6),
                _statRow(
                  '已分析消息',
                  value: unavailable ? null : (stats?.analyzed ?? 0),
                  placeholder: placeholder,
                ),
                const SizedBox(height: 8),
                if (_statsError)
                  GestureDetector(
                    onTap: _reloadStats,
                    child: const Row(
                      children: [
                        Icon(Icons.refresh, size: 14, color: NmTokens.textInverse),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '统计暂不可用 · 重试',
                            style: TextStyle(fontSize: 10, color: NmTokens.textInverse),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  // H5 `.signal-status`：小圆点 + 文案。
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: NmTokens.purple200,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _statsLoading ? '正在读取统计' : '今日概览',
                        style: const TextStyle(fontSize: 10, color: NmTokens.purple100),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 右侧指标行。数值经 [NmAnimatedNumber] 渲染，因此**三个指标都会跳动**。
  ///
  /// 提取为独立组件 [NmStatRow] 是为了让它可被单独测试——此前它是私有方法，
  /// 只能靠"看真机"发现右侧两个指标没动画。
  Widget _statRow(String label, {required int? value, required String placeholder}) {
    return NmStatRow(label: label, value: value, placeholder: placeholder);
  }

  Widget _list() {
    if (_loading) {
      return const NmStateView.loading(title: '加载中…');
    }
    if (_listError) {
      return NmStateView.error(
        title: '信号暂时没有加载出来',
        onRetry: _load,
        retryLabel: '重新加载',
      );
    }
    if (_tasks.isEmpty) {
      // 保留带图标的空态（H5 也有图标版，但 Flutter 版解释更完整）。
      return const NmStateView.empty(
        icon: Icons.auto_awesome,
        title: '暂无新的洞察',
        description: '当群聊中出现值得关注的任务、文件或日程时，会在这里显示。',
      );
    }

    return Column(
      children: [
        for (var i = 0; i < _tasks.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == _tasks.length - 1 ? 0 : 16),
            child: _insightCard(_tasks[i]),
          ),
      ],
    );
  }

  /// H5 `.insight-card`：白底、lg 圆角、卡片阴影、底部操作条。
  Widget _insightCard(ExtractedItem task) {
    final hasReasoning = task.aiReasoning.trim().isNotEmpty;
    final expanded = _isExpanded(task);
    final busy = _archiving.contains('${task.id}');
    final tags = _parseTags(task.tag);

    return Container(
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        boxShadow: NmTokens.shadowCard,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // H5 `.icon-square`：40×40，按重要度着渐变，白色图标。
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _importanceGradient(task.importancePercentage ?? 0),
                    ),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    boxShadow: NmTokens.shadowCard,
                  ),
                  child: Icon(_taskTypeIcon(task.itemType), size: 16, color: NmTokens.textInverse),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (tags.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final t in tags)
                              Container(
                                height: 24,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: NmTokens.bgSoft,
                                  border: Border.all(color: NmTokens.borderLight),
                                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                                ),
                                child: Text(
                                  t,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: NmTokens.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        task.title.isEmpty ? '未命名洞察' : task.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 元信息行：时间 / 消息数 / 附件数。
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _metaItem(Icons.access_time, _formatTime(task.taskCreationTime ?? task.createdAt)),
                          _metaItem(Icons.chat_bubble_outline, '${task.msgCount ?? 0} 条消息'),
                          if ((task.fileCount ?? 0) > 0)
                            _metaItem(Icons.attach_file, '${task.fileCount} 个文件'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 群聊行：平台标识 + 群名。
                      Row(
                        children: [
                          _platformBadge(task.platformType),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              task.groupName.isEmpty ? '未知群聊' : task.groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: NmTokens.textSecondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 重要度：标签 + 进度条 + 百分比。
                      Row(
                        children: [
                          const Text(
                            'AI 重要度:',
                            style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 120),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                                child: Container(
                                  height: 8,
                                  color: NmTokens.bgSoft,
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor:
                                        ((task.importancePercentage ?? 0) / 100).clamp(0.0, 1.0),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: _importanceGradient(
                                              task.importancePercentage ?? 0),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${task.importancePercentage ?? 0}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: NmTokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 分析依据折叠
          if (hasReasoning) ...[
            GestureDetector(
              onTap: () => _toggleExpanded(task),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome, size: 16, color: NmTokens.purple600),
                    const SizedBox(width: 6),
                    const Text(
                      '分析依据',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: NmTokens.purple600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: NmTokens.purple600,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [NmTokens.purple50, NmTokens.bgCard],
                    ),
                    border: Border.all(color: NmTokens.borderSoft),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.auto_awesome, size: 16, color: NmTokens.purple600),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '推荐理由:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: NmTokens.purple700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              task.aiReasoning.isEmpty ? '暂无分析说明' : task.aiReasoning,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.5,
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
          ],
          // 底部操作条：原文 / 标记处理。
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: NmTokens.bgSoft,
              border: Border(top: BorderSide(color: NmTokens.borderSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openDetail(task),
                    icon: const Icon(Icons.chat_bubble_outline,
                        size: 15, color: NmTokens.textSecondary),
                    label: const Text(
                      '原文',
                      style: TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: NmTokens.bgCard,
                      side: const BorderSide(color: NmTokens.borderLight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => _archive(task),
                    icon: const Icon(Icons.check, size: 15, color: NmTokens.textInverse),
                    label: Text(
                      busy ? '处理中...' : '标记处理',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textInverse),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: NmTokens.purple600,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: NmTokens.gray500),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: NmTokens.textMuted)),
      ],
    );
  }

  /// H5 `PlatformBadge`：平台首字 + 对应色。未知平台显示「群」。
  Widget _platformBadge(String platformType) {
    final p = platformVisualOf(platformType);
    final (bg, fg) = switch (p.text) {
      'blue' => (NmTokens.blue100, NmTokens.blue600),
      'green' => (NmTokens.green100, NmTokens.green600),
      _ => (NmTokens.purple100, NmTokens.purple600),
    };
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
      ),
      child: Text(
        p.label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  /// H5 `getImportanceGradientClass`：≥90 红、≥70 橙、≥50 蓝、其余紫。
  static List<Color> _importanceGradient(int percentage) {
    if (percentage >= 90) return const [NmTokens.red500, NmTokens.red600];
    if (percentage >= 70) return const [NmTokens.orange400, NmTokens.orange600];
    if (percentage >= 50) return const [NmTokens.blue500, NmTokens.blue600];
    return const [NmTokens.purple500, NmTokens.purple600];
  }

  /// H5 `getTaskTypeIcon`：DEADLINE→alert、TASK→file、SCHEDULE→日历、
  /// FILE→file、其余→trending。
  static IconData _taskTypeIcon(String itemType) {
    switch (itemType.toUpperCase()) {
      case 'DEADLINE':
        return Icons.error_outline;
      case 'TASK':
        return Icons.insert_drive_file_outlined;
      case 'SCHEDULE':
        return Icons.calendar_today_outlined;
      case 'FILE':
        return Icons.attach_file;
      default:
        return Icons.trending_up;
    }
  }

  /// H5 `formatTime`：HH:mm。
  static String _formatTime(DateTime? d) {
    if (d == null) return '';
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  /// H5 `parseTags`：字符串按逗号拆，数组直接用。
  static List<String> _parseTags(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    return raw
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// 页面说明卡。与首页「AI 智能驱动」、设置页「你的数据，由你决定」共用
  /// [NmInfoCard]（三者在 H5 里共用同一个渐变 token）。
  Widget _infoCard() {
    return const NmInfoCard(
      icon: Icons.auto_awesome,
      accent: NmTokens.purple600,
      title: '智能过滤已开启',
      description: 'AI 已自动为您提取群聊关键信息，并过滤了无关的闲聊内容。',
    );
  }
}

/// 信号板右侧的指标行：标签 + 数值。
///
/// 数值用 [NmAnimatedNumber] 渲染而不是 [Text]，使**每个指标都参与数字跳动**。
/// 独立成公开组件以便单测——历史缺陷正是"只有大数字有动画、右侧两个是静态
/// 文本"，而私有方法无法被直接断言。
class NmStatRow extends StatelessWidget {
  const NmStatRow({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
  });

  final String label;

  /// null 表示统计不可用，显示 [placeholder]。
  final int? value;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    const valueStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: NmTokens.textInverse,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: NmTokens.purple100),
          ),
        ),
        if (value == null)
          Text(placeholder, style: valueStyle)
        else
          NmAnimatedNumber(value: value!, style: valueStyle),
      ],
    );
  }
}
