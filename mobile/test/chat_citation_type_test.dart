import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/chat_models.dart';
import 'package:nevermiss_mobile/features/assistant/chat_turn_view.dart';

/// 回归（维护者反馈「相关来源全都视作文件，完全不分洞察和任务」）：
///
/// Python 侧的 `_collect_citations` 一直会给出 `type`（`task` / `file` /
/// `insight`），但渲染层只读 `title`，图标写死 `Icons.description_outlined`、
/// 兜底文案写死「来源」。于是洞察、任务、文件在来源列表里长得完全一样，
/// 用户无法分辨来源性质。
///
/// 断言必须落在**渲染出的图标与徽标**上：只断言"来源列表存在"无法发现这个问题。
void main() {
  ChatTurn turnWithCitations(List<Map<String, dynamic>> citations) {
    final text = AssistantTextMessage(
      id: 'ai',
      content: '回答',
      status: ChatStatus.done,
      citations: citations,
    );
    return ChatTurn(key: 't1', role: ChatRole.ai, text: text);
  }

  Future<void> pump(WidgetTester tester, ChatTurn turn) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChatTurnView(turn: turn),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('来源类型区分', () {
    testWidgets('任务来源显示任务徽标与文件类图标', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'task', 'id': '1', 'title': '接口联调'},
      ]));

      expect(find.text('任务'), findsOneWidget);
      expect(find.byIcon(Icons.insert_drive_file_outlined), findsWidgets);
    });

    testWidgets('洞察来源显示洞察徽标与趋势图标', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'insight', 'id': '2', 'title': '交付风险上升'},
      ]));

      expect(find.text('洞察'), findsOneWidget);
      expect(find.byIcon(Icons.trending_up), findsWidgets);
    });

    testWidgets('文件来源显示文件徽标与回形针图标', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'file', 'id': '3', 'title': '周报.docx'},
      ]));

      expect(find.text('文件'), findsOneWidget);
      expect(find.byIcon(Icons.attach_file), findsWidgets);
    });

    testWidgets('三种来源混排时各自类型可辨', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'task', 'id': '1', 'title': '任务甲'},
        {'type': 'insight', 'id': '2', 'title': '洞察乙'},
        {'type': 'file', 'id': '3', 'title': '文件丙'},
      ]));

      expect(find.text('任务'), findsOneWidget);
      expect(find.text('洞察'), findsOneWidget);
      expect(find.text('文件'), findsOneWidget);
    });

    testWidgets('未知类型不编造徽标，但仍显示标题', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'unknown_kind', 'id': '9', 'title': '神秘条目'},
      ]));

      expect(find.text('神秘条目'), findsOneWidget);
      // 不得为无法识别的来源硬套一个类别。
      expect(find.text('任务'), findsNothing);
      expect(find.text('洞察'), findsNothing);
      expect(find.text('文件'), findsNothing);
      // 也不得退回写死文案「来源」。
      expect(find.text('来源'), findsNothing);
    });

    testWidgets('类型大小写不敏感', (tester) async {
      await pump(tester, turnWithCitations([
        {'type': 'TASK', 'id': '1', 'title': '大写类型'},
      ]));

      expect(find.text('任务'), findsOneWidget);
    });
  });
}
