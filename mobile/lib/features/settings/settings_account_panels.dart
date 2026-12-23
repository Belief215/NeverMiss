part of 'settings_page.dart';

extension _SettingsAccountPanels on _SettingsPageState {
  /// 页头。移动端不加 padding-top。
  ///
  /// 英文 eyebrow（`CONTROL CENTER`）按维护者要求**不迁移**。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // H5 `.title-mark`：30×30 深色圆角方块。
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray900,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: const Icon(Icons.settings, size: 17, color: NmTokens.textInverse),
              ),
              const SizedBox(width: 10),
              Text(
                '设置',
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
            padding: EdgeInsets.only(left: 40),
            child: Text(
              '把 NeverMiss 调整成你的工作节奏',
              style: TextStyle(fontSize: 14, color: NmTokens.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  /// 账号卡。
  ///
  /// **深色底**（`gray-900`）+ 大圆角 + elevated 阴影 + 白字——这是 H5
  /// 第二段 scoped 样式（`.account-section { background: var(--settings-ink) }`）
  /// 的最终形态，覆盖了前面那份白底定义。
  Widget _accountCard() {
    final nickname = '${_user['nickname'] ?? ''}';
    final mobile = '${_user['mobile'] ?? ''}';
    final displayName = nickname.isEmpty ? '当前账号' : _maskIfPhone(nickname);
    final maskedMobile = mobile.isEmpty ? '未提供手机号' : _maskPhone(mobile);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NmTokens.gray900,
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        boxShadow: NmTokens.shadowElevated,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 身份行：头像 + 昵称/手机号 + 登录状态
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // H5 `.avatar-box`：60×60、gray-700 底、2px 边框（圆角方形）。
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.gray700,
                  borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                  border: Border.all(color: NmTokens.gray700, width: 2),
                ),
                child: const Icon(Icons.person, size: 26, color: NmTokens.textInverse),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.textInverse,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      maskedMobile,
                      style: const TextStyle(fontSize: 13, color: NmTokens.gray400),
                    ),
                  ],
                ),
              ),
              // 角色徽章：gray-700 底 + 灰边框（H5 `.role-badge` 的第二段覆盖）。
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: NmTokens.gray700,
                  border: Border.all(color: NmTokens.gray700),
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_outlined, size: 12, color: NmTokens.orange600),
                    SizedBox(width: 4),
                    Text(
                      'Owner',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.orange600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 账号 ID 行。刻意**不画分隔线**（维护者要求）——那条约等于给
          // 身份区加了下划线，纯装饰。
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '账号 ID',
                      style: TextStyle(fontSize: 12, color: NmTokens.gray500),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      _accountId.isEmpty ? '暂不可用' : _accountId,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NmTokens.gray400,
                        fontFeatures: [FontFeature.tabularFigures()],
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
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _copied ? NmTokens.green600 : NmTokens.gray700,
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                    child: Icon(
                      _copied ? Icons.check : Icons.copy_outlined,
                      size: 16,
                      color: NmTokens.textInverse,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.lock_outline, size: 13, color: NmTokens.gray500),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  '账号信息仅用于识别你的工作区',
                  style: TextStyle(fontSize: 11, color: NmTokens.gray500),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// AI 阅读偏好面板。对应 H5 `.control-panel.ai-pulse-panel`。
  ///
  /// 面板是**扁平**的：透明底、无圆角无阴影，只有上下分隔线。
  /// 面板标题旁不再有英文 eyebrow（`AI DISPLAY`）。
  Widget _aiPreferencePanel() {
    return _panel(
      title: 'AI 阅读偏好',
      desc: '两个偏好只保存在当前设备，随时可以调整。',
      orbitIcon: Icons.auto_awesome,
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

  /// 下载位置面板。
  ///
  /// 位置**仅本机、按账号隔离**，与展示偏好同一套语义（不跨设备同步）。
  /// 文件写入应用专属目录——Android 10+ 下第三方应用无法直接写公共
  /// 「下载」，要写得接 MediaStore 或申请敏感权限，代价与风险都不划算。
  Widget _downloadPanel() {
    final custom = _downloadDir;
    final desc = custom == null || custom.isEmpty
        ? (_defaultDownloadDir.isEmpty ? '应用专属目录' : _defaultDownloadDir)
        : custom;
    return _panel(
      title: '下载位置',
      desc: '下载的文件保存在当前设备，按账号区分，不会同步到其他设备。',
      orbitIcon: Icons.download_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.folder_outlined,
          iconColor: NmTokens.orange600,
          title: '文件保存位置',
          desc: desc,
          onTap: _editDownloadDir,
        ),
      ],
    );
  }

  /// 数据边界面板。对应 H5 `.control-panel.quick-panel`。
  Widget _boundaryPanel() {
    return _panel(
      title: '数据边界',
      desc: '你可以随时查看来源和处理规则。',
      orbitIcon: Icons.shield_outlined,
      children: [
        _quickLink(
          first: true,
          icon: Icons.groups_outlined,
          iconColor: NmTokens.green600,
          title: '管理数据来源',
          desc: _sourceDesc,
          descIsError: _statsError,
          onTap: _goGroups,
        ),
        if (_statsError)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton.icon(
              onPressed: _loadSources,
              icon: const Icon(Icons.refresh, size: 14, color: NmTokens.textSecondary),
              label: const Text('重新获取来源', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
            ),
          ),
        _quickLink(
          icon: Icons.verified_user_outlined,
          iconColor: NmTokens.indigo600,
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

  /// 昵称若本身就是手机号，同样按手机号规则脱敏——
  /// 只对副标题脱敏而放过昵称，等于把号码换个地方露出来。
  static String _maskIfPhone(String value) =>
      RegExp(r'^\d{7,}$').hasMatch(value) ? _maskPhone(value) : value;
}
