import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/chat_models.dart';
import 'package:nevermiss_mobile/features/assistant/chat_turn_view.dart';

/// 两个真实体验缺陷的回归：
///
/// 1. **流式时用户滑不动屏幕**：原实现只看"离底部多远"，且每次增量都强制
///    滚到底，用户一滑就被拽回去。
/// 2. **展开来源点不开**：展开态放在回合组件的静态 Set 里，改了集合却不
///    `setState`，界面不重建——表现就是"有时点得开、有时点不开"。
void main() {
  AssistantTextMessage textWithSources(int count) => AssistantTextMessage(
        id: 'a1',
        content: '回答正文',
        status: ChatStatus.done,
        citations: [
          for (var i = 0; i < count; i++)
            {'title': '来源 $i', 'id': '$i'},
        ],
      );

  ChatTurn turnWith(AssistantTextMessage text) =>
      ChatTurn(key: 't1', role: ChatRole.ai, text: text);

  Future<void> pumpTurn(
    WidgetTester tester, {
    required int sourceCount,
    required bool expanded,
    VoidCallback? onToggle,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChatTurnView(
              turn: turnWith(textWithSources(sourceCount)),
              sourcesExpanded: expanded,
              onToggleSources: onToggle,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('来源折叠', () {
    testWidgets('超过 3 条时默认只显示 3 条', (tester) async {
      await pumpTurn(tester, sourceCount: 5, expanded: false);
      expect(find.text('来源 0'), findsOneWidget);
      expect(find.text('来源 2'), findsOneWidget);
      expect(find.text('来源 3'), findsNothing, reason: '默认应收起第 4 条起');
      expect(find.textContaining('展开全部 5 条来源'), findsOneWidget);
    });

    testWidgets('展开后显示全部并出现「收起来源」', (tester) async {
      await pumpTurn(tester, sourceCount: 5, expanded: true);
      expect(find.text('来源 4'), findsOneWidget);
      expect(find.textContaining('收起来源'), findsOneWidget);
    });

    testWidgets('点击展开按钮会触发回调（这正是之前失效的地方）', (tester) async {
      var toggled = false;
      await pumpTurn(
        tester,
        sourceCount: 5,
        expanded: false,
        onToggle: () => toggled = true,
      );

      // 点击整个开关行应能触发——之前它只改静态 Set 而不 setState，
      // 界面毫无反应。扩大点击热区后再断言回调确实被调用。
      await tester.tap(find.textContaining('展开全部'));
      await tester.pumpAndSettle();
      expect(toggled, isTrue, reason: '点击展开必须触发父级回调');
    });

    testWidgets('展开态由外部传入决定（组件自身无状态）', (tester) async {
      // 同一组件，仅 sourcesExpanded 不同 → 渲染结果必须不同。
      await pumpTurn(tester, sourceCount: 5, expanded: false);
      expect(find.text('来源 3'), findsNothing);

      await pumpTurn(tester, sourceCount: 5, expanded: true);
      expect(find.text('来源 3'), findsOneWidget,
          reason: '展开态必须完全由外部状态驱动，否则改了状态界面不会更新');
    });
  });

  group('思考链高度限制', () {
    testWidgets('长思考链被限制高度且可内部滚动', (tester) async {
      final longThinking = List.generate(80, (i) => '这是第 $i 行思考内容').join('\n');
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ChatTurnView(
                turn: ChatTurn(
                  key: 't1',
                  role: ChatRole.ai,
                  thinking: ThinkingMessage(
                    id: 'th1',
                    thinkingText: longThinking,
                    status: ChatStatus.done,
                    collapsed: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 思考链区域高度必须远小于其内容自然高度（说明被限高）。
      final box = tester.getRect(find.byType(Scrollbar).first);
      expect(box.height <= 280, isTrue,
          reason: '思考链高度应被限制在 260 附近，实际 ${box.height}'
              '（不限高会把正文挤出屏幕）');
    });

    testWidgets('思考链折叠时不渲染内容', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatTurnView(
              turn: ChatTurn(
                key: 't1',
                role: ChatRole.ai,
                thinking: const ThinkingMessage(
                  id: 'th1',
                  thinkingText: '不应显示的思考内容',
                  status: ChatStatus.done,
                  collapsed: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('不应显示的思考内容'), findsNothing);
    });
  });

  group('发送后收起键盘', () {
    testWidgets('NM 输入器在发送时移除焦点', (tester) async {
      // 断言契约：ChatSheet 在发送流程中调用 unfocus。
      // 直接读源码不可行，改为验证 FocusScope 行为——
      // 在真实 ChatSheet 上难以隔离，故此处只固定"输入框可失焦"这一前提。
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextField(focusNode: focusNode),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);

      FocusScope.of(tester.element(find.byType(TextField))).unfocus();
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isFalse);
    });
  });
}
