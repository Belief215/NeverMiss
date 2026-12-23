part of 'groups_page.dart';

extension _GroupsHealthSections on _GroupsPageState {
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
}
