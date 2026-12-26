part of 'settings_page.dart';

extension _SettingsDialogs on _SettingsPageState {
  /// 选择外观主题（跟随系统 / 浅色 / 深色）。
  Future<void> _pickThemeMode() async {
    const options = <(ThemeMode, String, IconData)>[
      (ThemeMode.system, '跟随系统', Icons.brightness_auto_outlined),
      (ThemeMode.light, '浅色模式', Icons.light_mode_outlined),
      (ThemeMode.dark, '深色模式', Icons.dark_mode_outlined),
    ];
    final current = AppPreferences.themeMode;
    final picked = await NmBottomSheet.showCompact<ThemeMode>(
      context,
      child: Builder(
        builder: (sheetCtx) {
          final c = sheetCtx.nmColors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NmSheetHeader(title: '外观主题'),
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.divider),
                InkWell(
                  onTap: () => Navigator.of(sheetCtx).pop(options[i].$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          options[i].$3,
                          size: 20,
                          color: current == options[i].$1 ? c.brand : c.inkMuted,
                        ),
                        const SizedBox(width: NmSpace.sm),
                        Expanded(
                          child: Text(
                            options[i].$2,
                            style: NmTextStyles.bodyStrong.copyWith(
                              color: current == options[i].$1
                                  ? c.brand
                                  : c.inkPrimary,
                            ),
                          ),
                        ),
                        if (current == options[i].$1)
                          Icon(Icons.check_rounded, size: 18, color: c.brand),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: NmSpace.xs),
            ],
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    await AppPreferences.setThemeMode(picked);
  }

  /// 选择默认启动页（下次打开工作台默认落点）。
  Future<void> _pickDefaultTab() async {
    final current = AppPreferences.defaultTab;
    final picked = await NmBottomSheet.showCompact<String>(
      context,
      child: Builder(
        builder: (sheetCtx) {
          final c = sheetCtx.nmColors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NmSheetHeader(
                title: '默认启动页',
                subtitle: '下次进入工作台时默认打开的页面',
              ),
              for (var i = 0; i < AppPreferences.startupTabs.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.divider),
                InkWell(
                  onTap: () => Navigator.of(sheetCtx)
                      .pop(AppPreferences.startupTabs[i].key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppPreferences.startupTabs[i].label,
                            style: NmTextStyles.bodyStrong.copyWith(
                              color: current == AppPreferences.startupTabs[i].key
                                  ? c.brand
                                  : c.inkPrimary,
                            ),
                          ),
                        ),
                        if (current == AppPreferences.startupTabs[i].key)
                          Icon(Icons.check_rounded, size: 18, color: c.brand),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: NmSpace.xs),
            ],
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    await AppPreferences.setDefaultTab(picked);
    if (mounted) _update(() {});
  }

  /// 修改服务器地址（复用 [NmServerDialog]；已登录切服前明示将退出账号并回登录页）。
  Future<void> _editServerAddress() async {
    final outcome = await NmServerDialog.show(
      context,
      client: widget.client,
      isLoggedIn: true,
      onSwitchedToLogin: () async {
        widget.onLoggedOut();
      },
    );
    if (!mounted || outcome == null) return;
    _update(() {});
    if (!outcome.changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('服务器地址未变化，保持当前登录状态')),
      );
    }
  }

  /// 设置下载位置（M4-2b：纳入 `NmDialog.show` 统一居中模态规范）。
  ///
  /// 文本控制器由私有 StatefulWidget 持有，避免退场动画未完成前提前 dispose。
  Future<void> _editDownloadDir() async {
    var draft = _downloadDir ?? '';
    final c = context.nmColors;

    final result = await NmDialog.show<String?>(
      context,
      title: '设置下载位置',
      subtitle: _defaultDownloadDir.isEmpty
          ? '留空则使用默认目录。'
          : '留空则使用默认目录：\n$_defaultDownloadDir',
      content: _DownloadDirInput(
        initialValue: draft,
        onChanged: (value) => draft = value,
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: c.inkSecondary,
            minimumSize: const Size(0, NmTokens.touchTarget),
          ),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          style: TextButton.styleFrom(
            foregroundColor: c.brand,
            minimumSize: const Size(0, NmTokens.touchTarget),
          ),
          child: const Text('恢复默认'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(draft),
          style: FilledButton.styleFrom(
            minimumSize: const Size(72, NmTokens.touchTarget),
          ),
          child: const Text('保存'),
        ),
      ],
    );
    if (result == null || !mounted) return;

