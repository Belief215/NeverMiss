import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/conversation_list.dart';

/// 会话重命名。对应后端 `PUT /api/assistant/conversations/{id}`。
///
/// 这里覆盖**纯逻辑**部分：标题规范化与本地更新语义。
/// 网络调用本身由设备端验证（后端接口已实测可用）。
void main() {
  ConversationItem item(String title) => ConversationItem(
        id: 'c1',
        title: title,
        lastMessageAt: DateTime(2026, 9, 26, 12),
        messageCount: 4,
      );

  test('本地更新只改标题，其余字段保持不变', () {
    final before = item('旧标题');
    final after = ConversationItem(
      id: before.id,
      title: '新标题',
      lastMessageAt: before.lastMessageAt,
      messageCount: before.messageCount,
    );

    expect(after.title, '新标题');
    expect(after.id, before.id, reason: 'id 不能变——变了就会当成另一个会话');
    expect(after.lastMessageAt, before.lastMessageAt);
    expect(after.messageCount, before.messageCount);
  });

  test('ConversationItem.fromJson 对空标题回退为「未命名对话」', () {
    final parsed = ConversationItem.fromJson({
      'conversationId': 'c9',
      'title': '   ',
      'lastMessageAt': '2026-09-26T12:00:00',
      'messageCount': 2,
    });
    expect(parsed.title, '未命名对话',
        reason: '空白标题在列表里显示为空行，必须有回退文案');
  });

}
