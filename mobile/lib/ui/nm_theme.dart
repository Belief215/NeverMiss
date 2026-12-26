/// NeverMiss 主题与语义色彩扩展（Light-first + Dark-ready）。
///
/// 通过 `ThemeExtension<NmColors>` 把中性表面、墨阶、品牌主色与状态语义色
/// 挂入全局 `ThemeData`，彻底消除 `ColorScheme.fromSeed` 造成的默认 M3 色泄漏，
/// 并为后续接入暗黑模式预留零重构的扩展槽位。
library;

import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// NeverMiss 语义色板扩展。
@immutable
class NmColors extends ThemeExtension<NmColors> {
  const NmColors({
    required this.surfaceCanvas,
    required this.surfaceCard,
    required this.surfaceSubtle,
    required this.surfaceElevated,
    required this.borderHairline,
    required this.borderStrong,
    required this.divider,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.inkPlaceholder,
    required this.inkInverse,
    required this.brand,
    required this.brandStrong,
    required this.brandSoft,
    required this.brandBorder,
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
    required this.warning,
    required this.warningSoft,
    required this.warningBorder,
    required this.success,
    required this.successSoft,
    required this.successBorder,
  });

  final Color surfaceCanvas;
  final Color surfaceCard;
  final Color surfaceSubtle;
  final Color surfaceElevated;

  final Color borderHairline;
  final Color borderStrong;
  final Color divider;

  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color inkPlaceholder;
  final Color inkInverse;

  final Color brand;
  final Color brandStrong;
  final Color brandSoft;
  final Color brandBorder;

  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;

  final Color warning;
  final Color warningSoft;
  final Color warningBorder;

  final Color success;
  final Color successSoft;
  final Color successBorder;

  /// M4 默认浅色语义色板（Calm Signal Workbench）。
  static const NmColors light = NmColors(
    surfaceCanvas: NmTokens.bgPage,
    surfaceCard: NmTokens.bgCard,
    surfaceSubtle: NmTokens.bgSoft,
    surfaceElevated: NmTokens.bgCard,
    borderHairline: NmTokens.borderHairline,
    borderStrong: NmTokens.borderStrong,
    divider: NmTokens.divider,
    inkPrimary: NmTokens.textPrimary,
    inkSecondary: NmTokens.textSecondary,
    inkMuted: NmTokens.textMuted,
    inkPlaceholder: NmTokens.textPlaceholder,
    inkInverse: NmTokens.textInverse,
    brand: NmTokens.primary,
    brandStrong: NmTokens.primaryStrong,
    brandSoft: NmTokens.blue50,
    brandBorder: NmTokens.blue100,
    danger: NmTokens.red600,
    dangerSoft: NmTokens.red50,
    dangerBorder: NmTokens.red100,
    warning: NmTokens.amber600,
    warningSoft: NmTokens.amber50,
    warningBorder: NmTokens.amber200,
    success: NmTokens.green600,
    successSoft: NmTokens.green50,
    successBorder: NmTokens.green100,
  );

