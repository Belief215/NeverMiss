/// 基础卡片、主操作按钮与文本输入框组件。
library;

import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 白底抬升卡片。对应 `.nm-surface` / `--nm-shadow-card`。
class NmCard extends StatelessWidget {
  const NmCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: NmTokens.borderSoft),
        boxShadow: NmTokens.shadowCard,
      ),
      child: child,
    );
  }
}

/// 主操作按钮。对应 `NmButton`；最小触控高度 44px。
class NmButton extends StatelessWidget {
  const NmButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.trailing,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: disabled ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: NmTokens.primary,
          disabledBackgroundColor: NmTokens.primary.withValues(alpha: 0.45),
          foregroundColor: NmTokens.textInverse,
          disabledForegroundColor: NmTokens.textInverse,
          minimumSize: const Size.fromHeight(NmTokens.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}

/// 文本输入。对应 `NmField`。
class NmField extends StatelessWidget {
  const NmField({
    super.key,
    required this.controller,
    this.hintText,
    this.keyboardType,
    this.maxLength,
    this.prefixIcon,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? hintText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final Widget? prefixIcon;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 16, color: NmTokens.textPrimary),
      decoration: InputDecoration(
        counterText: '',
        hintText: hintText,
        hintStyle: const TextStyle(
          fontSize: 15,
          color: NmTokens.textPlaceholder,
        ),
        prefixIcon: prefixIcon,
        filled: true,
        fillColor: NmTokens.bgSoft,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.borderSoft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.primary),
        ),
      ),
    );
  }
}
