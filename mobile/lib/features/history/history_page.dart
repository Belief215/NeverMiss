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
import 'history_record_card.dart';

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

  @override
  void initState() {
    super.initState();
    _keywordController.addListener(_onKeywordChanged);
    // 先恢复筛选条件与上次结果，再后台刷新。
    _restoreFromCache();
    _load();
  }

  /// 从缓存恢复筛选条件与结果。
  ///
  /// 筛选条件也要缓存：否则切回本页时用户刚设的筛选会丢失，
  /// 而结果又是缓存的——两者不一致会让人以为"筛选没生效"。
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
      // 已有缓存时不显示加载态——那正是切换时"闪一下"的来源。
      _loading = !_fromCache;
      _statsLoading = !_fromCache;
      _error = '';
      // 筛选切换期间先清空旧统计，避免展示过期数字。
      // 但**首屏用缓存渲染时不能清**，否则统计会从数字退回 `—`。
      if (!_fromCache) _stats = null;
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
      setState(() {
        _error = '$e';
        _rows = const [];
        _total = 0;
        _stats = null;
      });
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _loading = false);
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

    final days = _rows.map((r) => _dayKey(r)).where((d) => d.isNotEmpty).toList()..sort();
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
    _keywordController.text = '';
    setState(() {
      _type = '';
      _range = '';
      _selectedDay = '';
    });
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          _memoryIndex(),
          _searchPanel(),
          _resultsHeading(),
          _body(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 页头。移动端不加 padding-top（H5 的 16px 是为避开浏览器视口）。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history, size: 24, color: NmTokens.indigo600),
              const SizedBox(width: 8),
              Text(
                '历史记录',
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
              '找回过去的任务、文件与上下文',
              style: TextStyle(fontSize: 14, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// Memory Index。H5 `.archive-hero`：浅靛底、左侧说明、右侧大数字、底部两指标。
  ///
  /// **三个数字都做跳动**（与洞察页同一 `NmAnimatedNumber`），
  /// 统计不可用时显示 `—` 而不是 0。
  Widget _memoryIndex() {
    final unavailable = _loading || _statsLoading || _stats == null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.indigo50,
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MEMORY INDEX',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: NmTokens.indigo600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '把重要的事找回来',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: NmTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _hasFilter ? '当前筛选范围' : '全部工作记录',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                    ),
                  ],
                ),
              ),
              // 右侧大数字
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (unavailable)
                    const Text(
                      '—',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        color: NmTokens.indigo600,
                      ),
                    )
                  else
                    NmAnimatedNumber(
                      value: _stats!.recordCount,
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        color: NmTokens.indigo600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  const SizedBox(height: 4),
                  const Text(
                    '条记录',
                    style: TextStyle(fontSize: 11, color: NmTokens.indigo600),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: NmTokens.borderLight),
          const SizedBox(height: 12),
          Row(
            children: [
              _metricChip(
                Icons.insert_drive_file_outlined,
                unavailable ? '—' : '${_stats!.fileCount} 个文件',
              ),
              const SizedBox(width: 20),
              _metricChip(
                Icons.chat_bubble_outline,
                unavailable ? '—' : '${_stats!.messageCount} 条来源消息',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: NmTokens.indigo600),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(fontSize: 12, color: NmTokens.indigo600),
        ),
      ],
    );
  }

  /// 筛选面板。H5 用页签下划线 + 搜索基线 + 轻量选项行，非卡片堆叠。
  Widget _searchPanel() {
    return Container(
      padding: const EdgeInsets.only(bottom: 18),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NmTokens.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 模式页签
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: NmTokens.divider)),
            ),
            child: Row(
              children: [
                _modeTab('find', '找内容', Icons.search),
                const SizedBox(width: 20),
                _modeTab('review', '看回顾', Icons.history),
              ],
            ),
          ),
          // 搜索基线
          Container(
            constraints: const BoxConstraints(minHeight: 46),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: NmTokens.borderLight)),
            ),
            child: Row(
              children: [
                const Icon(Icons.search, size: 18, color: NmTokens.gray400),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _keywordController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    style: const TextStyle(fontSize: 14, color: NmTokens.textPrimary),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '搜索标题、文件名或群聊',
                      hintStyle: TextStyle(fontSize: 14, color: NmTokens.textPlaceholder),
                    ),
                  ),
                ),
                if (_keywordController.text.isNotEmpty)
                  InkWell(
                    onTap: () {
                      _keywordController.clear();
                      _load();
                    },
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.close, size: 16, color: NmTokens.gray500),
                    ),
                  ),
              ],
            ),
          ),
          // 类型选项
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                for (final entry in const [
                  ('', '全部'),
                  ('TASK', '任务'),
                  ('FILE', '文件'),
                  ('SCHEDULE', '日程'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: _plainOption(
                      label: entry.$2,
                      selected: _type == entry.$1,
                      onTap: () => _selectType(entry.$1),
                    ),
                  ),
              ],
            ),
          ),
          // 时间范围
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: NmTokens.gray100)),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 14, color: NmTokens.gray400),
                const SizedBox(width: 5),
                const Text('时间', style: TextStyle(fontSize: 12, color: NmTokens.textMuted)),
                const Spacer(),
                for (final entry in const [
                  ('', '全部时间'),
                  ('7', '近 7 天'),
                  ('30', '近 30 天'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: _plainOption(
                      label: entry.$2,
                      // H5：选中日期时，时间范围一律不高亮。
                      selected: _selectedDay.isEmpty && _range == entry.$1,
                      onTap: () => _selectRange(entry.$1),
                    ),
                  ),
              ],
            ),
          ),
          // 已选日期提示
          if (_selectedDay.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Text(
                    '仅看 $_selectedDay',
                    style: const TextStyle(fontSize: 12, color: NmTokens.indigo600),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() => _selectedDay = '');
                      _load();
                    },
                    style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('清除日期', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// H5 `.mode-item`：底部 2px 指示条 + 高亮文字。
  Widget _modeTab(String mode, String label, IconData icon) {
    final active = _mode == mode;
    return InkWell(
      onTap: () => _switchMode(mode),
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? NmTokens.indigo600 : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: active ? NmTokens.indigo600 : NmTokens.gray500),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? NmTokens.indigo600 : NmTokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// H5 `.type-chip` / `.range-option`：纯文字选项，选中仅变主色 + 加粗。
  Widget _plainOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? NmTokens.indigo600 : NmTokens.textMuted,
          ),
        ),
      ),
    );
  }

  /// 结果标题。H5 `.results-heading`：标题 + 说明 + 重置/排序提示。
  Widget _resultsHeading() {
    final title = _mode == 'review'
        ? '时光回顾'
        : _hasFilter
            ? '查找结果'
            : '全部记录';
    final caption = _loading
        ? '正在整理记录…'
        : _error.isNotEmpty
            ? '记录暂时无法加载'
            : (_stats?.groupCount ?? 0) > 0
                ? '${_stats!.groupCount} 个来源群聊'
                : '';

    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    caption,
                    style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
                  ),
                ],
              ],
            ),
          ),
          if (_hasFilter)
            TextButton(
              onPressed: _resetFilters,
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
              child: const Text('重置', style: TextStyle(fontSize: 12)),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: Text(
                '按记录时间',
                style: TextStyle(fontSize: 12, color: NmTokens.textPlaceholder),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return _skeleton();
    if (_error.isNotEmpty || _rows.isEmpty) return _emptyState();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_mode == 'find')
          // H5 `.history-theme .result-list { gap: 0 }`——条目之间不加间距，
          // 视觉分隔由每条自己的下分隔线承担。
          Column(
            children: [
              for (var i = 0; i < _rows.length; i++)
                HistoryRecordCard(
                  record: _rows[i],
                  onTap: () => _openDetail(_rows[i]),
                ),
            ],
          )
        else
          _reviewList(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            _truncated
                ? '已展示最近 ${_rows.length} 条，可缩小时间范围继续查找'
                : '已展示当前范围内的全部记录',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.6,
              color: NmTokens.textPlaceholder,
            ),
          ),
        ),
      ],
    );
  }

  /// 骨架屏。对应 H5 `.skeleton-card`：图标块 + 标题条 + 两行内容条。
  Widget _skeleton() {
    return Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == 2 ? 0 : 12),
            child: NmPulseBreath(
              child: HistorySkeletonCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: NmTokens.gray100,
                        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HistorySkeletonBar(height: 16, widthFactor: 0.75),
                          HistorySkeletonBar(height: 12, widthFactor: 1, marginTop: 14),
                          HistorySkeletonBar(height: 10, widthFactor: 0.5, marginTop: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 空态 / 错误态。
  ///
  /// 保留 Flutter 的图标版设计（比 H5 的纯文字信息更完整），并沿用 H5 的文案。
  /// 结构与首页 / 洞察 / 群聊一致：**直接使用 [NmStateView]，不额外包卡片**。
  Widget _emptyState() {
    final isError = _error.isNotEmpty;
    final title = isError
        ? '记录暂时没有加载出来'
        : _hasFilter
            ? '没有找到匹配内容'
            : '你的工作记忆，从这里开始';
    final desc = isError
        ? '请检查网络后重试，搜索条件会为你保留。'
        : _hasFilter
            ? '换个关键词，或扩大时间范围再找找。'
            : '群聊中识别出的任务、文件与日程，会在这里留下记录。';

    // **不再包一层白底卡片**：首页、洞察、群聊的空态都是直接使用
    // `NmStateView`（图标 + 标题 + 说明，整体居中）。这里此前多包了一层
    // 卡片，使历史页的空态与其余页面的观感不一致。
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: NmStateView.empty(
        icon: isError
            ? Icons.refresh
            : _hasFilter
                ? Icons.search
                : Icons.history,
        title: title,
        description: desc,
      ),
    );
  }

  /// 「看回顾」：按日期分组 + 时间轴左线 + AI 每日摘要。
  Widget _reviewList() {
    final groups = _groupByDate();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 摘要加载状态（H5 `.summary-status`）
        if (_summaryLoading || _summaryError)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _summaryLoading ? '正在读取 AI 摘要…' : 'AI 摘要暂不可用，历史记录仍可查看',
                    style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                  ),
                ),
                if (_summaryError)
                  TextButton(
                    onPressed: _loadSummaries,
                    style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('重试', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // H5 `.gap-note`：中间断档 ≥14 天时提示，避免误以为漏数据。
                if (group.gapDays >= 14)
                  Padding(
                    padding: const EdgeInsets.only(left: 24, bottom: 18),
                    child: Text(
                      '中间 ${group.gapDays} 天无已加载记录',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textPlaceholder),
                    ),
                  ),
                // 日期头：圆点 + 标签 + 条数
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: NmTokens.indigo600,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: NmTokens.indigo50,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        group.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${group.items.length} 条记录',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                  ),
                ),
                // 时间轴左线内容区
                Container(
                  margin: const EdgeInsets.only(left: 7),
                  padding: const EdgeInsets.only(left: 18),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: NmTokens.indigo50)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (group.summaryText.isNotEmpty) ...[
                        _summaryCard(group),
                        const SizedBox(height: 10),
                      ],
                      for (var i = 0; i < group.items.take(4).length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == group.items.take(4).length - 1 ? 0 : 10,
                          ),
                          child: HistoryRecordCard(
                            record: group.items[i],
                            compact: true,
                            onTap: () => _openDetail(group.items[i]),
                          ),
                        ),
                      if (group.items.length > 4)
                        TextButton(
                          onPressed: () => _viewAllOfDay(group.date),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(double.infinity, 44),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '查看这天全部 ${group.items.length} 条',
                                style: const TextStyle(fontSize: 12),
                              ),
                              const Icon(Icons.chevron_right, size: 14),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// H5 `.ai-summary`：AI 每日摘要卡，浅靛渐变底 + 生成时间。
  Widget _summaryCard(_DateGroup group) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [NmTokens.indigo50, NmTokens.bgCard],
        ),
        border: Border.all(color: NmTokens.purple100),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights, size: 14, color: NmTokens.indigo600),
              const SizedBox(width: 6),
              const Text(
                'AI 每日摘要',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.indigo600,
                ),
              ),
              const Spacer(),
              if (group.summaryGeneratedAt.isNotEmpty)
                Text(
                  group.summaryGeneratedAt,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            group.summaryText,
            style: const TextStyle(
              fontSize: 14,
              height: 1.8,
              color: NmTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 按日期分组。H5 `dateGroups`：倒序、组内含断档天数。
  List<_DateGroup> _groupByDate() {
    final buckets = <String, List<ExtractedItem>>{};
    for (final r in _rows) {
      final day = _dayKey(r);
      if (day.isEmpty) continue;
      buckets.putIfAbsent(day, () => []).add(r);
    }
    final days = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    final keyword = _keywordController.text.trim();

    return [
      for (var i = 0; i < days.length; i++)
        _DateGroup(
          date: days[i],
          label: _formatDayLabel(days[i]),
          items: buckets[days[i]]!,
          // H5：断档天数 = 与上一天相差天数 - 1，首组为 0。
          gapDays: i == 0
              ? 0
              : DateTime.parse(days[i - 1])
                      .difference(DateTime.parse(days[i]))
                      .inDays -
                  1,
          // H5：有搜索关键词或类型筛选时不显示摘要（摘要只对完整一天有意义）。
          summaryText: keyword.isEmpty && _type.isEmpty
              ? '${_summariesByDate[days[i]]?['summaryText'] ?? ''}'
              : '',
          summaryGeneratedAt: keyword.isEmpty && _type.isEmpty
              ? _formatSummaryTime('${_summariesByDate[days[i]]?['generatedAt'] ?? ''}')
              : '',
        ),
    ];
  }

  static String _formatSummaryTime(String raw) {
    if (raw.isEmpty) return '';
    return raw.replaceFirst('T', ' ').length >= 16
        ? raw.replaceFirst('T', ' ').substring(0, 16)
        : raw.replaceFirst('T', ' ');
  }
}

/// 一个日期分组。
class _DateGroup {
  const _DateGroup({
    required this.date,
    required this.label,
    required this.items,
    required this.gapDays,
    required this.summaryText,
    required this.summaryGeneratedAt,
  });

  final String date;
  final String label;
  final List<ExtractedItem> items;
  final int gapDays;
  final String summaryText;
  final String summaryGeneratedAt;
}
