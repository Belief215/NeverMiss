import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/chat_models.dart';

/// 回归：**新建会话必须先生成会话 ID**。
///
/// 真实缺陷（维护者发现）：手机上新建会话、聊完之后历史列表里看不到它；
/// 但用 H5 创建的会话，手机和 H5 都能看到。
///
/// 根因：后端 `recordExchange` 依据请求里的 `conversationId` 建立会话记录。
/// App 之前是 `if (_conversationId != null) 'conversationId': ...`，而新建会话时
/// 它正是 null，于是**从不发送 conversationId**，后端无从建档。
/// H5 在新建时就生成 `session-${Date.now()}` 并始终随请求下发。
///
/// 这类缺陷无法靠"聊天界面是否正确"发现——聊天完全正常，只是没落库。
void main() {
  group('会话 ID 生成', () {
    test('格式与 H5 一致：session-<毫秒时间戳>', () {
      final at = DateTime.fromMillisecondsSinceEpoch(1790393817000);
      expect(newConversationId(now: at), 'session-1790393817000',
          reason: '两端格式必须一致，否则同一会话会被当成两个');
    });

    test('不含空格或特殊字符（可直接用作路径参数）', () {
      final id = newConversationId();
      expect(id, matches(RegExp(r'^session-\d+$')));
    });

    test('不同时刻产生不同的 ID', () {
      final a = newConversationId(now: DateTime.fromMillisecondsSinceEpoch(1000));
      final b = newConversationId(now: DateTime.fromMillisecondsSinceEpoch(2000));
      expect(a, isNot(b));
    });

    test('ID 非空且长度合理', () {
      final id = newConversationId();
      expect(id.isNotEmpty, isTrue);
      expect(id.length, greaterThan('session-'.length));
    });
  });
}
