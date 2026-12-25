/// 群聊来源的平台展示配置。对应 H5 `constants/platformConfig.js` 的 `PLATFORM_CONFIG`。
library;

import 'package:flutter/material.dart';

/// 一个平台的展示配置。
class PlatformConfig {
  const PlatformConfig({
    required this.key,
    required this.name,
    required this.icon,
    required this.gradientStart,
    required this.gradientEnd,
    required this.tagColor,
    required this.badgeBackground,
    required this.badgeBorder,
  });

  /// 归一化后的键（Feishu / Discover / Slack / Telegram / GitHub）。
  final String key;
  final String name;
  final IconData icon;

  /// 图标块的渐变（H5 用 `linear-gradient(135deg, start, end)`）。
  final Color gradientStart;
  final Color gradientEnd;

  /// 分布条与徽章的主色。
  final Color tagColor;
  final Color badgeBackground;
  final Color badgeBorder;

  List<Color> get gradient => [gradientStart, gradientEnd];
}

/// 平台配置表。数值逐项对齐 H5 的 `PLATFORM_CONFIG`。
///
/// **刻意保留 H5 的十六进制值**而不是换成主题 token：这些是**平台品牌色**
/// （飞书蓝、Slack 紫、GitHub 深灰…），编码的是"这是哪个平台"，
/// 不属于设计系统的色阶，换成 token 反而会失去品牌辨识度。
abstract final class PlatformConfigs {
  static const feishu = PlatformConfig(
    key: 'Feishu',
    name: '飞书',
    icon: Icons.send_outlined,
    gradientStart: Color(0xFF1890FF),
    gradientEnd: Color(0xFF096DD9),
    tagColor: Color(0xFF1890FF),
    badgeBackground: Color(0xFF1890FF),
    badgeBorder: Color(0xFF40A9FF),
  );

  static const discover = PlatformConfig(
    key: 'Discover',
    name: 'Discover',
    icon: Icons.explore_outlined,
    gradientStart: Color(0xFFF59E0B),
    gradientEnd: Color(0xFFD97706),
    tagColor: Color(0xFFF59E0B),
    badgeBackground: Color(0xFFF59E0B),
    badgeBorder: Color(0xFFFCD34D),
  );

  static const slack = PlatformConfig(
    key: 'Slack',
    name: 'Slack',
    icon: Icons.tag,
    gradientStart: Color(0xFF611F69),
    gradientEnd: Color(0xFF7C3AED),
    tagColor: Color(0xFF7C3AED),
    badgeBackground: Color(0xFF611F69),
    badgeBorder: Color(0xFF9333EA),
  );

  static const telegram = PlatformConfig(
    key: 'Telegram',
    name: 'Telegram',
    icon: Icons.send,
    gradientStart: Color(0xFF0088CC),
    gradientEnd: Color(0xFF0096D6),
    tagColor: Color(0xFF0088CC),
    badgeBackground: Color(0xFF0088CC),
    badgeBorder: Color(0xFF00A8E8),
  );

  static const gitHub = PlatformConfig(
    key: 'GitHub',
    name: 'GitHub',
    icon: Icons.code,
    gradientStart: Color(0xFF1F2937),
    gradientEnd: Color(0xFF374151),
    tagColor: Color(0xFF1F2937),
    badgeBackground: Color(0xFF1F2937),
    badgeBorder: Color(0xFF4B5563),
  );

  static const webhook = PlatformConfig(
    key: 'Webhook',
    name: 'Webhook',
    icon: Icons.webhook_outlined,
    gradientStart: Color(0xFF0D9488),
    gradientEnd: Color(0xFF0F766E),
    tagColor: Color(0xFF0D9488),
    badgeBackground: Color(0xFF0D9488),
    badgeBorder: Color(0xFF2DD4BF),
  );

  /// 展示顺序。H5 的 `platformDistribution` 按 `PLATFORM_CONFIG` 的键顺序遍历，
  /// 再按数量倒序排列；这里保留同一份基准顺序。
  static const all = [feishu, webhook, discover, slack, telegram, gitHub];
}

/// 按平台标识取配置。对齐 H5 `normalizedPlatformType`：
/// **大小写不敏感的子串匹配**，未命中回退 `Discover`。
PlatformConfig platformConfigOf(Object? platformType) {
  final raw = '${platformType ?? ''}'.toLowerCase();
  if (raw == '1' || raw.contains('feishu') || raw.contains('飞书')) {
    return PlatformConfigs.feishu;
  }
  if (raw == '3' || raw.contains('webhook')) return PlatformConfigs.webhook;
  if (raw.contains('discover')) return PlatformConfigs.discover;
  if (raw.contains('slack')) return PlatformConfigs.slack;
  if (raw.contains('telegram')) return PlatformConfigs.telegram;
  if (raw.contains('github')) return PlatformConfigs.gitHub;
  // H5 回退到 Discover（不是 null）——界面上总要有可显示的标识。
  return PlatformConfigs.discover;
}
