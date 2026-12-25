part of 'groups_page.dart';

extension _GroupsHealthSections on _GroupsPageState {
  /// 统一页头（复用 `NmPageHeader`）。
  Widget _header() {
    return const NmPageHeader(
      title: '已连接群组',
      subtitle: '管理群聊接收与数据可见范围',
    );
  }

  /// 来源健康卡（M4-2b：退役纯绿实底大块，收敛为克制白底抬升卡 + 顶细品牌条 + 语义绿接收环）。
  ///
  /// 保留 `SOURCE HEALTH` 契约文案与 900ms [NmAnimatedNumber] 跳动动画。
  Widget _sourceHealth() {
    final c = context.nmColors;
    final unavailable = _loading || _error.isNotEmpty;

    return Container(
      key: const ValueKey('groups-source-health'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: c.brandBorder),
        boxShadow: NmTokens.shadowSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c.brand, NmTokens.indigo500],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(NmSpace.md),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: _error.isNotEmpty
                                      ? c.danger
                                      : c.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'SOURCE HEALTH',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: NmTextStyles.micro.copyWith(
                                    color: c.brand,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '群聊，汇入工作台',
                            style: NmTextStyles.sectionTitle.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: c.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: NmSpace.xxs),
                          Text(
                            _loading
                                ? '正在读取来源'
                                : _error.isNotEmpty
                                    ? '来源信息暂不可用'
                                    : '接收范围由你掌握',
                            style: NmTextStyles.caption.copyWith(
                              color: _error.isNotEmpty ? c.danger : c.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: NmSpace.sm),
                    // 语义绿接收状态环（克制浅底 + 细描边，替代厚重纯绿实心圆）
                    Container(
                      width: 78,
                      height: 78,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.successSoft,
                        border: Border.all(color: c.successBorder, width: 1.5),
                        shape: BoxShape.circle,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (unavailable)
                            Text(
                              '—',
                              style: NmTextStyles.displayMetric.copyWith(
                                fontSize: 24,
                                color: c.success,
                              ),
                            )
                          else
                            _animated(
                              key: 'ring',
                              value: _enabledCount,
                              fontSize: 24,
                              color: c.success,
                            ),
                          const SizedBox(height: 2),
                          Text(
                            '接收中',
                            style: NmTextStyles.micro.copyWith(
                              fontSize: 10,
                              letterSpacing: 0,
                              color: c.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NmSpace.sm),
                Divider(height: 1, color: c.divider),
                const SizedBox(height: NmSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: NmSpace.lg,
                        runSpacing: NmSpace.xs,
                        children: [
                          _healthMetric(
                            '来源关系',
                            unavailable ? null : _sourceCount,
                          ),
                          _healthMetric(
                            '来源成员合计',
                            unavailable ? null : _memberCount,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: NmSpace.xs),
                    _addSourceButton(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 数字跳动动画（健康卡内共用，900ms 与既有节奏一致）。
  Widget _animated({
    required String key,
    required int value,
    required double fontSize,
    required Color color,
  }) {
    return NmAnimatedNumber(
      key: ValueKey('$key-$_statsRevision'),
      value: value,
      duration: const Duration(milliseconds: 900),
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.15,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  /// 底部指标：[value] 为 null 表示统计不可用，显示 `—` 而非 0。
  Widget _healthMetric(String label, int? value) {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value == null)
          Text(
            '—',
            style: NmTextStyles.metric.copyWith(color: c.inkPrimary),
          )
        else
          _animated(
            key: label,
            value: value,
            fontSize: 20,
            color: c.inkPrimary,
          ),
        const SizedBox(height: 2),
        Text(
          label,
          style: NmTextStyles.caption.copyWith(
            fontSize: 11,
            color: c.inkMuted,
          ),
        ),
      ],
    );
  }

  /// 「添加来源」按钮（按产品决定保留为占位死按钮，不弹未上线承诺提示）。
  Widget _addSourceButton() {
    final c = context.nmColors;
    return NmPressable(
      onTap: () {},
      child: Container(
        constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
        padding: const EdgeInsets.symmetric(horizontal: NmSpace.sm),
        decoration: BoxDecoration(
          color: c.brandSoft,
          border: Border.all(color: c.brandBorder),
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 16, color: c.brand),
            const SizedBox(width: 4),
            Text(
              '添加来源',
              style: NmTextStyles.label.copyWith(color: c.brand),
            ),
          ],
        ),
      ),
    );
  }

  /// 「正在接收」分组。
  Widget _activeSection() {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NmSectionHeader(
          title: '正在接收',
          icon: Icons.sensors_rounded,
          accent: c.success,
          trailing: NmBadge(
            label: '${_activeGroups.length} 个群组',
            tone: NmBadgeTone.success,
            showDot: true,
            compact: true,
          ),
        ),
        if (_loading)
          const NmStateView.loading(title: '正在加载群组来源')
        else if (_error.isNotEmpty)
          NmStateView.error(
            title: '群组来源暂时无法加载',
            description: _error,
            onRetry: _load,
            retryLabel: '重新加载',
          )
        else if (_activeGroups.isEmpty)
          const NmStateView.empty(
            icon: Icons.groups_outlined,
            title: '暂无正在接收的群组来源',
            description: '已绑定平台身份的群聊来源会显示在这里。',
          )
        else
          for (final group in _activeGroups) _groupCard(group, isActive: true),
      ],
    );
  }

  /// 「已关闭接收」分组：复用同一卡片，不显示「来源信息」折叠区。
  Widget _inactiveSection() {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NmSectionHeader(
          title: '已关闭接收',
          icon: Icons.pause_circle_outline_rounded,
          accent: c.inkMuted,
          trailing: NmBadge(
            label: '${_inactiveGroups.length} 个群组',
            tone: NmBadgeTone.neutral,
            compact: true,
          ),
        ),
        for (final group in _inactiveGroups) _groupCard(group, isActive: false),
      ],
    );
  }
}
