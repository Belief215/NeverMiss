import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/chat_models.dart';

/// 助理消息模型与回合分组。对应 `AssistantHub.vue` 与
/// `ChatMessageList.vue` 的 `turns` computed。
void main() {
  UserMessage user(String id, String content) =>
      UserMessage(id: id, content: content);
  AssistantTextMessage text(String id, String content, {bool streaming = false}) =>
      AssistantTextMessage(
        id: id,
        content: content,
        status: streaming ? ChatStatus.streaming : ChatStatus.done,
        streaming: streaming,
      );
  ThinkingMessage thinking(String id, String t) => ThinkingMessage(
        id: id,
        thinkingText: t,
        status: ChatStatus.done,
      );
  ToolCallMessage tool(String id, String label) => ToolCallMessage(
        id: id,
        toolName: 'query',
        label: label,
        toolStatus: ToolStatus.success,
        status: ChatStatus.done,
      );

  group('回合分组（H5 turns）', () {
    test('用户消息独立成回合', () {
      final turns = groupIntoTurns([user('u1', '你好')]);
      expect(turns, hasLength(1));
      expect(turns.first.role, ChatRole.user);
      expect(turns.first.user?.content, '你好');
    });

    test('思考 + 工具 + 正文合并为同一个助理回合', () {
      final turns = groupIntoTurns([
        user('u1', '问'),
        thinking('t1', '思考中'),
        tool('c1', '查询文件'),
        text('a1', '回答'),
      ]);
      expect(turns, hasLength(2), reason: '一个用户回合 + 一个助理回合');
      final ai = turns[1];
      expect(ai.role, ChatRole.ai);
      expect(ai.thinking?.thinkingText, '思考中');
      expect(ai.tools, hasLength(1));
      expect(ai.text?.content, '回答');
    });

    test('多个工具调用都归入同一回合', () {
      final turns = groupIntoTurns([
        user('u1', '问'),
        tool('c1', '查询文件'),
        tool('c2', '查询任务'),
        text('a1', '回答'),
      ]);
      expect(turns[1].tools, hasLength(2));
    });

    test('同一回合内出现第二个思考块时开新回合（H5 的边界条件）', () {
      final turns = groupIntoTurns([
        user('u1', '问'),
        thinking('t1', '第一段思考'),
        thinking('t2', '第二段思考'),
      ]);
      expect(turns, hasLength(3), reason: '第二个思考块必须另起回合');
      expect(turns[1].thinking?.thinkingText, '第一段思考');
      expect(turns[2].thinking?.thinkingText, '第二段思考');
    });

    test('同一回合内出现第二个正文块时开新回合', () {
      final turns = groupIntoTurns([
        user('u1', '问'),
        text('a1', '第一段回答'),
        text('a2', '第二段回答'),
      ]);
      expect(turns, hasLength(3));
      expect(turns[1].text?.content, '第一段回答');
      expect(turns[2].text?.content, '第二段回答');
    });

    test('错误消息归入所在回合', () {
      final turns = groupIntoTurns([
        user('u1', '问'),
        const ErrorMessage(id: 'e1', errorText: '出错了'),
      ]);
      expect(turns[1].error?.errorText, '出错了');
    });

    test('连续两次提问各成独立回合', () {
      final turns = groupIntoTurns([
        user('u1', '问一'),
        text('a1', '答一'),
        user('u2', '问二'),
        text('a2', '答二'),
      ]);
      expect(turns, hasLength(4));
      expect(turns.map((t) => t.role).toList(), [
        ChatRole.user,
        ChatRole.ai,
        ChatRole.user,
        ChatRole.ai,
      ]);
    });

    test('空列表返回空回合', () {
      expect(groupIntoTurns(const []), isEmpty);
    });

    test('助理消息开头（无用户消息）也能成回合', () {
      final turns = groupIntoTurns([text('a1', '主动问候')]);
      expect(turns, hasLength(1));
      expect(turns.first.role, ChatRole.ai);
    });
  });

  group('会话时间分组（H5 groupLabelFor）', () {
    final now = DateTime(2026, 9, 26, 12, 0);

    test('五档分组齐全：今天/昨天/上周/过去30天/更早', () {
      // 回归：此前只实现了 3 档，7–30 天内的会话被错误地归入「更早」。
      expect(conversationGroupLabel(DateTime(2026, 9, 26, 9), now: now), '今天');
      expect(conversationGroupLabel(DateTime(2026, 9, 25, 23), now: now), '昨天');
      expect(conversationGroupLabel(DateTime(2026, 9, 22), now: now), '上周');
      expect(conversationGroupLabel(DateTime(2026, 9, 10), now: now), '过去 30 天');
      expect(conversationGroupLabel(DateTime(2026, 7, 1), now: now), '更早');
    });

    test('边界：恰好 7 天算上周，恰好 8 天算过去 30 天', () {
      expect(conversationGroupLabel(DateTime(2026, 9, 19), now: now), '上周');
      expect(conversationGroupLabel(DateTime(2026, 9, 18), now: now), '过去 30 天');
    });

    test('边界：恰好 30 天仍算过去 30 天，31 天算更早', () {
      expect(conversationGroupLabel(DateTime(2026, 8, 27), now: now), '过去 30 天');
      expect(conversationGroupLabel(DateTime(2026, 8, 26), now: now), '更早');
    });

    test('null 归入「更早」（不假装是今天）', () {
      expect(conversationGroupLabel(null, now: now), '更早');
    });

    test('展示顺序固定为 H5 的五项', () {
      expect(kConversationGroupOrder, ['今天', '昨天', '上周', '过去 30 天', '更早']);
    });
  });

  group('相对时间（H5 timeAgo）', () {
    final now = DateTime(2026, 9, 26, 12, 0);

    test('小于 1 分钟 → 刚刚', () {
      expect(conversationTimeAgo(DateTime(2026, 9, 26, 11, 59, 40), now: now), '刚刚');
    });

    test('小于 60 分钟 → N分钟前（H5 不带空格）', () {
      expect(conversationTimeAgo(DateTime(2026, 9, 26, 11, 30), now: now), '30分钟前');
    });

    test('小于 24 小时 → N小时前', () {
      expect(conversationTimeAgo(DateTime(2026, 9, 26, 6), now: now), '6小时前');
    });

    test('恰好 1 天 → 昨天（H5 的特例）', () {
      expect(conversationTimeAgo(DateTime(2026, 9, 25, 12), now: now), '昨天');
    });

    test('2–29 天 → N天前', () {
      expect(conversationTimeAgo(DateTime(2026, 9, 23, 12), now: now), '3天前');
    });

    test('30 天及以上 → M月 D（H5 的格式，月日间有空格）', () {
      expect(conversationTimeAgo(DateTime(2026, 8, 1), now: now), '8月 1');
    });

    test('时间为空返回空串', () {
      expect(conversationTimeAgo(null, now: now), '');
    });
  });

  group('思考链展示态（H5 collapsed / userToggled）', () {
    test('用户手动操作后，自动折叠不应覆盖', () {
      // H5 collapseThinking：只有 userToggled 为 false 才自动折叠。
      const t = ThinkingMessage(
        id: 't1',
        thinkingText: 'x',
        status: ChatStatus.streaming,
        collapsed: false,
        userToggled: true,
      );
      expect(t.userToggled, isTrue);
      expect(t.collapsed, isFalse);
    });

    test('copyWithThinking 保持 id 不变', () {
      const t = ThinkingMessage(
        id: 't1',
        thinkingText: 'x',
        status: ChatStatus.streaming,
      );
      final updated = t.copyWithThinking(thinkingText: 'xy', status: ChatStatus.done);
      expect(updated.id, 't1');
      expect(updated.thinkingText, 'xy');
    });
  });
}
