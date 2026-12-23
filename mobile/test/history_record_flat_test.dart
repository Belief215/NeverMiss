import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/history/history_record_card.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';

/// 历史记录条目必须是**扁平条目**，不是卡片。
///
/// H5 的 `HistoryRecord.vue` 里 `.record` 本是白底圆角卡片，但
/// `workspace.scss` 的 `.history-theme .record` **覆盖**了它：
/// ```
/// padding: 18px 0; border: 0; border-bottom: 1px solid divider;
/// border-radius: 0; background: transparent; box-shadow: none;
/// ```
/// 实际生效的是扁平样式。我最初只读了组件内样式，做成了卡片——
/// 这正是维护者指出的偏差。
///
/// 本测试断言**最终视觉**（无底色 / 无圆角 / 无阴影 / 只有下边框），
/// 而不是"组件存在"——后者无法发现这类偏差。
void main() {
  ExtractedItem record() => ExtractedItem.fromJson({
        'id': '1',
        'title': '提交项目计划书',
        'content': '需要在本周五前提交项目计划书给对接人。',
        'itemType': 'TASK',
        'statusDesc': '已处理',
        'groupName': '项目开发二群',
        'createdAt': '2026-07-12T21:37:00',
      });

  Future<BoxDecoration> pumpAndGetDecoration(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryRecordCard(record: record(), onTap: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(HistoryRecordCard),
            matching: find.byType(Container),
          )
          .first,
    );
    return container.decoration! as BoxDecoration;
  }

  testWidgets('无底色（透明，不是白卡片）', (tester) async {
    final decoration = await pumpAndGetDecoration(tester);
    expect(decoration.color, anyOf(isNull, Colors.transparent),
        reason: 'H5 覆盖后 background: transparent——有底色就是又变回卡片了');
  });

  testWidgets('无圆角', (tester) async {
    final decoration = await pumpAndGetDecoration(tester);
    expect(decoration.borderRadius, anyOf(isNull, BorderRadius.zero),
        reason: 'H5 覆盖后 border-radius: 0');
  });

  testWidgets('无阴影', (tester) async {
    final decoration = await pumpAndGetDecoration(tester);
    expect(decoration.boxShadow, anyOf(isNull, isEmpty),
        reason: 'H5 覆盖后 box-shadow: none');
  });

  testWidgets('只有下边框，且用 divider 色', (tester) async {
    final decoration = await pumpAndGetDecoration(tester);
    final border = decoration.border! as Border;
    expect(border.top.width, 0, reason: '上边框应为 0（H5 border: 0）');
    expect(border.left.width, 0);
    expect(border.right.width, 0);
    expect(border.bottom.width, greaterThan(0), reason: '只保留一条下分隔线');
    expect(border.bottom.color, NmTokens.divider);
  });

  testWidgets('内容仍完整渲染（扁平化不影响信息）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: HistoryRecordCard(record: record(), onTap: () {}))),
    );
    await tester.pumpAndSettle();

    expect(find.text('提交项目计划书'), findsOneWidget);
    expect(find.text('项目开发二群'), findsOneWidget);
    expect(find.text('任务'), findsOneWidget);
  });
}
