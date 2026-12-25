import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';

/// 首页展示层派生规则。这些计算对应 H5 `DailyBriefing.vue` 里的同名函数，
/// 属于有业务含义的规则（优先级分档、相对时间、平台标识），
/// 因此单独测试而不是埋在 build 里。
void main() {
  group('优先级分档（H5 getPriorityLevel）', () {
    test('P0 / P1 都是 high', () {
      expect(priorityLevelOf('P0'), NmPriorityLevel.high);
      expect(priorityLevelOf('P1'), NmPriorityLevel.high);
    });

    test('P2 是 medium', () {
      expect(priorityLevelOf('P2'), NmPriorityLevel.medium);
    });

    test('其余与空值都是 low', () {
      expect(priorityLevelOf('P3'), NmPriorityLevel.low);
      expect(priorityLevelOf(''), NmPriorityLevel.low);
    });

    test('全部完成时降为 muted（哪怕含 P0）', () {
      expect(priorityLevelOf('P0', allDone: true), NmPriorityLevel.muted);
      expect(priorityLevelOf('P1', allDone: true), NmPriorityLevel.muted);
    });
  });

  group('相对时间（H5 getRelativeUploadTime）', () {
    final now = DateTime(2026, 9, 25, 12, 0);

    String f(String s) => relativeUploadTime(s, now: now);

    test('小于 1 分钟 → 刚刚', () {
      expect(f('2026-09-25 11:59:40'), '刚刚');
    });

    test('小于 60 分钟 → N分钟前', () {
      expect(f('2026-09-25 11:30:00'), '30分钟前');
    });

    test('小于 24 小时 → N小时前', () {
      expect(f('2026-09-25 06:00:00'), '6小时前');
    });

    test('恰好 1 天 → 昨天', () {
      expect(f('2026-09-24 12:00:00'), '昨天');
    });

    test('小于 7 天 → N天前', () {
      expect(f('2026-09-22 12:00:00'), '3天前');
    });

    test('7 天及以上 → M-D', () {
      expect(f('2026-09-01 12:00:00'), '9-1');
    });

    test('空串返回空串', () {
      expect(relativeUploadTime('', now: now), '');
    });

    test('时间在未来时返回原串（不猜）', () {
      expect(f('2026-09-26 12:00:00'), '2026-09-26 12:00:00');
    });

    test('无法解析时返回原串', () {
      expect(f('不是时间'), '不是时间');
    });

    test('支持 T 分隔与空格分隔两种格式', () {
      expect(f('2026-09-25T06:00:00'), '6小时前');
      expect(f('2026-09-25 06:00:00'), '6小时前');
    });
  });

  group('平台标识（H5 getPlatformVisual）', () {
    test('1 / 飞书 → 飞', () {
      expect(platformVisualOf(1).label, '飞');
      expect(platformVisualOf('feishu').label, '飞');
      expect(platformVisualOf('飞书').label, '飞');
    });

    test('2 / 企微 → 企', () {
      expect(platformVisualOf(2).label, '企');
      expect(platformVisualOf('wechat').label, '企');
      expect(platformVisualOf('企微').label, '企');
    });

    test('3 / Webhook → W', () {
      expect(platformVisualOf(3).label, 'W');
      expect(platformVisualOf('Webhook').label, 'W');
      expect(platformVisualOf('webhook').label, 'W');
    });

    test('未知 → 群', () {
      expect(platformVisualOf(null).label, '群');
      expect(platformVisualOf('').label, '群');
      expect(platformVisualOf('slack').label, '群');
    });
  });
}
