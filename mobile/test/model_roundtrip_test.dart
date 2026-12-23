import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';

/// 缓存往返一致性：`toJson` → `fromJson` 必须还原出等价的模型。
///
/// 这是缓存正确性的前提——若字段名或类型对不上，缓存读回会**静默丢数据**
/// （字段变成默认值），界面上表现为"数据莫名其妙少了/变 0"，
/// 而这种问题很难从现象反推原因。
void main() {
  group('ExtractedItem', () {
    test('全字段往返一致', () {
      final original = ExtractedItem(
        id: 123,
        title: '提交项目计划书',
        content: '需要在本周五前提交。',
        itemType: 'TASK',
        priority: 'P1',
        status: 1,
        statusDesc: '已处理',
        groupName: '项目开发二群',
        dueTime: DateTime(2026, 7, 13, 23, 59),
        createdAt: DateTime(2026, 7, 12, 21, 37),
        done: true,
        urgent: false,
        expired: false,
        importancePercentage: 88,
        aiReasoning: '因为提到了截止时间。',
        fileCount: 2,
        msgCount: 5,
        platformType: '飞书',
        owners: const ['张三', '李四'],
        tag: '紧急,交付',
        taskCreationTime: DateTime(2026, 7, 12, 20, 0),
        updatedAt: DateTime(2026, 7, 12, 22, 0),
      );

      final restored = ExtractedItem.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.title, original.title);
      expect(restored.content, original.content);
      expect(restored.itemType, original.itemType);
      expect(restored.priority, original.priority);
      expect(restored.status, original.status);
      expect(restored.statusDesc, original.statusDesc);
      expect(restored.groupName, original.groupName);
      expect(restored.dueTime, original.dueTime);
      expect(restored.createdAt, original.createdAt);
      expect(restored.done, original.done);
      expect(restored.urgent, original.urgent);
      expect(restored.expired, original.expired);
      expect(restored.importancePercentage, original.importancePercentage);
      expect(restored.aiReasoning, original.aiReasoning);
      expect(restored.fileCount, original.fileCount);
      expect(restored.msgCount, original.msgCount);
      expect(restored.platformType, original.platformType);
      expect(restored.owners, original.owners);
      expect(restored.tag, original.tag);
      expect(restored.taskCreationTime, original.taskCreationTime);
      expect(restored.updatedAt, original.updatedAt);
    });

    test('null 字段往返后仍为 null（不被写成默认值）', () {
      final original = ExtractedItem(
        id: null,
        title: 't',
        content: '',
        itemType: 'FILE',
        priority: '',
        status: null,
        statusDesc: '',
        groupName: '',
        dueTime: null,
        createdAt: null,
        done: false,
        urgent: false,
        expired: false,
        importancePercentage: null,
        aiReasoning: '',
        fileCount: null,
        msgCount: null,
        platformType: '',
        owners: const [],
        tag: '',
        taskCreationTime: null,
        updatedAt: null,
      );
      final restored = ExtractedItem.fromJson(original.toJson());
      expect(restored.id, isNull);
      expect(restored.status, isNull);
      expect(restored.dueTime, isNull);
      expect(restored.createdAt, isNull);
      expect(restored.importancePercentage, isNull);
      expect(restored.fileCount, isNull);
      expect(restored.msgCount, isNull);
      expect(restored.taskCreationTime, isNull);
      expect(restored.updatedAt, isNull);
    });
  });

  group('统计模型', () {
    test('InsightStats 往返一致', () {
      const s = InsightStats(insights: 8, highPriority: 3, analyzed: 25);
      final r = InsightStats.tryParse(s.toJson());
      expect(r, isNotNull);
      expect(r!.insights, 8);
      expect(r.highPriority, 3);
      expect(r.analyzed, 25);
    });

    test('HistoryStats 往返一致', () {
      const s = HistoryStats(
        recordCount: 8,
        fileCount: 5,
        groupCount: 1,
        messageCount: 17,
      );
      final r = HistoryStats.tryParse(s.toJson());
      expect(r, isNotNull);
      expect(r!.recordCount, 8);
      expect(r.fileCount, 5);
      expect(r.groupCount, 1);
      expect(r.messageCount, 17);
    });
  });
}
