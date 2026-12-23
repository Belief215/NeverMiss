import 'package:flutter/material.dart';

/// NeverMiss design tokens.
///
/// Mirrors `frontend/src/styles/design.scss` one-to-one. The Dart side must
/// never invent colours, radii or shadows: the H5 build is the visual baseline
/// and both clients are expected to look the same. When a value changes, change
/// it in both places and record the reason in AI_PROGRESS.md.
class NmTokens {
  NmTokens._();

  // ---------------------------------------------------------------------------
  // Semantic colours
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryStrong = Color(0xFF1D4ED8);
  static const Color accent = Color(0xFF9333EA);
  static const Color accentStrong = Color(0xFF7E22CE);

  static const Color bgPage = Color(0xFFF5F6F8);
  static const Color bgCard = Color(0xFFFFFFFF);
  static const Color bgSoft = Color(0xFFF0F2F5);

  // ---------------------------------------------------------------------------
  // 色阶（值逐项取自 frontend/src/App.vue，与 H5 逐值一致）
  //
  // 首页大量用色阶表达语义：红=紧急、橙=即将到期、蓝=普通、绿=完成。
  // 这些**刻意保留色阶**而不收敛为语义 token——同页需同时区分多种语义，
  // 语义 token 表达不了。色阶的合法用途仅限此类「同页多语义」场景。
  // ---------------------------------------------------------------------------
  static const Color red50 = Color(0xFFFEF2F2);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red500 = Color(0xFFEF4444);
  static const Color red700 = Color(0xFFB91C1C);

  static const Color orange50 = Color(0xFFFFF7ED);
  static const Color orange100 = Color(0xFFFFEDD5);
  static const Color orange200 = Color(0xFFFED7AA);
  static const Color orange400 = Color(0xFFFB923C);
  static const Color orange500 = Color(0xFFF97316);
  /// 助理主题的强调色来源（H5 `--nm-assistant-strong`）。
  static const Color orange700 = Color(0xFFC2410C);

  static const Color green50 = Color(0xFFF0FDF4);
  static const Color green100 = Color(0xFFDCFCE7);
  static const Color green200 = Color(0xFFBBF7D0);
  static const Color green500 = Color(0xFF22C55E);

  static const Color blue50 = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color blue500 = Color(0xFF3B82F6);

  static const Color indigo50 = Color(0xFFEEF2FF);
  static const Color indigo100 = Color(0xFFE0E7FF);
  static const Color indigo500 = Color(0xFF6366F1);

  static const Color purple50 = Color(0xFFFAF5FF);
  static const Color purple100 = Color(0xFFF3E8FF);
  static const Color purple200 = Color(0xFFE9D5FF);
  static const Color purple500 = Color(0xFFA855F7);

  static const Color emerald500 = Color(0xFF10B981);

  static const Color gray100 = Color(0xFFF3F4F6);
  static const Color gray200 = Color(0xFFE5E7EB);
  static const Color gray300 = Color(0xFFD1D5DB);
  static const Color gray400 = Color(0xFF9CA3AF);
  static const Color gray500 = Color(0xFF6B7280);
  static const Color gray600 = Color(0xFF4B5563);
  static const Color gray800 = Color(0xFF1F2937);

  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color textPlaceholder = Color(0xFF9CA3AF);
  static const Color textInverse = Color(0xFFFFFFFF);

  static const Color borderLight = Color(0xFFE5E7EB);
  /// `rgba(148, 163, 184, 0.22)`
  static const Color borderSoft = Color(0x3894A3B8);

  static const Color surfaceRaised = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEEF1F4);
  /// `rgba(100, 116, 139, 0.16)`
  static const Color divider = Color(0x2964748B);
  /// `rgba(37, 99, 235, 0.22)`
  static const Color focusRing = Color(0x382563EB);

  // ---------------------------------------------------------------------------
  // Per-page topic colours (frozen from the retired H5 design tokens)
  // ---------------------------------------------------------------------------
  static const Color blue600 = Color(0xFF2563EB);
  static const Color blue700 = Color(0xFF1D4ED8);
  static const Color purple600 = Color(0xFF9333EA);
  static const Color purple700 = Color(0xFF7E22CE);
  static const Color indigo600 = Color(0xFF4F46E5);
  static const Color green600 = Color(0xFF16A34A);
  static const Color green700 = Color(0xFF15803D);
  static const Color orange600 = Color(0xFFEA580C);
  static const Color gray700 = Color(0xFF374151);
  static const Color gray900 = Color(0xFF111827);
  static const Color red600 = Color(0xFFDC2626);

  // ---------------------------------------------------------------------------
  // Radii
  // ---------------------------------------------------------------------------
  static const double radiusXs = 4;
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 22;
  static const double radius2xl = 24;
  static const double radiusPill = 999;

  // ---------------------------------------------------------------------------
  // Shadows
  // ---------------------------------------------------------------------------
  /// `0 1px 3px rgba(15,23,42,.04), 0 8px 24px rgba(15,23,42,.04)`
  static const List<BoxShadow> shadowCard = [
    BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 1), blurRadius: 3),
    BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 8), blurRadius: 24),
  ];

  /// `0 18px 48px rgba(15,23,42,.14)`
  static const List<BoxShadow> shadowElevated = [
    BoxShadow(color: Color(0x240F172A), offset: Offset(0, 18), blurRadius: 48),
  ];

  // ---------------------------------------------------------------------------
  // Layout metrics
  // ---------------------------------------------------------------------------
  static const double pageMaxWidth = 480;
  static const double pagePaddingX = 16;
  static const double pagePaddingTop = 18;
  static const double pagePaddingBottom = 16;
  static const double tabbarSpace = 100;

  /// Minimum touch target, per the retired H5 style rules.
  static const double touchTarget = 44;

  // ---------------------------------------------------------------------------
  // Page headers — unified at 21px / 700 (2026-09-22)
  // ---------------------------------------------------------------------------
  static const double headerTitleSize = 21;
  static const FontWeight headerTitleWeight = FontWeight.w700;
  static const double headerSubtitleSize = 13;

  // ---------------------------------------------------------------------------
  // Motion (styles/animations.scss)
  // ---------------------------------------------------------------------------
  static const Duration motionFast = Duration(milliseconds: 200);
  static const Duration motionBase = Duration(milliseconds: 300);
  static const Duration motionEnter = Duration(milliseconds: 500);
  static const Duration motionEmphasis = Duration(milliseconds: 600);

  /// H5 `--nm-ease-standard`：cubic-bezier(0.16, 1, 0.3, 1)
  static const Cubic easeStandard = Cubic(0.16, 1, 0.3, 1);
  /// H5 `--nm-ease-emphasis`：cubic-bezier(0.34, 1.56, 0.64, 1)（带过冲）
  static const Cubic easeEmphasis = Cubic(0.34, 1.56, 0.64, 1);
  /// H5 抽屉曲线：cubic-bezier(0.32, 1.15, 0.45, 1)
  static const Cubic easeSheet = Cubic(0.32, 1.15, 0.45, 1);
  /// H5 卡片过渡：cubic-bezier(0.4, 0, 0.2, 1)
  static const Cubic easeCell = Cubic(0.4, 0, 0.2, 1);

  // 卡片入场错峰步长（H5 首页任务/文件列表用 index * 80ms）
  static const Duration entranceStagger = Duration(milliseconds: 80);
  static const Curve motionCurve = Cubic(0.22, 1, 0.36, 1);
}
