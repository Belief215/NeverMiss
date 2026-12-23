import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_swipe_action.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'timeline_sheet.dart';

/// 首页。对应 `frontend/src/components/DailyBriefing/DailyBriefing.vue`。
///
/// 本次按 H5 逐项对齐结构、样式与动画。**顺序即版面顺序**：
/// 页头（标题+日期+渐变图标）→ Today 信号行 → AI 每日总结卡（渐变+光斑）
/// → 今日关键任务（左滑卡片、优先级左边框、头像组）→ 工作日程表（月历）
/// → 今日收集的文件（横向画廊）→ AI 智能驱动横幅。
///
/// 与 H5 的对应关系逐条写在各私有方法上，便于核对。
///
/// 不做的事：不写死统计、不生成虚构摘要、不伪造文件。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.client});

  final NmClient client;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final HomeApi _api = HomeApi(widget.client);

  DailySummary? _summary;
  List<ExtractedItem> _tasks = const [];
  List<FileInfo> _files = const [];
  bool _summaryExpanded = false;

  /// 各区块独立的加载/失败态。H5 每个区块各自管辖，**互不牵连**——
  /// 日程失败不影响摘要，文件失败不影响任务。
  bool _tasksLoading = true;
  String _tasksError = '';
  bool _filesLoading = true;
  String _filesError = '';
  bool _scheduleLoading = true;
  String _scheduleError = '';
  bool _summaryLoading = true;
  String _summaryError = '';

  /// 当前查看的月份（默认当月）。
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<ExtractedItem> _schedule = const [];
  int? _selectedDay;

  @override
  void initState() {
    super.initState();
    // 先用缓存渲染四个区块，再并发刷新——避免切回首页时逐块闪空。
    _restoreFromCache();
    _loadAll();
  }

  /// 从缓存恢复四个区块。
  ///
  /// 逐块独立恢复：某一块缓存损坏或缺失**不影响**其余三块，
  /// 与 H5「每个区块各自管辖、互不牵连」的约定一致。
  void _restoreFromCache() {
    try {
      final tasks = PageCache.read<List<dynamic>>(CacheKeys.homeTasks);
      if (tasks != null) {
        _tasks = [
          for (final t in tasks.whereType<Map<String, dynamic>>())
            ExtractedItem.fromJson(t),
        ];
        _tasksLoading = false;
      }
    } catch (_) {/* 该块缓存不可用则走网络 */}

    try {
      final files = PageCache.read<List<dynamic>>(CacheKeys.homeFiles);
      if (files != null) {
        _files = [
          for (final f in files.whereType<Map<String, dynamic>>())
            FileInfo.fromJson(f),
        ];
        _filesLoading = false;
      }
    } catch (_) {}

    try {
      final schedule = PageCache.read<List<dynamic>>(CacheKeys.homeSchedule);
      if (schedule != null) {
        _schedule = [
          for (final d in schedule.whereType<Map<String, dynamic>>())
            ExtractedItem.fromJson(d),
        ];
        _scheduleLoading = false;
      }
    } catch (_) {}

    try {
      final summary = PageCache.read<Map<String, dynamic>>(CacheKeys.homeSummary);
      if (summary != null) {
        _summary = DailySummary.fromJson(summary);
        _summaryLoading = false;
      }
    } catch (_) {}
  }

  /// H5 `onMounted` 并发拉四个接口，各自独立失败。
  Future<void> _loadAll() async {
    await Future.wait([
      _loadSummary(),
      _loadTasks(),
      _loadFiles(),
      _loadSchedule(),
    ]);
  }

  Future<void> _loadSummary() async {
    setState(() {
      _summaryLoading = _summary == null;
      _summaryError = '';
    });
    try {
      final raw = await _api.dailySummary();
      if (!mounted) return;
      final summary = DailySummary.fromJson(raw);
      setState(() => _summary = summary);
      unawaited(PageCache.write(CacheKeys.homeSummary, summary.toJson()));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _summary = null;
        // H5 文案：'今日 AI 摘要暂时无法加载。'
        _summaryError = '今日 AI 摘要暂时无法加载。';
      });
    } finally {
      if (mounted) setState(() => _summaryLoading = false);
    }
  }

  Future<void> _loadTasks() async {
    setState(() {
      // 有缓存时不显示加载态（列表保持可见），否则会闪一下。
      _tasksLoading = _tasks.isEmpty;
      _tasksError = '';
    });
    try {
      final raw = await _api.keyTasks();
      if (!mounted) return;
      final tasks = PageDto<ExtractedItem>.fromJson(raw, ExtractedItem.fromJson).rows;
      setState(() => _tasks = tasks);
      unawaited(PageCache.write(
        CacheKeys.homeTasks,
        [for (final t in tasks) t.toJson()],
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _tasks = const [];
        _tasksError = '今日关键任务暂时无法加载。';
      });
    } finally {
      if (mounted) setState(() => _tasksLoading = false);
    }
  }

  Future<void> _loadFiles() async {
    setState(() {
      _filesLoading = _files.isEmpty;
      _filesError = '';
    });
    try {
      final raw = await _api.collectedFiles();
      if (!mounted) return;
      final files = raw.whereType<Map<String, dynamic>>().map(FileInfo.fromJson).toList();
      setState(() => _files = files);
      unawaited(PageCache.write(
        CacheKeys.homeFiles,
        [for (final f in files) f.toJson()],
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _files = const [];
        _filesError = '今日文件暂时无法加载。';
      });
    } finally {
      if (mounted) setState(() => _filesLoading = false);
    }
  }

  /// H5 `loadScheduleData`：按 `YYYY-MM` 查询整月。
  Future<void> _loadSchedule() async {
    setState(() {
      _scheduleLoading = _schedule.isEmpty;
      _scheduleError = '';
    });
    try {
      final dateStr =
          '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
      final raw = await _api.workSchedule(dateStr);
      if (!mounted) return;
      final schedule =
          raw.whereType<Map<String, dynamic>>().map(ExtractedItem.fromJson).toList();
      setState(() => _schedule = schedule);
      unawaited(PageCache.write(
        CacheKeys.homeSchedule,
        [for (final d in schedule) d.toJson()],
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _schedule = const [];
        _scheduleError = '加载日程失败';
      });
    } finally {
      if (mounted) setState(() => _scheduleLoading = false);
    }
  }

  // ---------------------------------------------------------------------------
  // 派生数据（对应 H5 的 computed）
  // ---------------------------------------------------------------------------

  /// H5 `formattedDate`：`2026年9月25日 星期五`。
  String get _formattedDate {
    const week = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    final now = DateTime.now();
    return '${now.year}年${now.month}月${now.day}日 ${week[now.weekday % 7]}';
  }

  /// H5 `summaryStats`：任务数 / 紧急数 / 文件数。
  int get _urgentCount =>
      _tasks.where((t) => t.urgent || t.expired).length;

  /// 某天是否有日程。H5 用 `dueTime` 的日/月/年三重匹配。
  List<ExtractedItem> _itemsOn(int day) => _schedule.where((t) {
        final d = t.dueTime;
        return d != null &&
            d.day == day &&
            d.month == _month.month &&
            d.year == _month.year;
      }).toList();

  bool _hasDeadline(int day) => _itemsOn(day).isNotEmpty;

  /// H5 `getHighestPriority`：全完成 → muted；含 P0/P1 → high；含 P2 → medium；否则 low。
  NmPriorityLevel _dayPriority(int day) {
    final items = _itemsOn(day);
    if (items.isEmpty) return NmPriorityLevel.low;
    if (items.every((t) => t.done || t.expired)) return NmPriorityLevel.muted;
    final priorities = items.map((t) => t.priority).toList();
    if (priorities.any((p) => p == 'P0' || p == 'P1')) return NmPriorityLevel.high;
    if (priorities.any((p) => p == 'P2')) return NmPriorityLevel.medium;
    return NmPriorityLevel.low;
  }

  /// H5 `dailySummaryStatusText`。
  String get _summaryStatusText {
    if (_summaryLoading) return 'AI 摘要加载中';
    if (_summaryError.isNotEmpty) return 'AI 摘要加载失败';
    final s = _summary;
    if (s == null) return '今日未生成';
    return s.statusText.isNotEmpty ? s.statusText : '今日未生成';
  }

  /// H5 `dailySummaryText`：只有 today && status==2 && 有正文才显示正文。
  String get _summaryText {
    final s = _summary;
    if (s != null && s.today && s.status == 2 && s.summaryText.isNotEmpty) {
      return s.summaryText;
    }
    if (s != null && s.statusText.isNotEmpty) return s.statusText;
    return '今日 AI 摘要尚未生成。';
  }

  /// H5 按钮显隐条件：非加载、无错误、today、status==2、有正文。
  bool get _showToggle {
    final s = _summary;
    return !_summaryLoading &&
        _summaryError.isEmpty &&
        s != null &&
        s.today &&
        s.status == 2 &&
        s.summaryText.isNotEmpty;
  }

  void _prevMonth() {
    setState(() {
      _month = DateTime(_month.year, _month.month - 1);
      _selectedDay = null;
    });
    _loadSchedule();
  }

  void _nextMonth() {
    setState(() {
      _month = DateTime(_month.year, _month.month + 1);
      _selectedDay = null;
    });
    _loadSchedule();
  }

  void _showDay(int day) {
    setState(() => _selectedDay = day);
    TimelineSheet.show(
      context,
      dateDisplay: '${_month.month}月$day日',
      tasks: _itemsOn(day),
    );
  }

  void _completeTask(ExtractedItem task) {
    // H5 `completeTask` 仅本地移除并提示，未调用后端接口。
    setState(() => _tasks = _tasks.where((t) => t.id != task.id).toList());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('任务已标记处理')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _todaySignalRow(),
          _summaryCard(),
          _taskSection(),
          _calendarSection(),
          _fileSection(),
          _infoBanner(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1) 页头。H5 `.header` / `.header-content` / `.header-icon`
  // ---------------------------------------------------------------------------
  Widget _header() {
    return Padding(
      // H5: .header { padding-top: 16px; margin-bottom: 16px; }
      // 移动端去掉 top：H5 的 16px 是为避开浏览器视口，原生 App 由 SafeArea
      // 负责，再叠加会多出一截空白。其余页面的 header 在各自迁移时同步处理。
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '每日简报',
                  // 字号/字重由 workspace 统一层提供（21px / 700）。
                  style: TextStyle(
                    fontSize: NmTokens.headerTitleSize,
                    fontWeight: NmTokens.headerTitleWeight,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                // H5 副标题是**日期**（formattedDate），不是宣传文案。
                Text(
                  _formattedDate,
                  style: const TextStyle(fontSize: 14, color: NmTokens.textSecondary),
                ),
              ],
            ),
          ),
          _headerIcon(),
        ],
      ),
    );
  }

  /// H5 `.header-icon`：48×48、渐变底、lg 圆角、elevated 阴影、
  /// 按压 scale(0.92)（emphasis 曲线）。
  Widget _headerIcon() {
    return NmPressable(
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [NmTokens.blue600, NmTokens.indigo600],
          ),
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          boxShadow: const [
            BoxShadow(
              color: Color(0x8C2563EB),
              offset: Offset(0, 8),
              blurRadius: 20,
              spreadRadius: -10,
            ),
          ],
        ),
        child: const Icon(Icons.auto_awesome, size: 24, color: NmTokens.textInverse),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2) Today / Workspace 信号行。H5 `.home-signal-row`（见 workspace.scss）
  // ---------------------------------------------------------------------------
  Widget _todaySignalRow() {
    final now = DateTime.now();
    final taskText = _tasksLoading || _tasksError.isNotEmpty ? '—' : '${_tasks.length}';
    final fileText = _filesLoading || _filesError.isNotEmpty ? '—' : '${_files.length}';
    final desc = _tasksLoading
        ? '正在整理待办'
        : _tasksError.isNotEmpty
            ? '待办暂不可用'
            : _urgentCount > 0
                ? '$_urgentCount 项紧急待办需要关注'
                : '暂无紧急待办';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: NmTokens.blue50,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: NmTokens.blue100),
      ),
      child: Row(
        children: [
          // H5 `.home-date-mark`：42×42、blue-600、含「日」与「今日」。
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: NmTokens.blue600,
              borderRadius: BorderRadius.circular(NmTokens.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${now.day}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: NmTokens.textInverse,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 3),
                const Text('今日',
                    style: TextStyle(fontSize: 9, color: NmTokens.textInverse)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TODAY / WORKSPACE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: NmTokens.blue600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$taskText 项任务 · $fileText 个文件',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
              ],
            ),
          ),
          const Icon(Icons.auto_awesome, size: 18, color: NmTokens.blue600),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3) AI 每日总结卡。H5 `.ai-card`：渐变底 + 两个模糊光斑 + 20px 内距
  // ---------------------------------------------------------------------------
  Widget _summaryCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [NmTokens.blue600, NmTokens.indigo600],
        ),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        boxShadow: NmTokens.shadowElevated,
      ),
      child: Stack(
        children: [
          // H5 `.blob-1` / `.blob-2`：白色 10%、blur 40px 的装饰光斑。
          // 用 ClipRRect 保证不出圆角。
          Positioned(
            top: -30,
            right: -30,
            child: _blob(128),
          ),
          Positioned(
            bottom: -30,
            left: -30,
            child: _blob(96),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                    child: const Icon(Icons.auto_awesome,
                        size: 16, color: NmTokens.textInverse),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AI 每日总结',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: NmTokens.textInverse,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.refresh,
                                size: 12, color: Color(0xCCFFFFFF)),
                            const SizedBox(width: 4),
                            Text(
                              _summaryStatusText,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xCCFFFFFF),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // H5 `.briefing-reading`：折叠时 4 行截断。
              Text(
                _summaryLoading ? '正在整理今日摘要...' : _summaryError.isNotEmpty ? _summaryError : _summaryText,
                maxLines: _summaryExpanded ? null : 4,
                overflow: _summaryExpanded ? null : TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.85,
                  color: NmTokens.textInverse,
                ),
              ),
              if (_showToggle) ...[
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => setState(() => _summaryExpanded = !_summaryExpanded),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(double.infinity, NmTokens.touchTarget),
                    alignment: Alignment.centerLeft,
                  ),
                  child: Row(
                    children: [
                      Text(
                        _summaryExpanded ? '收起' : '查看完整总结',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: NmTokens.textInverse,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        _summaryExpanded ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: NmTokens.textInverse,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _blob(double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0x1AFFFFFF),
        shape: BoxShape.circle,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4) 今日关键任务。H5 `.section-header` + `.task-list-v2` + `.v2-task-item`
  // ---------------------------------------------------------------------------
  Widget _taskSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, size: 20, color: NmTokens.red500),
              const SizedBox(width: 8),
              const Text(
                '今日关键任务',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              // H5 `.badge.badge-red-light`：红底浅色 + 红字。
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: NmTokens.red100,
                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                ),
                child: Text(
                  '${_tasks.length} 项待办',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: NmTokens.red700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_tasksLoading)
            const NmStateView.loading(title: '正在加载今日关键任务…')
          else if (_tasksError.isNotEmpty)
            NmStateView.error(title: _tasksError, onRetry: _loadTasks)
          else if (_tasks.isEmpty)
            // 保留带图标的空态（比 H5 的纯文字信息更完整），并居中。
            const NmStateView.empty(
              icon: Icons.check_circle_outline,
              title: '今日暂无待处理任务',
              description: '群聊中出现任务、日程或文件时会自动汇总到这里。',
            )
          else
            // H5: gap 12px，每项错峰 80ms。
            Column(
              children: [
                for (var i = 0; i < _tasks.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == _tasks.length - 1 ? 0 : 12),
                    // H5 首页的滑动参数：阈值 -80、无阻尼、严格相等判定。
                    child: NmSwipeAction(
                      actionLabel: '标记已处理',
                      threshold: -80,
                      withResistance: false,
                      strictEquality: true,
                      onAction: () => _completeTask(_tasks[i]),
                      child: _taskCard(_tasks[i]),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// H5 `.v2-task-item`：白底、md 圆角、左侧 4px 语义边框、14/16 内距。
  /// H5 `.v2-task-item`：白底、md 圆角、左侧 4px 语义边框、14/16 内距。
  Widget _taskCard(ExtractedItem task) {
    final expired = task.expired;
    // H5 `getTaskTimeVisual` 的边框语义：过期/紧急→红，有截止→橙，其余→蓝。
    final borderColor = expired || task.urgent
        ? NmTokens.red500
        : task.dueTime != null
            ? NmTokens.orange500
            : NmTokens.blue600;
    final platform = platformVisualOf(task.platformType);
    final accent = expired || task.urgent
        ? NmTokens.red600
        : task.dueTime != null
            ? NmTokens.orange600
            : NmTokens.blue600;
    final accentBg = expired || task.urgent
        ? NmTokens.red50
        : task.dueTime != null
            ? NmTokens.orange50
            : NmTokens.blue50;
    final platformBg = switch (platform.text) {
      'blue' => NmTokens.blue100,
      'green' => NmTokens.green100,
      _ => NmTokens.purple100,
    };
    final platformFg = switch (platform.text) {
      'blue' => NmTokens.blue600,
      'green' => NmTokens.green600,
      _ => NmTokens.purple600,
    };
    final owners = task.owners.take(3).toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        boxShadow: NmTokens.shadowCard,
        border: Border(left: BorderSide(color: borderColor, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.title.isEmpty ? '未命名任务' : task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // H5 `.v2-platform-icon`：18×18 单字平台角标。
                    Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: platformBg,
                        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                      ),
                      child: Text(
                        platform.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: platformFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // H5 `.v2-time-badge`：时间语义胶囊。
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.access_time, size: 12, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            _taskTimeText(task),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (task.groupName.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      // H5 `.v2-group-name::before` 的「•」分隔符。
                      Text(
                        '• ${task.groupName}',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                    const Spacer(),
                    if ((task.fileCount ?? 0) > 0) ...[
                      const Icon(Icons.attach_file, size: 12, color: NmTokens.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        '${task.fileCount}',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // H5 `.v2-avatar-group`：负责人首字头像，最多 3 个，重叠 -10px。
          if (owners.isNotEmpty) ...[
            const SizedBox(width: 12),
            SizedBox(
              width: 28.0 + (owners.length - 1) * 18.0,
              height: 28,
              child: Stack(
                children: [
                  for (var i = 0; i < owners.length; i++)
                    Positioned(
                      left: i * 18.0,
                      child: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: [
                            NmTokens.blue500,
                            NmTokens.purple500,
                            NmTokens.orange500,
                            NmTokens.green500,
                          ][i % 4],
                          shape: BoxShape.circle,
                          border: Border.all(color: NmTokens.bgCard, width: 2),
                        ),
                        child: Text(
                          owners[i].isEmpty ? '未' : owners[i].substring(0, 1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: NmTokens.textInverse,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
  /// H5 `getTaskTimeVisual` 的时间文案。
  ///
  /// 已过期 → 「已过期」；有截止时间：今天且 ≤8 小时 → 「仅剩 N 小时」，
  /// 今天 → 「今天 HH:mm」，其他 → 「MM-DD HH:mm」；无截止 → 状态描述。
  String _taskTimeText(ExtractedItem task) {
    if (task.expired) return '已过期';
    final due = task.dueTime;
    if (due == null) {
      return task.statusDesc.isNotEmpty ? task.statusDesc : '待处理';
    }
    final now = DateTime.now();
    final sameDay = due.year == now.year && due.month == now.month && due.day == now.day;
    final hh = due.hour.toString().padLeft(2, '0');
    final mm = due.minute.toString().padLeft(2, '0');
    if (sameDay) {
      final hours = due.difference(now).inHours;
      if (hours > 0 && hours <= 8) return '仅剩 $hours 小时';
      return '今天 $hh:$mm';
    }
    final mo = due.month.toString().padLeft(2, '0');
    final d = due.day.toString().padLeft(2, '0');
    return '$mo-$d $hh:$mm';
  }

  // ---------------------------------------------------------------------------
  // 5) 工作日程表。H5 `.cal-header` + `.sleek-calendar-card` + `.cal-cell`
  // ---------------------------------------------------------------------------
  Widget _calendarSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 20, color: NmTokens.blue500),
                const SizedBox(width: 8),
                const Text(
                  '工作日程表',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const Spacer(),
                // H5 `.cal-nav`：细边框控制组，含两个 36×36 按钮与月份标签。
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: NmTokens.borderLight),
                    borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    color: NmTokens.bgCard,
                  ),
                  child: Row(
                    children: [
                      _navButton(Icons.chevron_left, _prevMonth),
                      SizedBox(
                        width: 76,
                        child: Text(
                          '${_month.year}年 ${_month.month}月',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: NmTokens.textPrimary,
                          ),
                        ),
                      ),
                      _navButton(Icons.chevron_right, _nextMonth),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // H5 `.sleek-calendar-card`：透明底、上下细线、无圆角无阴影。
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: NmTokens.divider),
                bottom: BorderSide(color: NmTokens.divider),
              ),
            ),
            child: Column(
              children: [
                // 星期表头
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (final d in ['日', '一', '二', '三', '四', '五', '六'])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              d,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: NmTokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _monthGrid(),
              ],
            ),
          ),
          if (_scheduleLoading)
            const NmStateView.loading(title: '正在加载工作日程…')
          else if (_scheduleError.isNotEmpty)
            NmStateView.error(title: _scheduleError, onRetry: _loadSchedule),
        ],
      ),
    );
  }

  Widget _navButton(IconData icon, VoidCallback onTap) {
    return NmPressable(
      onTap: onTap,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(icon, size: 18, color: NmTokens.gray500),
      ),
    );
  }

  /// H5 固定 42 格（6 周 × 7 天），前置上月尾部、后置下月头部。
  Widget _monthGrid() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final prevDays = DateTime(_month.year, _month.month, 0).day;
    final leading = first.weekday % 7; // 周日为 0

    final today = DateTime.now();
    final isCurrentMonth =
        today.year == _month.year && today.month == _month.month;

    final cells = <Widget>[];
    for (var i = leading - 1; i >= 0; i--) {
      cells.add(_dayCell(prevDays - i, current: false, today: false, day: 0));
    }
    for (var d = 1; d <= daysInMonth; d++) {
      final isToday = isCurrentMonth && d == today.day;
      cells.add(_dayCell(d, current: true, today: isToday, day: d));
    }
    final remaining = 42 - cells.length;
    for (var d = 1; d <= remaining; d++) {
      cells.add(_dayCell(d, current: false, today: false, day: 0));
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      children: cells,
    );
  }

  /// H5 `.cal-cell`：aspect-ratio 1、顶部对齐（文字在顶部而非居中）、
  /// 非当月 opacity 0.3、今天蓝底白字、有任务时底部彩色圆点。
  Widget _dayCell(int label, {required bool current, required bool today, required int day}) {
    final hasDeadline = current && _hasDeadline(day);
    final selected = current && _selectedDay == day;

    return Opacity(
      opacity: current ? 1 : 0.3,
      child: GestureDetector(
        onTap: hasDeadline ? () => _showDay(day) : null,
        child: Container(
          decoration: BoxDecoration(
            color: today
                ? NmTokens.blue600
                : selected
                    ? NmTokens.blue50
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            border: selected && !today
                ? Border.all(color: NmTokens.blue600)
                : null,
          ),
          child: Column(
            children: [
              const SizedBox(height: 6),
              Text(
                '$label',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: today ? FontWeight.w600 : FontWeight.w500,
                  color: today ? NmTokens.textInverse : NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              if (hasDeadline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _priorityDotColor(_dayPriority(day)),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _priorityDotColor(NmPriorityLevel level) => switch (level) {
        NmPriorityLevel.high => NmTokens.red500,
        NmPriorityLevel.medium => NmTokens.orange500,
        NmPriorityLevel.low => NmTokens.green500,
        NmPriorityLevel.muted => NmTokens.gray300,
      };

  // ---------------------------------------------------------------------------
  // 6) 今日收集的文件。H5 `.file-scroll-gallery` 横向画廊 + 150px 卡片
  // ---------------------------------------------------------------------------
  Widget _fileSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '今日收集的文件',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: NmTokens.bgSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                ),
                child: Text(
                  '${_files.length} 个文件',
                  style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_filesLoading)
            const NmStateView.loading(title: '正在加载今日文件…')
          else if (_filesError.isNotEmpty)
            NmStateView.error(title: _filesError, onRetry: _loadFiles)
          else if (_files.isEmpty)
            const NmStateView.empty(
              icon: Icons.folder_open_outlined,
              title: '今日暂无同步完成的文件',
              description: '群聊中的附件同步完成后会出现在这里。',
            )
          else
            // H5 `scroll-view scroll-x` + `white-space: nowrap`
            SizedBox(
              height: 148,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _fileCard(_files[i], i),
              ),
            ),
        ],
      ),
    );
  }

  /// H5 `.file-item`：宽 150、四色渐变底轮换、左上来源标签、右上云转存、
  /// 图标方块、文件名、大小·相对时间。
  Widget _fileCard(FileInfo file, int index) {
    // H5 `getFileVisualStyle`：按 index 轮换红蓝紫绿。
    const pool = [
      (bg: NmTokens.red50, border: NmTokens.red100, dot: NmTokens.red500, icon: NmTokens.red600),
      (bg: NmTokens.blue50, border: NmTokens.blue100, dot: NmTokens.blue500, icon: NmTokens.blue600),
      (bg: NmTokens.purple50, border: NmTokens.purple100, dot: NmTokens.purple500, icon: NmTokens.purple600),
      (bg: NmTokens.green50, border: NmTokens.green100, dot: NmTokens.green500, icon: NmTokens.green600),
    ];
    final style = pool[index % pool.length];

    return NmPressable(
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${file.name} 已收录，AI 正在学习')),
      ),
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [style.bg, NmTokens.bgCard],
          ),
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          border: Border.all(color: style.border),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 来源标签：圆点 + 群名 + 底部分隔线
                Container(
                  padding: const EdgeInsets.only(bottom: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NmTokens.borderSoft)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: style.dot, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          file.groupName.isEmpty ? '未命名群组' : file.groupName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: NmTokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: style.bg,
                    borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                  ),
                  child: Icon(Icons.insert_drive_file_outlined, size: 16, color: style.icon),
                ),
                const SizedBox(height: 4),
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${file.size} · ${relativeUploadTime(file.uploadTime)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
              ],
            ),
            // H5 `.cloud-save-btn`：右上角圆形转存按钮。
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: const Color(0xE6FFFFFF),
                  shape: BoxShape.circle,
                  boxShadow: NmTokens.shadowCard,
                ),
                child: const Icon(Icons.cloud_download_outlined,
                    size: 14, color: NmTokens.gray600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 7) 底部 AI 智能驱动横幅。H5 `.info-banner`
  // ---------------------------------------------------------------------------
  Widget _infoBanner() {
    return const NmInfoCard(
      icon: Icons.auto_awesome,
      accent: NmTokens.blue600,
      title: 'AI 智能驱动',
      description: '助手正在后台监测您的群聊，并自动为您提取重要信息。',
    );
  }
}