    final accountId = AuthStore.instance.accountIdSync;
    final ok = await DownloadPreferencesStore.write(accountId, result);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('下载位置保存失败')),
      );
      return;
    }
    _update(
      () => _downloadDir = (result.trim().isEmpty ? null : result.trim()),
    );
  }

  /// 数据使用说明抽屉（M4-2b：纳入 `NmBottomSheet.showCompact` 统一窗口规范）。
  ///
  /// 五段边界文案为产品对用户的事实承诺，逐字保留不得改写或省略。
  Future<void> _showDataUsage() async {
    const sections = <(String, String)>[
      ('本机偏好', 'AI 展示偏好保存在当前设备，并按账号区分，不会同步到其他设备。'),
      ('模型处理', '对话及回答所需的业务上下文会发送到当前部署配置的模型服务。'),
      ('来源范围', '关闭来源接收会影响当前账号可查看的内容，不会停止组织侧采集与 AI 处理，也不会删除已有记录。'),
      ('文件内容', '当前内置文件查询工具读取文件名称等元信息，不抽取文件正文。你主动粘贴的内容仍会随对话发送。'),
      ('对话记录', '对话记录保存在服务端。退出登录不会删除记录；会话删除在助理页管理。'),
    ];

    await NmBottomSheet.showCompact<void>(
      context,
      child: Builder(
        builder: (sheetCtx) {
          final c = sheetCtx.nmColors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NmSheetHeader(
                title: '数据使用说明',
                subtitle: '模型、文件与对话的处理边界',
              ),
              Flexible(
                child: SingleChildScrollView(
                  physics: NmScrollPhysics.sheet,
                  padding: const EdgeInsets.fromLTRB(
                    NmSpace.lg,
                    NmSpace.md,
                    NmSpace.lg,
                    NmSpace.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < sections.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == sections.length - 1 ? 0 : NmSpace.md,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sections[i].$1,
                                style: NmTextStyles.bodyStrong.copyWith(
                                  fontSize: 13.5,
                                  color: c.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: NmSpace.xxs),
                              Text(
                                sections[i].$2,
                                style: NmTextStyles.body.copyWith(
                                  fontSize: 13,
                                  height: 1.65,
                                  color: c.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 退出确认弹窗（M4-2b：纳入 `NmDialog.show` 统一居中模态规范）。
  Future<void> _confirmLogout() async {
    final c = context.nmColors;
    final confirmed = await NmDialog.show<bool>(
      context,
      title: '退出当前账号？',
      subtitle: '云端记录将保留。',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: c.inkSecondary,
            minimumSize: const Size(64, NmTokens.touchTarget),
          ),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: c.danger,
            foregroundColor: c.inkInverse,
            minimumSize: const Size(76, NmTokens.touchTarget),
          ),
          child: const Text('退出'),
        ),
      ],
    );
    if (confirmed == true) await _logout();
  }
}

class _DownloadDirInput extends StatefulWidget {
  const _DownloadDirInput({
    required this.initialValue,
    required this.onChanged,
    required this.onSubmitted,
  });

  final String initialValue;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  State<_DownloadDirInput> createState() => _DownloadDirInputState();
}

class _DownloadDirInputState extends State<_DownloadDirInput> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return TextField(
      controller: _controller,
      autofocus: true,
      style: TextStyle(fontSize: 14, color: c.inkPrimary),
      decoration: InputDecoration(
        hintText: '自定义目录绝对路径',
        hintStyle: TextStyle(fontSize: 13.5, color: c.inkPlaceholder),
        filled: true,
        fillColor: c.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: BorderSide(color: c.borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: BorderSide(color: c.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
      ),
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
    );
  }
}
