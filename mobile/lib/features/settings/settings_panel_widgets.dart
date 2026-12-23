part of 'settings_page.dart';

extension _SettingsPanelWidgets on _SettingsPageState {
  /// 面板外壳。H5 `.control-panel`：
  /// `padding: 0; border: 0; border-top/bottom: 1px solid divider;
  /// border-radius: 0; background: transparent; box-shadow: none;`
  Widget _panel({
    required String title,
    required String desc,
    required IconData orbitIcon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: NmTokens.divider),
          bottom: BorderSide(color: NmTokens.divider),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: NmTokens.textPrimary,
                  ),
                ),
              ),
              // H5 `.panel-orbit`：38×38 灰色圆角方块。
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray100,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(orbitIcon, size: 18, color: NmTokens.gray700),
              ),
            ],
          ),
          // H5 `.panel-desc { margin-top: calc(--nm-page-padding-x / 2) }` = 8px。
          const SizedBox(height: 8),
          Text(
            desc,
            style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
          ),
          // H5 `.preference-stack { margin-top: --nm-page-padding-x }` = 16px。
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  /// 偏好项。H5 `.preference-item`：上分隔线、无底色、min-height 62。
  /// 开启时只把图标块从 `gray-100` 变为 `orange-50`。
  Widget _preferenceItem({
    required IconData icon,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    bool first = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        // 首项不画上分隔线：它紧跟在描述下方，那条线看起来像给描述加的下划线。
        // 后续各项保留，作为行间分隔。
        border: first
            ? null
            : const Border(top: BorderSide(color: NmTokens.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled ? NmTokens.orange50 : NmTokens.gray100,
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(icon, size: 18, color: NmTokens.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  enabled ? '默认展开' : '默认收起',
                  style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
                ),
              ],
            ),
          ),
          // 维护者要求开关用黑色。
          //
          // 必须用 `thumbColor` / `trackColor`（MaterialStateProperty）而**不是**
          // `activeThumbColor` / `activeTrackColor`：应用主题是
          // `ColorScheme.fromSeed` 生成的，它会覆盖后者的推导结果——
          // 实测开关呈现为绿色 (103,194,138)，而非指定的 gray900。
          Switch(
            value: enabled,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.bgCard
                  : NmTokens.bgCard,
            ),
            trackColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.gray900
                  : NmTokens.gray200,
            ),
            trackOutlineColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? NmTokens.gray900
                  : NmTokens.gray200,
            ),
          ),
        ],
      ),
    );
  }

  /// 快捷入口行。H5 `.quick-link`：上分隔线、min-height 62、无底色。
  Widget _quickLink({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
    required VoidCallback onTap,
    bool descIsError = false,
    bool first = false,
  }) {
    return NmPressable(
      soft: true,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          // 同 _preferenceItem：首项不画上分隔线。
          border: first
              ? null
              : const Border(top: BorderSide(color: NmTokens.divider)),
        ),
        child: Row(
          children: [
            // H5 `.quick-icon`：36×36 圆角方块，淡色底。
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: NmTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 12,
                      color: descIsError ? NmTokens.orange700 : NmTokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 17, color: NmTokens.textPlaceholder),
          ],
        ),
      ),
    );
  }

  /// 页面说明卡。与首页「AI 智能驱动」、洞察页「智能过滤已开启」共用
  /// [NmInfoCard]（三者在 H5 里共用同一个渐变 token），位置也一致——放页面底部。
  ///
  /// 主题色沿用设置页的橙色（维护者要求"主题色不变"）。
  Widget _boundaryNote() {
    return const NmInfoCard(
      icon: Icons.lock_outline,
      accent: NmTokens.orange600,
      title: '你的数据，由你决定',
      description: '来源开关控制当前账号可查看的内容，不会停止组织侧采集；'
          '本机偏好不会改变云端数据。',
    );
  }

  /// 退出登录。H5 `.logout-row`：**白底 + red-100 边框 + 大圆角**，
  /// 标题用 `red-700`。二次确认由 [_confirmLogout] 负责。
  Widget _logoutZone() {
    return NmPressable(
      soft: true,
      onTap: _confirmLogout,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          border: Border.all(color: NmTokens.red100),
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: NmTokens.red50,
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
              child: const Icon(Icons.logout, size: 18, color: NmTokens.red600),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '退出当前账号',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: NmTokens.red700,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '云端记录将保留',
                    style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 17, color: NmTokens.textPlaceholder),
          ],
        ),
      ),
    );
  }

  /// 版本信息。H5 `.version-box`：居中、品牌名 + 版本号。
  Widget _versionBox() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.only(top: 20, bottom: 16),
        child: Column(
          children: [
            Text(
              'NeverMiss',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NmTokens.textMuted,
              ),
            ),
            SizedBox(height: 2),
            Text(
              '版本信息不可用',
              style: TextStyle(fontSize: 11, color: NmTokens.textPlaceholder),
            ),
          ],
        ),
      ),
    );
  }
}
