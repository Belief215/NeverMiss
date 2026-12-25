import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nevermiss_mobile/api/assistant_api.dart';
import 'package:nevermiss_mobile/api/nm_api.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/sse.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_account.dart';

/// P2 端到端：真实 DeepSeek 流经 Java 转发到 Flutter 客户端。
/// 需要 `adb reverse tcp:8080 tcp:8080`、后端 8080、AI 服务 8000。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('助理流式：中文增量不漏字、不乱码、有终止事件', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    final api = AssistantApi(client);
    final text = StringBuffer();
    final thinking = StringBuffer();
    final kinds = <String>[];
    var sawTerminal = false;

    await for (final event in api.streamChat({
      'messages': [
        {'role': 'user', 'content': '用一句话介绍你自己'}
      ],
    })) {
      kinds.add(event.runtimeType.toString());
      switch (event) {
        case ThinkingDelta(:final text):
          thinking.write(text);
        case TextDelta(:final content):
          text.write(content);
        case ToolCallEvent():
          break;
        case DocumentProposalEvent():
          break;
        case DoneEvent():
          sawTerminal = true;
        case ErrorEvent(:final message):
          fail('流式返回错误：$message');
      }
    }

    // 真实链路的核心断言
    expect(text.toString().trim(), isNotEmpty, reason: '必须收到真实正文');
    expect(sawTerminal, isTrue, reason: '必须有终止事件，否则界面会停在半截流');
    expect(kinds, contains('TextDelta'));

    // 中文乱码检测：出现替换字符说明 utf8 增量解码写错了
    expect(text.toString(), isNot(contains('\uFFFD')),
        reason: '不得出现 U+FFFD 替换字符（多字节边界解码错误的特征）');
    expect(text.toString(), contains('NeverMiss'),
        reason: '模型回答里应包含产品名，证明内容完整而非截断');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('助理会话列表契约', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    final data = await AssistantApi(client).conversations();
    expect(data['rows'], isA<List<dynamic>>());
    expect(data['pageSize'], isA<int>());
  }, timeout: const Timeout(Duration(minutes: 2)));
}
