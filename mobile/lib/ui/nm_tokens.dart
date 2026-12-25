import 'package:flutter/material.dart';

/// NeverMiss Mobile 设计系统基础 Token（见 `mobile/DESIGN_SYSTEM.md`）。
///
/// 新页面与已迁移页面优先通过 `context.nmColors`（`NmTheme` / `NmColors`）、
/// [NmSpace] 与 [NmTextStyles] 读取语义值；下方保留的色阶常量用于兼容尚未迁移的
/// 既有页面与既有单测，待 M4 六页全量迁移完成后再逐步收敛。
class NmTokens {
  NmTokens._();

  // ---------------------------------------------------------------------------
  // 品牌主色与语义色（Calm Signal Workbench · 单一品牌钴蓝）
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryStrong = Color(0xFF1D4ED8);
  static const Color accent = Color(0xFF9333EA);
  static const Color accentStrong = Color(0xFF7E22CE);

  /// 极简冷白灰画布（Level 0）
  static const Color bgPage = Color(0xFFF7F8FA);
  /// 抬升纯白卡片表面（Level 1）
  static const Color bgCard = Color(0xFFFFFFFF);
  /// 柔和内嵌槽底色（Level 2）
  static const Color bgSoft = Color(0xFFF1F5F9);

  // ---------------------------------------------------------------------------
  // 语义预警琥珀色阶（Warning / Due Soon）
  // ---------------------------------------------------------------------------
  static const Color amber50 = Color(0xFFFFFBEB);
  static const Color amber200 = Color(0xFFFDE68A);
  static const Color amber600 = Color(0xFFD97706);

  // ---------------------------------------------------------------------------
  // 语义色阶与过渡兼容色阶（保留以兼容尚未迁移的 5 个页面及既有单测）
  // ---------------------------------------------------------------------------
  static const Color red50 = Color(0xFFFEF2F2);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red500 = Color(0xFFEF4444);
  static const Color red600 = Color(0xFFDC2626);
  static const Color red700 = Color(0xFFB91C1C);

  static const Color orange50 = Color(0xFFFFF7ED);
  static const Color orange100 = Color(0xFFFFEDD5);
  static const Color orange200 = Color(0xFFFED7AA);
  static const Color orange400 = Color(0xFFFB923C);
  static const Color orange500 = Color(0xFFF97316);
  static const Color orange600 = Color(0xFFEA580C);
  static const Color orange700 = Color(0xFFC2410C);

  static const Color green50 = Color(0xFFF0FDF4);
  static const Color green100 = Color(0xFFDCFCE7);
  static const Color green200 = Color(0xFFBBF7D0);
  static const Color green500 = Color(0xFF22C55E);
  static const Color green600 = Color(0xFF16A34A);
  static const Color green700 = Color(0xFF15803D);

  static const Color blue50 = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color blue500 = Color(0xFF3B82F6);
  static const Color blue600 = Color(0xFF2563EB);
  static const Color blue700 = Color(0xFF1D4ED8);

  static const Color indigo50 = Color(0xFFEEF2FF);
  static const Color indigo100 = Color(0xFFE0E7FF);
  static const Color indigo500 = Color(0xFF6366F1);
  static const Color indigo600 = Color(0xFF4F46E5);

  static const Color purple50 = Color(0xFFFAF5FF);
  static const Color purple100 = Color(0xFFF3E8FF);
  static const Color purple200 = Color(0xFFE9D5FF);
  static const Color purple500 = Color(0xFFA855F7);
  static const Color purple600 = Color(0xFF9333EA);
  static const Color purple700 = Color(0xFF7E22CE);

  static const Color emerald500 = Color(0xFF10B981);

  static const Color gray100 = Color(0xFFF3F4F6);
  static const Color gray200 = Color(0xFFE5E7EB);
  static const Color gray300 = Color(0xFFD1D5DB);
  static const Color gray400 = Color(0xFF9CA3AF);
  static const Color gray500 = Color(0xFF6B7280);
  static const Color gray600 = Color(0xFF4B5563);
  static const Color gray700 = Color(0xFF374151);
  static const Color gray800 = Color(0xFF1F2937);
  static const Color gray900 = Color(0xFF111827);

  // ---------------------------------------------------------------------------
  // 文本墨阶（Slate Ink Hierarchy）
  // ---------------------------------------------------------------------------
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textPlaceholder = Color(0xFF94A3B8);
  static const Color textInverse = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------------------
  // 边框、表面与分割线
  // ---------------------------------------------------------------------------
  /// 标准 1px 发丝边框：`rgba(15, 23, 42, 0.08)`
  static const Color borderHairline = Color(0x140F172A);
  /// 强调/聚焦边框：`rgba(15, 23, 42, 0.14)`
  static const Color borderStrong = Color(0x240F172A);
  static const Color borderLight = Color(0xFFE2E8F0);
  /// 柔和边框：`rgba(148, 163, 184, 0.22)`
  static const Color borderSoft = Color(0x3894A3B8);

