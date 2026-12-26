part of 'settings_page.dart';

extension _SettingsPanelWidgets on _SettingsPageState {
  /// 分组设置面板：`NmSectionHeader` + 纯白分组 `NmCard`（去除冗余说明段落）。
  Widget _panel({
    Key? key,
    required String title,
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
          padding: const EdgeInsets.only(bottom: NmSpace.xs),
        ),
        NmCard(
          key: key,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }

  /// 偏好开关行：单行精简展示，开关状态由 `Switch` 本身表达，不重复赘述。
  Widget _preferenceItem({
    required IconData icon,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    bool first = false,
  }) {
    final c = context.nmColors;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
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
            width: 34,
            height: 34,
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
            child: Text(
              title,
              style: NmTextStyles.bodyStrong.copyWith(color: c.inkPrimary),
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
    List<Widget> badges = const [],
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
        constraints: const BoxConstraints(minHeight: 62),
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
              width: 34,
              height: 34,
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
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: NmTextStyles.bodyStrong.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                      ...badges,
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.caption.copyWith(
                      color: descIsError ? c.danger : c.inkMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

  /// 极简版本行。
  Widget _versionBox() {
    final c = context.nmColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: NmSpace.md, bottom: NmSpace.md),
        child: Text(
          'NeverMiss · v0.1.0',
          style: NmTextStyles.caption.copyWith(
            fontSize: 11.5,
            color: c.inkPlaceholder,
          ),
        ),
      ),
    );
  }
}
