part of 'settings_page.dart';

extension _SettingsAccountPanels on _SettingsPageState {
  /// 统一页头（复用 `NmPageHeader`；不添加全大写英文 eyebrow，由 `settings_page_test` 守门）。
  Widget _header() {
    return const NmPageHeader(
      title: '设置',
      subtitle: '把 NeverMiss 调整成你的工作节奏',
    );
  }

  /// 账号卡（M4-2b：退役深黑厚重卡与橙色徽章，收敛为克制白底抬升卡 + 顶细品牌条）。
  Widget _accountCard() {
    final c = context.nmColors;
    final nickname = '${_user['nickname'] ?? ''}';
    final mobile = '${_user['mobile'] ?? ''}';
    final displayName = nickname.isEmpty ? '当前账号' : _maskIfPhone(nickname);
    final maskedMobile = mobile.isEmpty ? '未提供手机号' : _maskPhone(mobile);

    return Container(
      key: const ValueKey('settings-account-card'),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 身份行：头像 + 昵称/手机号 + 角色徽章
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.brandSoft,
                        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                        border: Border.all(color: c.brandBorder),
                      ),
                      child: Icon(
                        Icons.person_rounded,
                        size: 26,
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
                            style: NmTextStyles.sectionTitle.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: c.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            maskedMobile,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NmTextStyles.caption.copyWith(
                              fontSize: 13,
                              color: c.inkMuted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: NmSpace.xs),
                    const NmBadge(
                      label: 'Owner',
                      tone: NmBadgeTone.brand,
                      icon: Icons.shield_outlined,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: NmSpace.md),
                // 账号 ID 内嵌槽
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    NmSpace.sm,
                    NmSpace.xs,
                    6,
                    NmSpace.xs,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceSubtle,
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    border: Border.all(color: c.borderHairline),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '账号 ID',
                              style: NmTextStyles.caption.copyWith(
                                fontSize: 11,
                                color: c.inkMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            SelectableText(
                              _accountId.isEmpty ? '暂不可用' : _accountId,
                              style: NmTextStyles.caption.copyWith(
                                fontWeight: FontWeight.w500,
                                color: c.inkSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_accountId.isNotEmpty)
                        NmPressable(
                          soft: true,
                          onTap: _copyAccountId,
                          child: Container(
                            width: NmTokens.touchTarget,
                            height: NmTokens.touchTarget,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _copied ? c.successSoft : c.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                NmTokens.radiusSm,
                              ),
                              border: Border.all(
                                color: _copied
                                    ? c.successBorder
                                    : c.borderHairline,
                              ),
                            ),
                            child: Icon(
                              _copied
                                  ? Icons.check_rounded
                                  : Icons.copy_outlined,
                              size: 16,
                              color: _copied ? c.success : c.inkSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: NmSpace.xs),
                Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 13,
                      color: c.inkPlaceholder,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '账号信息仅用于识别你的工作区',
                        style: NmTextStyles.caption.copyWith(
                          fontSize: 11.5,
                          color: c.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 服务器地址面板（展示完整 origin、来源与明文提示；切换前明示将退出当前账号）。
  Widget _serverPanel() {
    final c = context.nmColors;
    final origin = ServerConfigStore.currentBaseUrl;
    final isCustom = ServerConfigStore.isCustom;
    final isCleartext = ServerConfigStore.isCleartext;
    final sourceLabel = isCustom ? '自定义' : '默认';
    final statusSuffix = isCleartext ? ' · 明文 http' : '';

    return _panel(
      title: '服务器连接',
      desc: '当前设备连接的自托管服务端地址，切换服务器将退出当前账号。',
      icon: Icons.dns_outlined,
      children: [
        _quickLink(
          key: const ValueKey('settings-server-entry'),
          first: true,
          icon: isCleartext ? Icons.warning_amber_rounded : Icons.dns_outlined,
          iconColor: isCleartext ? c.warning : c.brand,
          iconBg: isCleartext ? c.warningSoft : c.brandSoft,
          title: '服务器地址（$sourceLabel$statusSuffix）',
          desc: origin,
          onTap: _editServerAddress,
        ),
      ],
    );
  }

  /// AI 阅读偏好面板。
  Widget _aiPreferencePanel() {
    return _panel(
      title: 'AI 阅读偏好',
      desc: '两个偏好只保存在当前设备，随时可以调整。',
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
      ],
    );
  }

  /// 下载位置面板（本机、按账号隔离）。
  Widget _downloadPanel() {
    final c = context.nmColors;
    final custom = _downloadDir;
    final desc = custom == null || custom.isEmpty
        ? (_defaultDownloadDir.isEmpty ? '应用专属目录' : _defaultDownloadDir)
        : custom;
    return _panel(
      title: '下载位置',
      desc: '下载的文件保存在当前设备，按账号区分，不会同步到其他设备。',
      icon: Icons.download_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.folder_outlined,
          iconColor: c.brand,
          iconBg: c.brandSoft,
          title: '文件保存位置',
          desc: desc,
          onTap: _editDownloadDir,
        ),
      ],
    );
  }

  /// 数据边界面板。
  Widget _boundaryPanel() {
    final c = context.nmColors;
    return _panel(
      title: '数据边界',
      desc: '你可以随时查看来源和处理规则。',
      icon: Icons.shield_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.groups_outlined,
          iconColor: c.success,
          iconBg: c.successSoft,
          title: '管理数据来源',
          desc: _sourceDesc,
          descIsError: _statsError,
          onTap: _goGroups,
        ),
        if (_statsError)
          Padding(
            padding: const EdgeInsets.fromLTRB(NmSpace.md, 0, NmSpace.md, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _loadSources,
                icon: Icon(Icons.refresh_rounded, size: 15, color: c.brand),
                label: const Text('重新获取来源', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, NmTokens.touchTarget),
                ),
              ),
            ),
          ),
        _quickLink(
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
