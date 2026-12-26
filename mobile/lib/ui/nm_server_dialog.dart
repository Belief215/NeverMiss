/// 服务器地址配置复用弹窗（登录页与设置页共用，基于 [NmDialog.show]）。
library;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/nm_client.dart';
import '../core/server_config_store.dart';
import '../core/server_switch_coordinator.dart';
import 'nm_dialog.dart';
import 'nm_feedback.dart';
import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 服务器地址配置弹窗入口。
abstract final class NmServerDialog {
  static Future<ServerSwitchOutcome?> show(
    BuildContext context, {
    required NmClient client,
    required bool isLoggedIn,
    Future<void> Function()? onSwitchedToLogin,
    Dio? probeDio,
    ServerOriginPersister? persist,
  }) {
    return NmDialog.show<ServerSwitchOutcome>(
      context,
      title: '服务器地址',
      subtitle: '配置当前设备连接的 NeverMiss 服务端根地址（仅本机生效）',
      content: _NmServerDialogBody(
        client: client,
        isLoggedIn: isLoggedIn,
        onSwitchedToLogin: onSwitchedToLogin,
        probeDio: probeDio,
        persist: persist,
      ),
      actions: const [],
    );
  }
}

class _NmServerDialogBody extends StatefulWidget {
  const _NmServerDialogBody({
    required this.client,
    required this.isLoggedIn,
    this.onSwitchedToLogin,
    this.probeDio,
    this.persist,
  });

  final NmClient client;
  final bool isLoggedIn;
  final Future<void> Function()? onSwitchedToLogin;
  final Dio? probeDio;
  final ServerOriginPersister? persist;

  @override
  State<_NmServerDialogBody> createState() => _NmServerDialogBodyState();
}

class _NmServerDialogBodyState extends State<_NmServerDialogBody> {
  late final TextEditingController _controller = TextEditingController(
    text: ServerConfigStore.currentBaseUrl,
  );

  String? _parsedOrigin;
  String? _validationError;
  ServerHealthResult? _probeResult;
  String? _probedOrigin;
  bool _testing = false;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _revalidate(_controller.text);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _revalidate(String raw) {
    try {
      _parsedOrigin = ServerUrlValidator.validateOrigin(raw);
      _validationError = null;
    } on ServerUrlException catch (e) {
      _parsedOrigin = null;
      _validationError = e.message;
    }
  }

  void _onChanged(String raw) {
    setState(() {
      _revalidate(raw);
      _saveError = null;
      if (_probedOrigin != _parsedOrigin) {
        _probeResult = null;
        _probedOrigin = null;
      }
    });
  }

  Future<void> _testConnection() async {
    final origin = _parsedOrigin;
    if (origin == null || _testing || _saving) return;
    setState(() {
      _testing = true;
      _saveError = null;
      _probeResult = null;
      _probedOrigin = null;
    });
    final result = await NmClient.checkHealth(origin, probeDio: widget.probeDio);
    if (!mounted) return;
    setState(() {
      _testing = false;
      if (_parsedOrigin == origin) {
        _probeResult = result;
        _probedOrigin = origin;
      }
    });
  }

  Future<void> _handleSave() async {
    final target = _parsedOrigin;
    if (target == null || _saving || _testing) return;
    final originChanged = target != ServerConfigStore.currentBaseUrl;
    final probeFailed =
        _probeResult != null && _probedOrigin == target && !_probeResult!.ok;

    if (originChanged && (widget.isLoggedIn || probeFailed)) {
      final confirmed = await _confirmSwitch(
        targetOrigin: target,
        isReset: false,
        probeFailed: probeFailed,
        probeReason: _probeResult?.message,
      );
      if (!confirmed || !mounted) return;
    }
    await _applySwitch(rawUrl: target, resetToDefault: false);
  }

