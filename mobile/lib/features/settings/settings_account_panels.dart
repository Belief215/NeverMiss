part of 'settings_page.dart';

extension _SettingsAccountPanels on _SettingsPageState {
  /// 统一页头（克制简洁，不堆砌无意义副标题或英文 eyebrow）。
  Widget _header() {
    return const NmPageHeader(title: '设置');
  }

  /// 通用与外观面板：外观主题 + 默认启动页。
  Widget _generalPanel() {
    final c = context.nmColors;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppPreferences.themeModeNotifier,
      builder: (_, themeMode, _) => _panel(
        title: '通用与外观',
        icon: Icons.tune_rounded,
        children: [
          _quickLink(
            key: const ValueKey('settings-theme-entry'),
            first: true,
            icon: switch (themeMode) {
              ThemeMode.dark => Icons.dark_mode_outlined,
              ThemeMode.light => Icons.light_mode_outlined,
              ThemeMode.system => Icons.brightness_auto_outlined,
            },
            iconColor: c.brand,
            iconBg: c.brandSoft,
            title: '外观主题',
            desc: AppPreferences.themeModeLabel(themeMode),
            onTap: _pickThemeMode,
          ),
          _quickLink(
            key: const ValueKey('settings-default-tab-entry'),
            icon: Icons.home_outlined,
            iconColor: c.brand,
            iconBg: c.brandSoft,
            title: '默认启动页',
            desc: AppPreferences.tabLabel(AppPreferences.defaultTab),
            onTap: _pickDefaultTab,
          ),
        ],
      ),
    );
  }

  /// AI 阅读偏好面板。
  Widget _aiPreferencePanel() {
    return _panel(
      title: 'AI 阅读偏好',
      icon: Icons.auto_awesome_outlined,
      children: [
        _preferenceItem(
          first: true,
          icon: Icons.chat_bubble_outline,
          title: '回答时展开思考过程',
          enabled: _prefs['expandThinkingWhileStreaming'] ?? true,
          onChanged: (v) => _toggle('expandThinkingWhileStreaming', v),
        ),
        _preferenceItem(
          icon: Icons.insights_outlined,
          title: '洞察分析默认展开',
          enabled: _prefs['expandInsightReasoningByDefault'] ?? false,
          onChanged: (v) => _toggle('expandInsightReasoningByDefault', v),
        ),
        _preferenceItem(
          icon: Icons.article_outlined,
          title: '首页每日总结默认展开',
          enabled: _prefs['expandDailySummaryByDefault'] ?? false,
          onChanged: (v) => _toggle('expandDailySummaryByDefault', v),
        ),
      ],
    );
  }

  /// 服务器与本机存储面板：服务器地址 + 下载保存位置 + 清理缓存。
  Widget _serverAndStoragePanel() {
    final c = context.nmColors;
    final origin = ServerConfigStore.currentBaseUrl;
    final isCustom = ServerConfigStore.isCustom;
    final isCleartext = ServerConfigStore.isCleartext;
    final custom = _downloadDir;
    final downloadDesc = custom == null || custom.isEmpty
        ? (_defaultDownloadDir.isEmpty ? '应用专属目录' : _defaultDownloadDir)
        : custom;

    return _panel(
      title: '服务器与存储',
      icon: Icons.dns_outlined,
      children: [
        _quickLink(
          key: const ValueKey('settings-server-entry'),
          first: true,
          icon: isCleartext ? Icons.warning_amber_rounded : Icons.dns_outlined,
          iconColor: isCleartext ? c.warning : c.brand,
          iconBg: isCleartext ? c.warningSoft : c.brandSoft,
          title: '服务器地址',
          badges: [
            NmBadge(
              label: isCustom ? '自定义' : '默认',
              tone: isCustom ? NmBadgeTone.brand : NmBadgeTone.neutral,
              compact: true,
            ),
            if (isCleartext)
              const NmBadge(
                label: '明文 http',
                tone: NmBadgeTone.warning,
                compact: true,
              ),
          ],
          desc: origin,
          onTap: _editServerAddress,
        ),
        _quickLink(
          icon: Icons.folder_outlined,
          iconColor: c.brand,
          iconBg: c.brandSoft,
          title: '文件保存位置',
          desc: downloadDesc,
          onTap: _editDownloadDir,
        ),
        _quickLink(
          key: const ValueKey('settings-clear-cache-entry'),
          icon: Icons.cleaning_services_outlined,
          iconColor: c.inkSecondary,
          iconBg: c.surfaceSubtle,
          title: '清理本地缓存',
          desc: _clearingCache ? '正在清理…' : _cacheDesc,
          onTap: _clearCache,
        ),
      ],
    );
  }

  /// 数据边界面板（仅保留数据使用说明，移除与底栏「群聊」重复的跳页入口）。
  Widget _privacyPanel() {
    final c = context.nmColors;
    return _panel(
      title: '数据边界',
      icon: Icons.shield_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.verified_user_outlined,
          iconColor: c.brand,
          iconBg: c.brandSoft,
          title: '数据使用说明',
          desc: '模型、文件与对话的处理范围',
          onTap: _showDataUsage,
        ),
      ],
    );
  }

  /// 账号分组面板：去掉顶部大用户卡片，将当前账号信息与退出登录统一收拢在「账号」分组内。
  Widget _accountPanel() {
    final c = context.nmColors;
    final nickname = '${_user['nickname'] ?? ''}'.trim();
    final mobile = '${_user['mobile'] ?? ''}'.trim();
    final displayName = nickname.isEmpty ? '当前账号' : _maskIfPhone(nickname);
    final maskedMobile = mobile.isEmpty ? '未绑定手机号' : _maskPhone(mobile);

    return _panel(
      key: const ValueKey('settings-account-card'),
      title: '账号',
      icon: Icons.person_outline_rounded,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(
            horizontal: NmSpace.md,
            vertical: 10,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: c.brand,
                ),
              ),
              const SizedBox(width: NmSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.bodyStrong.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      maskedMobile,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.caption.copyWith(
                        color: c.inkMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (_accountId.isNotEmpty) ...[
                const SizedBox(width: NmSpace.xs),
                InkWell(
                  onTap: _copyAccountId,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _copied ? '已复制' : 'ID $_accountId',
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 12,
                            fontWeight:
                                _copied ? FontWeight.w600 : FontWeight.w500,
                            color: _copied ? c.success : c.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 13,
                          color: _copied ? c.success : c.inkPlaceholder,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _confirmLogout,
            splashColor: c.dangerSoft,
            highlightColor: c.dangerSoft.withValues(alpha: 0.5),
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(
                horizontal: NmSpace.md,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.divider)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.dangerSoft,
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                    child: Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: c.danger,
                    ),
                  ),
                  const SizedBox(width: NmSpace.sm),
                  Expanded(
                    child: Text(
                      '退出当前账号',
                      style: NmTextStyles.bodyStrong.copyWith(color: c.danger),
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

  /// 手机号脱敏：11 位隐藏中间四位；非标准长度保守遮蔽主体，不原样暴露。
  static String _maskPhone(String value) {
    if (value.length >= 11) {
      return '${value.substring(0, 3)}****${value.substring(7)}';
    }
    if (value.length <= 4) return value;
    final head = value.substring(0, 2);
    final tail = value.substring(value.length - 2);
    return '$head${'*' * (value.length - 4).clamp(1, 99)}$tail';
  }

  static String _maskIfPhone(String value) =>
      RegExp(r'^\d{7,}$').hasMatch(value) ? _maskPhone(value) : value;
}