  static const Color surfaceRaised = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F5F9);
  /// 细腻分隔线：`rgba(15, 23, 42, 0.07)`
  static const Color divider = Color(0x120F172A);
  /// 焦点环：`rgba(37, 99, 235, 0.22)`
  static const Color focusRing = Color(0x382563EB);
  /// 统一模态遮罩（抽屉与弹窗共用）：`rgba(15, 23, 42, 0.45)`
  static const Color scrim = Color(0x730F172A);

  // ---------------------------------------------------------------------------
  // 圆角刻度（标准 5 档：sm=8, md=12, lg=16, xl=22, 2xl=24, pill=999）
  // ---------------------------------------------------------------------------
  static const double radiusXs = 4;
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 22;
  static const double radius2xl = 24;
  static const double radiusPill = 999;

  /// 弹窗统一圆角（20px）与底部抽屉顶圆角（24px）
  static const double dialogRadius = 20;
  static const double sheetTopRadius = radius2xl;

  // ---------------------------------------------------------------------------
  // 阴影层级（Level 1 轻抬升 / Level 2 浮层）
  // ---------------------------------------------------------------------------
  /// Level 1 极轻卡片抬升阴影（Linear / Apple 质感）
  static const List<BoxShadow> shadowSubtle = [
    BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x080F172A), offset: Offset(0, 4), blurRadius: 12),
  ];

  /// 标准卡片阴影（与 shadowSubtle 对齐，保持既有调用方平滑升级）
  static const List<BoxShadow> shadowCard = shadowSubtle;

  /// Level 2 浮层阴影（悬浮胶囊、长按菜单、强调卡片）
  static const List<BoxShadow> shadowFloating = [
    BoxShadow(color: Color(0x1A0F172A), offset: Offset(0, 8), blurRadius: 28),
  ];

  /// 兼容既有 elevated 阴影引用
  static const List<BoxShadow> shadowElevated = shadowFloating;

  // ---------------------------------------------------------------------------
  // 布局基准
  // ---------------------------------------------------------------------------
  static const double pageMaxWidth = 480;
  static const double pagePaddingX = 16;
  static const double pagePaddingTop = 12;
  static const double pagePaddingBottom = 16;
  static const double tabbarSpace = 100;

  /// 最小触控热区（44×44）
  static const double touchTarget = 44;

  // ---------------------------------------------------------------------------
  // 六页统一页头基准（22px / 700）
  // ---------------------------------------------------------------------------
  static const double headerTitleSize = 22;
  static const FontWeight headerTitleWeight = FontWeight.w700;
  static const double headerSubtitleSize = 13;

  // ---------------------------------------------------------------------------
  // 动效参数（仅保留信息型动效与交互反馈，不做块级入场淡入）
  // ---------------------------------------------------------------------------
  static const Duration motionFast = Duration(milliseconds: 200);
  static const Duration motionBase = Duration(milliseconds: 300);
  static const Duration motionEnter = Duration(milliseconds: 500);
  static const Duration motionEmphasis = Duration(milliseconds: 600);

  static const Cubic easeStandard = Cubic(0.16, 1, 0.3, 1);
  static const Cubic easeEmphasis = Cubic(0.34, 1.56, 0.64, 1);
  static const Cubic easeSheet = Cubic(0.32, 1.15, 0.45, 1);
  static const Cubic easeCell = Cubic(0.4, 0, 0.2, 1);

  static const Duration entranceStagger = Duration(milliseconds: 80);
  static const Curve motionCurve = Cubic(0.22, 1, 0.36, 1);
}

/// 4pt 基准间距刻度，取代页面内零散魔法数字。
abstract final class NmSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  /// 语义布局间距别名
  static const double pageX = md;
  static const double sectionGap = xl;
  static const double cardGap = sm;
  static const double cardPadding = md;
  static const double inlineGap = xs;
}

/// 统一排版字阶（收编历史 19 种离散字号）。
abstract final class NmTextStyles {
  static const TextStyle displayMetric = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.1,
    letterSpacing: -0.6,
    color: NmTokens.textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle metric = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.4,
    color: NmTokens.textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle pageTitle = TextStyle(
    fontSize: NmTokens.headerTitleSize,
    fontWeight: NmTokens.headerTitleWeight,
    height: 1.25,
    letterSpacing: -0.4,
    color: NmTokens.textPrimary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: -0.2,
    color: NmTokens.textPrimary,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.4,
    letterSpacing: -0.1,
    color: NmTokens.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.65,
    color: NmTokens.textSecondary,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.45,
    color: NmTokens.textPrimary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: NmTokens.textMuted,
  );

  static const TextStyle label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: NmTokens.textSecondary,
  );

  static const TextStyle micro = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: 0.4,
    color: NmTokens.textMuted,
  );
}