  /// 暗黑模式预留色板（待后续暗黑模式开关接入时直接启用）。
  static const NmColors dark = NmColors(
    surfaceCanvas: Color(0xFF0B0F17),
    surfaceCard: Color(0xFF111827),
    surfaceSubtle: Color(0xFF1E293B),
    surfaceElevated: Color(0xFF1F2937),
    borderHairline: Color(0x1AF8FAFC),
    borderStrong: Color(0x2EF8FAFC),
    divider: Color(0x14F8FAFC),
    inkPrimary: Color(0xFFF8FAFC),
    inkSecondary: Color(0xFFCBD5E1),
    inkMuted: Color(0xFF94A3B8),
    inkPlaceholder: Color(0xFF64748B),
    inkInverse: Color(0xFFFFFFFF),
    brand: Color(0xFF3B82F6),
    brandStrong: Color(0xFF60A5FA),
    brandSoft: Color(0x262563EB),
    brandBorder: Color(0x4D3B82F6),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0x26EF4444),
    dangerBorder: Color(0x4DF87171),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x26F59E0B),
    warningBorder: Color(0x4DFBBF24),
    success: Color(0xFF4ADE80),
    successSoft: Color(0x2622C55E),
    successBorder: Color(0x4D4ADE80),
  );

  @override
  NmColors copyWith({
    Color? surfaceCanvas,
    Color? surfaceCard,
    Color? surfaceSubtle,
    Color? surfaceElevated,
    Color? borderHairline,
    Color? borderStrong,
    Color? divider,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? inkPlaceholder,
    Color? inkInverse,
    Color? brand,
    Color? brandStrong,
    Color? brandSoft,
    Color? brandBorder,
    Color? danger,
    Color? dangerSoft,
    Color? dangerBorder,
    Color? warning,
    Color? warningSoft,
    Color? warningBorder,
    Color? success,
    Color? successSoft,
    Color? successBorder,
  }) {
    return NmColors(
      surfaceCanvas: surfaceCanvas ?? this.surfaceCanvas,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      borderHairline: borderHairline ?? this.borderHairline,
      borderStrong: borderStrong ?? this.borderStrong,
      divider: divider ?? this.divider,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      inkPlaceholder: inkPlaceholder ?? this.inkPlaceholder,
      inkInverse: inkInverse ?? this.inkInverse,
      brand: brand ?? this.brand,
      brandStrong: brandStrong ?? this.brandStrong,
      brandSoft: brandSoft ?? this.brandSoft,
      brandBorder: brandBorder ?? this.brandBorder,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      dangerBorder: dangerBorder ?? this.dangerBorder,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      warningBorder: warningBorder ?? this.warningBorder,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      successBorder: successBorder ?? this.successBorder,
    );
  }

  @override
  NmColors lerp(ThemeExtension<NmColors>? other, double t) {
    if (other is! NmColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return NmColors(
      surfaceCanvas: l(surfaceCanvas, other.surfaceCanvas),
      surfaceCard: l(surfaceCard, other.surfaceCard),
      surfaceSubtle: l(surfaceSubtle, other.surfaceSubtle),
      surfaceElevated: l(surfaceElevated, other.surfaceElevated),
      borderHairline: l(borderHairline, other.borderHairline),
      borderStrong: l(borderStrong, other.borderStrong),
      divider: l(divider, other.divider),
      inkPrimary: l(inkPrimary, other.inkPrimary),
      inkSecondary: l(inkSecondary, other.inkSecondary),
      inkMuted: l(inkMuted, other.inkMuted),
      inkPlaceholder: l(inkPlaceholder, other.inkPlaceholder),
      inkInverse: l(inkInverse, other.inkInverse),
      brand: l(brand, other.brand),
      brandStrong: l(brandStrong, other.brandStrong),
      brandSoft: l(brandSoft, other.brandSoft),
      brandBorder: l(brandBorder, other.brandBorder),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      dangerBorder: l(dangerBorder, other.dangerBorder),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      warningBorder: l(warningBorder, other.warningBorder),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      successBorder: l(successBorder, other.successBorder),
    );
  }
}

/// 便捷读取当前语义色板；若单测直接 pump 裸 `MaterialApp` 则安全回退浅色板。
extension NmThemeContext on BuildContext {
  NmColors get nmColors =>
      Theme.of(this).extension<NmColors>() ?? NmColors.light;
}

/// 全局 Material 3 `ThemeData` 工厂。
abstract final class NmTheme {
  static ThemeData light() => _build(Brightness.light, NmColors.light);

  /// 预留暗黑主题工厂，与 `NmColors.dark` 一一对应。
  static ThemeData dark() => _build(Brightness.dark, NmColors.dark);

  static ThemeData _build(Brightness brightness, NmColors c) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.brand,
      onPrimary: c.inkInverse,
      primaryContainer: c.brandSoft,
      onPrimaryContainer: c.brandStrong,
      secondary: c.inkSecondary,
      onSecondary: c.inkInverse,
      secondaryContainer: c.surfaceSubtle,
      onSecondaryContainer: c.inkPrimary,
      error: c.danger,
      onError: c.inkInverse,
      errorContainer: c.dangerSoft,
      onErrorContainer: c.danger,
      surface: c.surfaceCard,
      onSurface: c.inkPrimary,
      onSurfaceVariant: c.inkMuted,
      outline: c.borderStrong,
      outlineVariant: c.borderHairline,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.surfaceCanvas,
      dividerTheme: DividerThemeData(
        color: c.divider,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.brand,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.brand
              : c.borderStrong,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.brand,
          foregroundColor: c.inkInverse,
          minimumSize: const Size(0, NmTokens.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
          textStyle: NmTextStyles.bodyStrong,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.inkSecondary,
          backgroundColor: c.surfaceCard,
          side: BorderSide(color: c.borderHairline),
          minimumSize: const Size(0, NmTokens.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
          textStyle: NmTextStyles.bodyStrong,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.brand,
          textStyle: NmTextStyles.bodyStrong,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.dark
            ? c.surfaceElevated
            : NmTokens.textPrimary,
        contentTextStyle: NmTextStyles.caption.copyWith(
          color: brightness == Brightness.dark
              ? c.inkPrimary
              : NmTokens.textInverse,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        ),
      ),
      extensions: [c],
    );
  }
}
