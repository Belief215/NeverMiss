part of 'settings_page.dart';

extension _SettingsDialogs on _SettingsPageState {
  /// 选择下载目录。
  ///
  /// 用输入框而不是系统目录选择器：应用专属目录下系统选择器能选到的地方
  /// 未必可写，而引入目录选择器需要额外依赖（本轮只批准了 path_provider）。
  Future<void> _editDownloadDir() async {
    final controller = TextEditingController(text: _downloadDir ?? '');
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('设置下载位置'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _defaultDownloadDir.isEmpty
                  ? '留空则使用默认目录。'
                  : '留空则使用默认目录：\n$_defaultDownloadDir',
              style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '自定义目录绝对路径',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(''),
            child: const Text('恢复默认'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    final accountId = AuthStore.instance.accountIdSync;
    final ok = await DownloadPreferencesStore.write(accountId, result);
    if (!mounted) return;
    if (!ok) {
      // 不伪报成功：写失败就让用户知道，并保留原值。
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('下载位置保存失败')),
      );
      return;
    }
    _update(() => _downloadDir = (result.trim().isEmpty ? null : result.trim()));
  }

  /// 数据使用说明抽屉。五段边界与 H5 `SettingsDataUsageSheet` 逐条一致。
  ///
  /// 这些文案是产品对用户的**事实承诺**，不能自行改写或省略：
  /// 特别是"不抽取文件正文"与"退出登录不删除对话记录"两句，
  /// 改错会直接造成用户对数据边界的误解。
  Future<void> _showDataUsage() async {
    const sections = <(String, String)>[
      ('本机偏好', 'AI 展示偏好保存在当前设备，并按账号区分，不会同步到其他设备。'),
      ('模型处理', '对话及回答所需的业务上下文会发送到当前部署配置的模型服务。'),
      ('来源范围', '关闭来源接收会影响当前账号可查看的内容，不会停止组织侧采集与 AI 处理，也不会删除已有记录。'),
      ('文件内容', '当前内置文件查询工具读取文件名称等元信息，不抽取文件正文。你主动粘贴的内容仍会随对话发送。'),
      ('对话记录', '对话记录保存在服务端。退出登录不会删除记录；会话删除在助理页管理。'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NmTokens.bgCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: NmTokens.borderLight,
                    borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  ),
                ),
              ),
              const Text(
                '数据使用说明',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: NmTokens.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              for (final (title, text) in sections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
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
                      const SizedBox(height: 4),
                      Text(
                        text,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.7,
                          color: NmTokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 退出确认。对齐 H5 `SmartModal`：标题「退出当前账号？」、
  /// 说明「云端记录将保留。」、动作「取消 / 退出」。
  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出当前账号？'),
        content: const Text('云端记录将保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: NmTokens.red600),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _logout();
  }
}
