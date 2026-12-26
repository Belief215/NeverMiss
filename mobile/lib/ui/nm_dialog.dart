/// 统一居中模态弹窗组件（M4-2a 窗口规范）。
///
/// 统一处理：
/// - 遮罩（[NmTokens.scrim]）；
/// - 圆角（[NmTokens.dialogRadius] = 20px）、纯白表面、1px 发丝边与浮层阴影；
/// - 进出动画（220ms 淡入 + 0.94→1.0 微缩放，标准缓动曲线）；
/// - 键盘避让（`MediaQuery.viewInsetsOf`）与安全区保护。
library;

import 'package:flutter/material.dart';

import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 居中模态弹窗统一入口。
abstract final class NmDialog {
  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    String? subtitle,
    Widget? content,
    required List<Widget> actions,
    bool barrierDismissible = true,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: title,
      barrierColor: NmTokens.scrim,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) => _NmDialogFrame(
        title: title,
        subtitle: subtitle,
        content: content,
        actions: actions,
      ),
      transitionBuilder: _transitionBuilder,
    );
  }

  /// 单行文本输入弹窗（如会话重命名），控制器生命周期绑定于弹窗内部 State，
  /// 避免在关闭退场动画尚未结束前提前 dispose。
  static Future<String?> prompt(
    BuildContext context, {
    required String title,
    String? subtitle,
    String initialValue = '',
    String hintText = '',
    int? maxLength,
    String cancelLabel = '取消',
    String confirmLabel = '保存',
  }) {
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: NmTokens.scrim,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => _NmPromptDialog(
        title: title,
        subtitle: subtitle,
        initialValue: initialValue,
        hintText: hintText,
        maxLength: maxLength,
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
      ),
      transitionBuilder: _transitionBuilder,
    );
  }

  static Widget _transitionBuilder(
    BuildContext ctx,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: NmTokens.easeStandard,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

class _NmDialogFrame extends StatelessWidget {
  const _NmDialogFrame({
    required this.title,
    this.subtitle,
    this.content,
    required this.actions,
  });

  final String title;
  final String? subtitle;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          NmSpace.lg,
          NmSpace.lg,
          NmSpace.lg,
          NmSpace.lg + viewInsets.bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(NmSpace.lg),
                decoration: BoxDecoration(
                  color: c.surfaceCard,
                  borderRadius: BorderRadius.circular(NmTokens.dialogRadius),
                  border: Border.all(color: c.borderHairline),
                  boxShadow: NmTokens.shadowFloating,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: NmTextStyles.sectionTitle.copyWith(
                          fontSize: 17,
                          color: c.inkPrimary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: NmSpace.xs),
                        Text(
                          subtitle!,
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 13,
                            color: c.inkMuted,
                          ),
                        ),
                      ],
                      if (content != null) ...[
                        const SizedBox(height: NmSpace.md),
                        content!,
                      ],
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: NmSpace.lg),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: NmSpace.xs,
                            runSpacing: NmSpace.xs,
                            children: actions,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NmPromptDialog extends StatefulWidget {
  const _NmPromptDialog({
    required this.title,
    this.subtitle,
    required this.initialValue,
    required this.hintText,
    this.maxLength,
    required this.cancelLabel,
    required this.confirmLabel,
  });

  final String title;
  final String? subtitle;
  final String initialValue;
  final String hintText;
  final int? maxLength;
  final String cancelLabel;
  final String confirmLabel;

  @override
  State<_NmPromptDialog> createState() => _NmPromptDialogState();
}

class _NmPromptDialogState extends State<_NmPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    Navigator.of(context).pop(raw.trim());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return _NmDialogFrame(
      title: widget.title,
      subtitle: widget.subtitle,
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        style: TextStyle(fontSize: 15, color: c.inkPrimary),
        decoration: InputDecoration(
          hintText: widget.hintText,
          hintStyle: TextStyle(fontSize: 14, color: c.inkPlaceholder),
          counterText: '',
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
        onSubmitted: _submit,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: c.inkSecondary,
            minimumSize: const Size(64, NmTokens.touchTarget),
          ),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => _submit(_controller.text),
          style: FilledButton.styleFrom(
            minimumSize: const Size(76, NmTokens.touchTarget),
          ),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
