import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';

/// 平台配置。对应 H5 `constants/platformConfig.js`。
///
/// 这是群聊页的核心映射规则：群组卡、平台分布、徽章都依赖它。
void main() {
  group('平台归一化（H5 normalizedPlatformType）', () {
    test('六个已知平台都能识别', () {
      expect(platformConfigOf('Feishu').key, 'Feishu');
      expect(platformConfigOf('Webhook').key, 'Webhook');
      expect(platformConfigOf('Discover').key, 'Discover');
      expect(platformConfigOf('Slack').key, 'Slack');
      expect(platformConfigOf('Telegram').key, 'Telegram');
      expect(platformConfigOf('GitHub').key, 'GitHub');
    });

    test('大小写不敏感与数字平台码兼容', () {
      expect(platformConfigOf('feishu').key, 'Feishu');
      expect(platformConfigOf(1).key, 'Feishu');
      expect(platformConfigOf('webhook').key, 'Webhook');
      expect(platformConfigOf(3).key, 'Webhook');
      expect(platformConfigOf('SLACK').key, 'Slack');
      expect(platformConfigOf('gitHub').key, 'GitHub');
    });

    test('中文平台名可识别（后端返回的是「飞书」）', () {
      expect(platformConfigOf('飞书').key, 'Feishu');
    });

    test('子串匹配', () {
      expect(platformConfigOf('feishu_group').key, 'Feishu');
    });

    test('未命中回退 Discover（不是 null——界面总要有标识）', () {
      expect(platformConfigOf('whatevér').key, 'Discover');
      expect(platformConfigOf(null).key, 'Discover');
      expect(platformConfigOf('').key, 'Discover');
    });
  });

  group('平台配置值（对齐 H5 PLATFORM_CONFIG）', () {
    test('飞书为蓝色系渐变', () {
      final c = platformConfigOf('Feishu');
      expect(c.name, '飞书');
      expect(c.gradientStart, const Color(0xFF1890FF));
      expect(c.gradientEnd, const Color(0xFF096DD9));
    });

    test('Slack 为紫色系', () {
      final c = platformConfigOf('Slack');
      expect(c.gradientStart, const Color(0xFF611F69));
      expect(c.tagColor, const Color(0xFF7C3AED));
    });

    test('GitHub 为深灰系', () {
      final c = platformConfigOf('GitHub');
      expect(c.tagColor, const Color(0xFF1F2937));
    });

    test('六个平台的颜色互不相同（同页要能区分）', () {
      final colors = PlatformConfigs.all.map((c) => c.tagColor).toSet();
      expect(colors.length, 6);
    });

    test('渐变都是两段', () {
      for (final c in PlatformConfigs.all) {
        expect(c.gradient, hasLength(2));
        expect(c.gradient.first, isNot(c.gradient.last));
      }
    });
  });
}
