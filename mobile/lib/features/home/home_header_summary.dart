part of 'home_page.dart';

extension _HomeHeaderSummary on _HomePageState {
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
                _summaryLoading
                    ? '正在整理今日摘要...'
                    : _summaryError.isNotEmpty
                        ? _summaryError
                        : _summaryText,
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
                  onPressed: () =>
                      _update(() => _summaryExpanded = !_summaryExpanded),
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
