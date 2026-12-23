import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';

/// 历史页展示规则。对应 H5 `SummaryHistory/presentation.ts` 与 `formatDayLabel`。
void main() {
  group('类型元信息（H5 typeMeta）', () {
    test('四种已知类型的标签与配色', () {
      expect(InsightTypeMeta.of('TASK').label, '任务');
      expect(InsightTypeMeta.of('TASK').color, NmTokens.blue600);

      expect(InsightTypeMeta.of('FILE').label, '文件');
      expect(InsightTypeMeta.of('FILE').color, NmTokens.purple600);

      expect(InsightTypeMeta.of('SCHEDULE').label, '日程');
      expect(InsightTypeMeta.of('SCHEDULE').color, NmTokens.green600);

      expect(InsightTypeMeta.of('INSIGHT').label, '洞察');
      expect(InsightTypeMeta.of('INSIGHT').color, NmTokens.indigo600);
    });

    test('未知类型回退为「记录」+ 中性灰', () {
      expect(InsightTypeMeta.of(null).label, '记录');
      expect(InsightTypeMeta.of('').label, '记录');
      expect(InsightTypeMeta.of('WHATEVER').label, '记录');
      expect(InsightTypeMeta.of('WHATEVER').color, NmTokens.gray500);
    });

    test('大小写不敏感', () {
      expect(InsightTypeMeta.of('task').label, '任务');
      expect(InsightTypeMeta.of('File').label, '文件');
    });

    test('四种类型的配色互不相同（同页要区分类别）', () {
      final colors = ['TASK', 'FILE', 'SCHEDULE', 'INSIGHT']
          .map((t) => InsightTypeMeta.of(t).color)
          .toSet();
      expect(colors.length, 4, reason: '四种类型必须撞不了色');
    });
  });

  group('优先级文案（H5 priorityLabel）', () {
    test('三档枚举转中文', () {
      expect(priorityLabelOf('HIGH'), '高优先级');
      expect(priorityLabelOf('MEDIUM'), '中优先级');
      expect(priorityLabelOf('LOW'), '低优先级');
    });

    test('未知值原样返回（不臆造文案）', () {
      expect(priorityLabelOf('P0'), 'P0');
      expect(priorityLabelOf(''), '');
    });
  });

  group('时间格式化（H5 formatTime）', () {
    test('输出 YYYY-MM-DD HH:mm', () {
      expect(formatHistoryTime(DateTime(2026, 9, 26, 14, 5)), '2026-09-26 14:05');
    });

    test('月日时分补零', () {
      expect(formatHistoryTime(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
    });

    test('null 返回空串（不伪造时间）', () {
      expect(formatHistoryTime(null), '');
    });
  });
}
