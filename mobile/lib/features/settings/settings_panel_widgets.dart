part of 'settings_page.dart';

extension _SettingsPanelWidgets on _SettingsPageState {
  /// 分组设置面板：`NmSectionHeader` + 说明文 + 纯白分组 `NmCard`。
  Widget _panel({
    required String title,
    required String desc,
    required IconData icon,
    required List<Widget> children,
  }) {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NmSectionHeader(
          title: title,
          icon: icon,
          accent: c.brand,
          padding: const EdgeInsets.only(bottom: NmSpace.xxs),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: NmSpace.sm),
          child: Text(
            desc,
            style: NmTextStyles.caption.copyWith(color: c.inkMuted),
          ),
        ),
        NmCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }

  /// 偏好开关行：复用全局 `NmTheme.light().switchTheme`（品牌钴蓝）。
  Widget _preferenceItem({
    required IconData icon,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    bool first = false,
  }) {
    final c = context.nmColors;
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(
        horizontal: NmSpace.md,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: c.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled ? c.brandSoft : c.surfaceSubtle,
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(
              icon,
              size: 18,
              color: enabled ? c.brand : c.inkMuted,
            ),
          ),
          const SizedBox(width: NmSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: NmTextStyles.bodyStrong.copyWith(color: c.inkPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  enabled ? '默认展开' : '默认收起',
                  style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: NmSpace.xs),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }

  /// 快捷入口行。
  Widget _quickLink({
    Key? key,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String desc,
    required VoidCallback onTap,
    bool descIsError = false,
    bool first = false,
  }) {
    final c = context.nmColors;
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(
          horizontal: NmSpace.md,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          border: first ? null : Border(top: BorderSide(color: c.divider)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: NmTextStyles.bodyStrong.copyWith(
                      color: c.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.caption.copyWith(
                      color: descIsError ? c.danger : c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: NmSpace.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: c.inkPlaceholder,
            ),
          ],
        ),
      ),
    );
  }

  /// 退出登录卡片：克制白底 + 语义危险红细边框。
  Widget _logoutZone() {
    final c = context.nmColors;
    return NmPressable(
      soft: true,
      onTap: _confirmLogout,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(
          horizontal: NmSpace.md,
          vertical: NmSpace.xs,
        ),
        decoration: BoxDecoration(
          color: c.surfaceCard,
          border: Border.all(color: c.dangerBorder),
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          boxShadow: NmTokens.shadowSubtle,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.dangerSoft,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Icon(Icons.logout_rounded, size: 18, color: c.danger),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '退出当前账号',
                    style: NmTextStyles.bodyStrong.copyWith(color: c.danger),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '云端记录将保留',
                    style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: c.inkPlaceholder,
            ),
          ],
        ),
      ),
    );
  }

  /// 底部轻脚注：替代旧版大块说明横幅，保持数据边界声明且不增加视觉噪音。
  Widget _boundaryNote() {
    final c = context.nmColors;
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: NmSpace.sm),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 13,
                  color: c.inkMuted,
                ),
                const SizedBox(width: 5),
                Text(
                  '你的数据，由你决定',
                  style: NmTextStyles.label.copyWith(color: c.inkMuted),
                ),
              ],
            ),
            const SizedBox(height: NmSpace.xxs),
            Text(
              '来源开关控制当前账号可查看的内容，不会停止组织侧采集；本机偏好不会改变云端数据。',
              textAlign: TextAlign.center,
              style: NmTextStyles.caption.copyWith(
                fontSize: 11.5,
                color: c.inkPlaceholder,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 版本信息。
  Widget _versionBox() {
    final c = context.nmColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: NmSpace.md, bottom: NmSpace.md),
        child: Column(
          children: [
            Text(
              'NeverMiss',
              style: NmTextStyles.label.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: 2),
            Text(
              'v0.1.0',
              style: NmTextStyles.caption.copyWith(
                fontSize: 11,
                color: c.inkPlaceholder,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