  Future<void> _handleResetDefault() async {
    if (_saving || _testing) return;
    final defaultOrigin = ServerConfigStore.defaultBaseUrl;
    final originChanged = defaultOrigin != ServerConfigStore.currentBaseUrl;

    if (originChanged && widget.isLoggedIn) {
      final confirmed = await _confirmSwitch(
        targetOrigin: defaultOrigin,
        isReset: true,
        probeFailed: false,
      );
      if (!confirmed || !mounted) return;
    }
    await _applySwitch(resetToDefault: true);
  }

  Future<bool> _confirmSwitch({
    required String targetOrigin,
    required bool isReset,
    required bool probeFailed,
    String? probeReason,
  }) async {
    final c = context.nmColors;
    final lines = <String>[
      '目标地址：$targetOrigin',
      if (widget.isLoggedIn)
        '切换服务器将退出当前账号并清理本机页面缓存，保存后需在新服务器重新登录。',
      if (probeFailed)
        '连接测试未通过（${probeReason ?? '无法连接'}），确认仍要带警告保存吗？',
      if (ServerConfigStore.isNonLoopbackCleartextOrigin(targetOrigin))
        '提示：该地址使用非本机明文 http://，流量未加密。',
    ];
    final title = widget.isLoggedIn
        ? (isReset ? '确认恢复默认服务器？' : '确认切换服务器？')
        : '连接测试未通过';
    final confirmLabel = widget.isLoggedIn
        ? (probeFailed ? '仍要切换并退出' : (isReset ? '恢复并退出' : '切换并退出'))
        : '仍要保存';

    final ok = await NmDialog.show<bool>(
      context,
      title: title,
      subtitle: lines.join('\n'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(foregroundColor: c.inkSecondary),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: widget.isLoggedIn ? c.danger : c.warning,
            foregroundColor: c.inkInverse,
          ),
          child: Text(confirmLabel),
        ),
      ],
    );
    return ok == true;
  }

  Future<void> _applySwitch({
    String? rawUrl,
    required bool resetToDefault,
  }) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final outcome = await ServerSwitchCoordinator.apply(
        client: widget.client,
        rawUrl: rawUrl,
        resetToDefault: resetToDefault,
        isLoggedIn: widget.isLoggedIn,
        onSwitchedToLogin: widget.onSwitchedToLogin,
        persist: widget.persist,
      );
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(outcome);
      }
    } on ServerUrlException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存服务器地址失败，请重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final defaultOrigin = ServerConfigStore.defaultBaseUrl;
    final showNonLoopbackHttpWarn = _parsedOrigin != null &&
        ServerConfigStore.isNonLoopbackCleartextOrigin(_parsedOrigin!);
    final canReset = !_saving &&
        !_testing &&
        (ServerConfigStore.isCustom || _controller.text.trim() != defaultOrigin);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _currentOriginBox(c),
        const SizedBox(height: NmSpace.md),
        Text('服务器根地址', style: NmTextStyles.label.copyWith(color: c.inkPrimary)),
        const SizedBox(height: NmSpace.xs),
        _urlField(c),
        const SizedBox(height: NmSpace.xs),
        _testRow(c),
        if (_validationError != null) ...[
          const SizedBox(height: NmSpace.sm),
          NmNotice(tone: NmNoticeTone.error, child: Text(_validationError!)),
        ],
        if (showNonLoopbackHttpWarn) ...[
          const SizedBox(height: NmSpace.sm),
          _statusBox(
            bg: c.warningSoft,
            border: c.warningBorder,
            fg: c.warning,
            icon: Icons.warning_amber_rounded,
            text: '当前为非本机明文 http:// 连接，流量未加密；仅建议在可信局域网或 Tailscale 中使用，公网请改用 https://。',
          ),
        ],
        if (_probeResult != null) ...[
          const SizedBox(height: NmSpace.sm),
          _probeResult!.ok
              ? _statusBox(
                  bg: c.successSoft,
                  border: c.successBorder,
                  fg: c.success,
                  icon: Icons.check_circle_outline_rounded,
                  text: '已连通（${_probeResult!.normalizedOrigin}），点击「保存」后生效',
                )
              : _statusBox(
                  bg: c.warningSoft,
                  border: c.warningBorder,
                  fg: c.warning,
                  icon: Icons.error_outline_rounded,
                  text: '${_probeResult!.message}。若确认地址无误，仍可带警告保存。',
                ),
        ],
        if (widget.isLoggedIn) ...[
          const SizedBox(height: NmSpace.sm),
          const NmNotice(
            child: Text('切换为其他服务器将退出当前账号并清理本机页面缓存，保存后需重新登录。'),
          ),
        ],
        if (_saveError != null) ...[
          const SizedBox(height: NmSpace.sm),
          NmNotice(tone: NmNoticeTone.error, child: Text(_saveError!)),
        ],
        const SizedBox(height: NmSpace.lg),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: NmSpace.xs,
            runSpacing: NmSpace.xs,
            children: [
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: c.inkSecondary),
                child: const Text('取消'),
              ),
              TextButton(
                key: const ValueKey('server-dialog-reset-btn'),
                onPressed: canReset ? _handleResetDefault : null,
                style: TextButton.styleFrom(foregroundColor: c.brand),
                child: const Text('恢复默认'),
              ),
              FilledButton(
                key: const ValueKey('server-dialog-save-btn'),
                onPressed: (_parsedOrigin != null && !_saving && !_testing)
                    ? _handleSave
                    : null,
                child: Text(_saving ? '保存中...' : '保存'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _currentOriginBox(NmColors c) {
    final isCustom = ServerConfigStore.isCustom;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: c.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: NmSpace.xs,
            runSpacing: NmSpace.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('当前生效', style: NmTextStyles.caption.copyWith(color: c.inkMuted)),
              NmBadge(
                label: isCustom ? '自定义' : '默认',
                tone: isCustom ? NmBadgeTone.brand : NmBadgeTone.neutral,
                compact: true,
              ),
              if (ServerConfigStore.isCleartext)
                const NmBadge(label: '明文 http', tone: NmBadgeTone.warning, compact: true),
            ],
          ),
          const SizedBox(height: NmSpace.xxs),
          SelectableText(
            ServerConfigStore.currentBaseUrl,
            style: NmTextStyles.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: c.inkPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _urlField(NmColors c) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
      borderSide: BorderSide(color: c.borderHairline),
    );
    return TextField(
      key: const ValueKey('server-dialog-url-input'),
      controller: _controller,
      enabled: !_saving,
      keyboardType: TextInputType.url,
      autocorrect: false,
      enableSuggestions: false,
      style: TextStyle(fontSize: 14, color: c.inkPrimary),
      decoration: InputDecoration(
        hintText: 'https://nm.example.com 或 http://192.168.1.10:8080',
        hintStyle: TextStyle(fontSize: 12.5, color: c.inkPlaceholder),
        filled: true,
        fillColor: c.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
      ),
      onChanged: _onChanged,
    );
  }

  Widget _testRow(NmColors c) => Row(
        children: [
          OutlinedButton.icon(
            key: const ValueKey('server-dialog-test-btn'),
            onPressed: (_parsedOrigin != null && !_testing && !_saving)
                ? _testConnection
                : null,
            icon: _testing
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: c.brand),
                  )
                : Icon(Icons.network_check_rounded, size: 16, color: c.brand),
            label: Text(_testing ? '测试中...' : '测试连接'),
            style: OutlinedButton.styleFrom(
              foregroundColor: c.brand,
              side: BorderSide(color: c.brandBorder),
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
          const SizedBox(width: NmSpace.xs),
          Expanded(
            child: Text(
              '仅探测健康接口，不会自动保存',
              style: NmTextStyles.caption.copyWith(fontSize: 11.5, color: c.inkMuted),
            ),
          ),
        ],
      );

  Widget _statusBox({
    required Color bg,
    required Color border,
    required Color fg,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: NmSpace.xs),
          Expanded(
            child: Text(
              text,
              style: NmTextStyles.caption.copyWith(height: 1.55, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
