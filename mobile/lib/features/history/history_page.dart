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
import 'history_detail_sheet.dart';
import 'history_memory_card.dart';
import 'history_record_card.dart';

part 'history_search_header.dart';
part 'history_results_view.dart';

/// 历史页。对应 `frontend/src/components/SummaryHistory/SummaryHistory.vue`。
///
/// 按 H5 逐项对齐。版面顺序：页头 → Memory Index 概览 → 筛选面板
/// （模式页签 / 搜索 / 类型 / 时间 / 日期提示）→ 结果标题 → 骨架屏或列表
/// → 底部说明。
///
/// 两种浏览方式：
/// - **找内容**（find）：扁平记录卡片列表。
/// - **看回顾**（review）：按日期分组，含 AI 每日摘要与时间轴左线。
///
/// 关键行为（均有测试或注释固定）：
/// - 统计请求**独立于列表请求**；筛选切换期间不展示上一组已失效的数字。
/// - 搜索**防抖 300ms**（H5 同一值）。
/// - 请求带**版本号**，过期响应直接丢弃，避免异步串页。
/// - 骨架屏而非白屏。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.client});

  final NmClient client;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final HistoryApi _api = HistoryApi(widget.client);

  /// H5 `PAGE_SIZE = 50`。
  static const int _pageSize = 50;

  final _keywordController = TextEditingController();

  bool _loading = true;
  String _error = '';
  bool _statsLoading = false;
  HistoryStats? _stats;
  List<ExtractedItem> _rows = const [];
  int _total = 0;
  int _page = 1;
  bool _loadingMore = false;

  String _mode = 'find';
  String _type = '';
  String _range = '';
  String _selectedDay = '';

  bool _summaryLoading = false;
  bool _summaryError = false;
  final Map<String, Map<String, dynamic>> _summariesByDate = {};

  /// 请求版本号。异步返回时若版本已变，说明用户又改了筛选——丢弃结果。
  int _requestVersion = 0;
  int _summaryVersion = 0;
  Timer? _keywordDebounce;

  /// 缓存是否已提供数据。为 true 时不显示加载态（避免切换时闪一下）。
  bool _fromCache = false;

  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    // 先恢复筛选条件与上次结果，再注册关键词监听，避免初始化赋值触发重复请求。
    _restoreFromCache();
    _keywordController.addListener(_onKeywordChanged);
    _load();
  }

  /// 从缓存恢复筛选条件与结果。
  ///
  /// 仅当恢复的查询无筛选条件时，才复用全量列表与统计缓存，
  /// 避免在已恢复筛选态下闪出全量结果。
  void _restoreFromCache() {
    final query = PageCache.read<Map<String, dynamic>>(CacheKeys.historyQuery);
    if (query != null) {
      final keyword = '${query['keyword'] ?? ''}';
      if (keyword.isNotEmpty) _keywordController.text = keyword;
      _type = '${query['type'] ?? ''}';
      _range = '${query['range'] ?? ''}';
      _selectedDay = '${query['day'] ?? ''}';
      _mode = '${query['mode'] ?? 'find'}';
    }

    if (_hasFilter) return;

    final rows = PageCache.read<List<dynamic>>(CacheKeys.historyRows);
    final stats = PageCache.read<Map<String, dynamic>>(CacheKeys.historyStats);
    if (rows == null && stats == null) return;
    try {
      if (rows != null) {
        _rows = [
          for (final r in rows.whereType<Map<String, dynamic>>())
            ExtractedItem.fromJson(r),
        ];
      }
      if (stats != null) _stats = HistoryStats.tryParse(stats);
      _total = PageCache.read<int>(CacheKeys.historyTotal) ?? _rows.length;
      _fromCache = true;
      _loading = false;
      _statsLoading = false;
    } catch (_) {
      _rows = const [];
      _stats = null;
      _fromCache = false;
    }
  }

  @override
  void dispose() {
    _keywordDebounce?.cancel();
    _keywordController.removeListener(_onKeywordChanged);
    _keywordController.dispose();
    super.dispose();
  }

  /// H5：关键词变化后 300ms 防抖再查询。逐字符请求会产生大量无谓流量与竞态。
  void _onKeywordChanged() {
    _keywordDebounce?.cancel();
    _keywordDebounce = Timer(const Duration(milliseconds: 300), _load);
    // 触发重建以更新「清除」按钮与筛选态显隐。
    if (mounted) setState(() {});
  }

  bool get _hasFilter =>
      _keywordController.text.trim().isNotEmpty ||
      _type.isNotEmpty ||
      _range.isNotEmpty ||
      _selectedDay.isNotEmpty;

  bool get _truncated => _total > _rows.length;

  /// H5 `buildQuery`：selectedDay 优先于 range。
  ({String? from, String? to}) _dateRange() {
    if (_selectedDay.isNotEmpty) {
      return (from: _selectedDay, to: _selectedDay);
    }
    if (_range.isNotEmpty) {
      final now = DateTime.now();
      final from = now.subtract(Duration(days: int.parse(_range) - 1));
      String fmt(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return (from: fmt(from), to: fmt(now));
    }
    return (from: null, to: null);
  }

  Future<void> _load() async {
    final version = ++_requestVersion;
    ++_summaryVersion;

    final keyword = _keywordController.text.trim();
    final range = _dateRange();

    setState(() {
      // 已有缓存且无筛选时不显示加载态——那正是切换时"闪一下"的来源。
      final keepCache = _fromCache && !_hasFilter && _rows.isNotEmpty;
      _loading = !keepCache;
      _statsLoading = !(keepCache && _stats != null);
      _error = '';
      _page = 1;
      _loadingMore = false;
      // 筛选切换期间先清空旧统计，避免展示过期数字。
      if (!keepCache) _stats = null;
      _summariesByDate.clear();
      _summaryLoading = false;
      _summaryError = false;
    });

    // 统计与列表**并行且互不阻塞**：统计失败不应让列表也失败。
    unawaited(_api
        .stats(
          keyword: keyword.isEmpty ? null : keyword,
          types: _type.isEmpty ? null : _type,
          from: range.from,
          to: range.to,
        )
        .then((raw) {
          if (!mounted || version != _requestVersion) return;
          final parsed = HistoryStats.tryParse(raw);
          setState(() => _stats = parsed);
          // 回写统计缓存。仅在无筛选时写——筛选态的数字不该覆盖全量缓存，
          // 否则切回默认视图会先闪出筛选后的数字。
          if (!_hasFilter && parsed != null) {
            unawaited(PageCache.write(CacheKeys.historyStats, parsed.toJson()));
          }
        })
        .catchError((_) {
          if (!mounted || version != _requestVersion) return;
          setState(() => _stats = null);
        })
        .whenComplete(() {
          if (!mounted || version != _requestVersion) return;
          setState(() => _statsLoading = false);
        }));

    try {
      final page = await _api.items(
        keyword: keyword.isEmpty ? null : keyword,
        types: _type.isEmpty ? null : _type,
        from: range.from,
        to: range.to,
        current: 1,
        size: _pageSize,
      );
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _rows = PageDto<ExtractedItem>.fromJson(page, ExtractedItem.fromJson).rows;
        _total = page['total'] is int ? page['total'] as int : _rows.length;
        if (_rows.isNotEmpty || _stats != null) _fromCache = true;
      });
      // 回写缓存：列表、总数、筛选条件。同样只在无筛选时写，
      // 避免筛选结果覆盖用户的默认视图缓存。
      if (!_hasFilter) {
        unawaited(PageCache.write(
          CacheKeys.historyRows,
          [for (final r in _rows) r.toJson()],
        ));
        unawaited(PageCache.write(CacheKeys.historyTotal, _total));
      }
      unawaited(PageCache.write(CacheKeys.historyQuery, {
        'keyword': keyword,
        'type': _type,
        'range': _range,
        'day': _selectedDay,
        'mode': _mode,
      }));
      unawaited(_loadSummaries());
    } catch (e) {
      if (!mounted || version != _requestVersion) return;
      if (_fromCache && !_hasFilter && _rows.isNotEmpty) {
        showNmSnackBar(context, '历史记录刷新失败，已保留上次数据');
      } else {
        setState(() {
          _error = '$e';
          _rows = const [];
          _total = 0;
          _stats = null;
        });
      }
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _loading = false);
      }
    }
  }

  /// 分页加载更多历史记录。
  Future<void> _loadMore() async {
    if (_loadingMore || !_truncated) return;
    final version = _requestVersion;
    final nextPage = _page + 1;
    final keyword = _keywordController.text.trim();
    final range = _dateRange();

    setState(() => _loadingMore = true);
    try {
      final page = await _api.items(
        keyword: keyword.isEmpty ? null : keyword,
        types: _type.isEmpty ? null : _type,
        from: range.from,
        to: range.to,
        current: nextPage,
        size: _pageSize,
      );
      if (!mounted || version != _requestVersion) return;
      final extra =
          PageDto<ExtractedItem>.fromJson(page, ExtractedItem.fromJson).rows;
      final existingIds = {for (final r in _rows) r.id};
      final appended = [
        for (final r in extra)
          if (r.id == null || !existingIds.contains(r.id)) r,
      ];
      setState(() {
        _page = nextPage;
        _rows = [..._rows, ...appended];
        _total = page['total'] is int ? page['total'] as int : _rows.length;
      });
      unawaited(_loadSummaries());
    } catch (_) {
      if (!mounted) return;
      showNmSnackBar(context, '加载更多失败，请重试');
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _loadingMore = false);
      }
    }
  }

  /// 加载每日 AI 摘要。仅在「看回顾」且无关键词/类型筛选时才有意义。
  Future<void> _loadSummaries() async {
    final version = ++_summaryVersion;
    if (_mode != 'review' ||
        _rows.isEmpty ||
        _keywordController.text.trim().isNotEmpty ||
        _type.isNotEmpty) {
      if (mounted) setState(() => _summaryLoading = false);
      return;
    }

    final days = _rows.map(_dayKey).where((d) => d.isNotEmpty).toList()..sort();
    if (days.isEmpty) return;

    setState(() {
      _summaryLoading = true;
      _summaryError = false;
    });
    try {
      final raw = await _api.summaries(from: days.first, to: days.last);
      if (!mounted || version != _summaryVersion) return;
      setState(() {
        _summariesByDate.clear();
        for (final item in raw.whereType<Map<String, dynamic>>()) {
          final day = '${item['summaryDate'] ?? ''}';
          if (day.isNotEmpty) _summariesByDate[day] = item;
        }
      });
    } catch (_) {
      if (!mounted || version != _summaryVersion) return;
      setState(() => _summaryError = true);
    } finally {
      if (mounted && version == _summaryVersion) {
        setState(() => _summaryLoading = false);
      }
    }
  }

  static String _dayKey(ExtractedItem r) {
    final t = r.createdAt;
    if (t == null) return '';
    return '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  void _switchMode(String mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    if (!_loading) unawaited(_loadSummaries());
  }

  void _selectType(String value) {
    if (_type == value) return;
    setState(() => _type = value);
    _load();
  }

  void _selectRange(String value) {
    setState(() {
      _selectedDay = '';
      _range = value;
    });
    _load();
  }

  void _resetFilters() {
    _keywordController.removeListener(_onKeywordChanged);
    _keywordDebounce?.cancel();
    _keywordController.text = '';
    _keywordController.addListener(_onKeywordChanged);
    setState(() {
      _type = '';
      _range = '';
      _selectedDay = '';
    });
    _load();
  }

  void _clearKeyword() {
    _keywordController.removeListener(_onKeywordChanged);
    _keywordDebounce?.cancel();
    _keywordController.clear();
    _keywordController.addListener(_onKeywordChanged);
    setState(() {});
    _load();
  }

  /// H5 `viewAllOfDay`：切到「找内容」并只筛那一天。
  void _viewAllOfDay(String day) {
    setState(() {
      _selectedDay = day;
      _range = '';
      _mode = 'find';
    });
    _load();
  }

  Future<void> _openDetail(ExtractedItem record) async {
    await HistoryDetailSheet.show(context, client: widget.client, record: record);
  }

  /// H5 `formatDayLabel`：今天 / 昨天 / `M月D日`（跨年才带年份）。
  static String _formatDayLabel(String day) {
    final now = DateTime.now();
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    if (day == fmt(now)) return '今天';
    if (day == fmt(now.subtract(const Duration(days: 1)))) return '昨天';
    final parts = day.split('-');
    if (parts.length != 3) return day;
    final y = parts[0], m = int.tryParse(parts[1]) ?? 1, d = int.tryParse(parts[2]) ?? 1;
    return '${y == '${now.year}' ? '' : '$y年'}$m月$d日';
  }

  @override
  Widget build(BuildContext context) {
    return NmPage(
      onRefresh: _load,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _memoryIndex(),
          _searchPanel(),
          _resultsHeading(),
          _body(),
          const SizedBox(height: NmSpace.md),
        ],
      ),
    );
  }
}
