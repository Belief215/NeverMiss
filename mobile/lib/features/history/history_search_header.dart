part of 'history_page.dart';

extension _HistorySearchHeader on _HistoryPageState {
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
                      _update(() => _selectedDay = '');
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
}
