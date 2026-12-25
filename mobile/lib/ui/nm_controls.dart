/// 基础卡片、主操作按钮与文本输入框组件。
library;

import 'package:flutter/material.dart';

import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 标准抬升白卡（Level 1 表面：`surfaceCard` + 1px 发丝边框 + 轻阴影）。
class NmCard extends StatelessWidget {
  const NmCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = NmTokens.radiusLg,
    this.elevated = true,
    this.backgroundColor,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final bool elevated;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Container(
      margin: margin,
      padding: padding ?? const EdgeInsets.all(NmSpace.cardPadding),
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surfaceCard,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? c.borderHairline),
        boxShadow: elevated ? NmTokens.shadowSubtle : null,
      ),
      child: child,
    );
  }
}

/// 主操作按钮；最小触控高度 44px，统一采用品牌主色。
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
    final c = context.nmColors;
    final disabled = onPressed == null || loading;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: disabled ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: c.brand,
          disabledBackgroundColor: c.brand.withValues(alpha: 0.45),
          foregroundColor: c.inkInverse,
          disabledForegroundColor: c.inkInverse,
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
              style: NmTextStyles.bodyStrong.copyWith(
                fontSize: 15,
                color: c.inkInverse,
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}

/// 文本输入框。
class NmField extends StatelessWidget {
  const NmField({
    super.key,
    required this.controller,
    this.hintText,
    this.keyboardType,
    this.maxLength,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? hintText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      obscureText: obscureText,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      style: TextStyle(fontSize: 16, color: c.inkPrimary),
      decoration: InputDecoration(
        counterText: '',
        hintText: hintText,
        hintStyle: TextStyle(
          fontSize: 15,
          color: c.inkPlaceholder,
        ),
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: c.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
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
    );
  }
}
