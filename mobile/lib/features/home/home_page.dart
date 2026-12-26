import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/document_api.dart';
import '../../api/home_api.dart';
import '../../core/auth_store.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../core/preferences_store.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_swipe_action.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import '../insights/insight_detail_sheet.dart';
import 'home_file_detail_sheet.dart';
import 'timeline_sheet.dart';

part 'home_header_summary.dart';
part 'home_tasks_section.dart';
part 'home_calendar_files.dart';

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
  late final InsightApi _insightApi = InsightApi(widget.client);
  late final DocumentApi _documentApi = DocumentApi(widget.client);
  final DownloadService _downloadService = DownloadService();
  final Set<String> _completing = {};

  DailySummary? _summary;
  List<ExtractedItem> _tasks = const [];
  List<FileInfo> _files = const [];
  late bool _summaryExpanded;
  bool _summaryToggledByUser = false;
  bool _generatingSummary = false;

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

  /// 任务左滑快捷操作互斥控制器（滑开新项自动收起旧项）。
  final NmSwipeGroupController _swipeGroup = NmSwipeGroupController(null);

  void _update(VoidCallback fn) => setState(fn);

  @override
  void dispose() {
    _swipeGroup.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final peeked = PreferencesStore.peek(AuthStore.instance.accountIdSync);
    _summaryExpanded = peeked?['expandDailySummaryByDefault'] ?? false;
    // 先用缓存渲染四个区块，再并发刷新——避免切回首页时逐块闪空。
    _restoreFromCache();
    _loadPreference();
    _loadAll();
  }

  Future<void> _loadPreference() async {
    final accountId = await AuthStore.instance.accountId();
    final prefs = await PreferencesStore.read(accountId);
    if (!mounted || _summaryToggledByUser) return;
    final next = prefs['expandDailySummaryByDefault'] ?? false;
    if (next != _summaryExpanded) {
      setState(() => _summaryExpanded = next);
    }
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
      // 有缓存数据时保留已有摘要，仅轻提示而不把画面清空成失败态。
      if (_summary != null) {
        showNmSnackBar(context, '今日摘要刷新失败，已保留上次内容');
      } else {
        setState(() => _summaryError = '今日 AI 摘要暂时无法加载。');
      }
    } finally {
      if (mounted) setState(() => _summaryLoading = false);
    }
  }

  Future<void> _generateDailySummary() async {
    if (_generatingSummary) return;
    setState(() {
      _generatingSummary = true;
      _summaryError = '';
    });
    try {
      final raw = await _api.generateDailySummary();
      if (!mounted) return;
      final generated = DailySummary.fromJson(raw);
      setState(() => _summary = generated);
      unawaited(PageCache.write(CacheKeys.homeSummary, generated.toJson()));
      showNmSnackBar(context, '已触发今日摘要生成');
    } catch (_) {
      if (!mounted) return;
      showNmSnackBar(context, '生成今日摘要失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _generatingSummary = false);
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
      if (_tasks.isEmpty) {
        setState(() => _tasksError = '今日关键任务暂时无法加载。');
      }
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
      if (_files.isEmpty) {
        setState(() => _filesError = '今日文件暂时无法加载。');
      }
    } finally {
      if (mounted) setState(() => _filesLoading = false);
    }
  }

  bool get _isViewingCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  /// H5 `loadScheduleData`：按 `YYYY-MM` 查询整月。
  Future<void> _loadSchedule() async {
    final isCurrent = _isViewingCurrentMonth;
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
      // 仅在查看当月时回写缓存，防止切到其他月份后污染首屏当月日程缓存。
      if (isCurrent) {
        unawaited(PageCache.write(
          CacheKeys.homeSchedule,
          [for (final d in schedule) d.toJson()],
        ));
      }
    } catch (_) {
      if (!mounted) return;
      if (_schedule.isEmpty) {
        setState(() => _scheduleError = '加载日程失败');
      }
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

  /// 是否显示手动生成今日总结入口。
  bool get _canGenerateSummary {
    if (_summaryLoading || _summaryError.isNotEmpty) return false;
    final s = _summary;
    return s == null || !s.today || s.status != 2 || s.summaryText.isEmpty;
  }

  void _prevMonth() {
    setState(() {
      _month = DateTime(_month.year, _month.month - 1);
      _selectedDay = null;
      _schedule = const [];
    });
    _loadSchedule();
  }

  void _nextMonth() {
    setState(() {
      _month = DateTime(_month.year, _month.month + 1);
      _selectedDay = null;
      _schedule = const [];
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

  Future<void> _openTaskDetail(ExtractedItem task) async {
    await InsightDetailSheet.show(
      context,
      client: widget.client,
      insight: task,
      onArchive: () => _completeTask(task),
    );
  }

  Future<bool> _completeTask(ExtractedItem task) async {
    final id = task.id;
    if (id == null || _completing.contains('$id')) return false;
    setState(() => _completing.add('$id'));
    try {
      await _insightApi.archiveTask(id);
      if (!mounted) return false;
      final remaining = _tasks.where((t) => t.id != id).toList();
      setState(() => _tasks = remaining);
      unawaited(PageCache.write(
        CacheKeys.homeTasks,
        [for (final t in remaining) t.toJson()],
      ));
      showNmSnackBar(context, '任务已标记处理');
      return true;
    } catch (_) {
      if (!mounted) return false;
      showNmSnackBar(context, '标记处理失败，请重试');
      return false;
    } finally {
      if (mounted) setState(() => _completing.remove('$id'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      onRefresh: _loadAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _todaySignalRow(),
          _summaryCard(),
          _taskSection(),
          _calendarSection(),
          _fileSection(),
          const SizedBox(height: NmSpace.md),
        ],
      ),
    );
  }
}
