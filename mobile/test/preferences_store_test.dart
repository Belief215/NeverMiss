import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/preferences_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 复刻已下线的 H5 `utils/preferences.js` 的边界契约。这些断言固定住
/// 「仅本机 / 按账号隔离 / 严格布尔」三条约束，是防止行为回归的护栏。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('账号隔离', () {
    test('无账号时读取返回默认值', () async {
      final prefs = await PreferencesStore.read('');
      expect(prefs, PreferencesStore.defaults);
    });

    test('无账号时写入失败，且不落共享 key', () async {
      final ok = await PreferencesStore.write('', {'expandThinkingWhileStreaming': false});
      expect(ok, isFalse);
      final sp = await SharedPreferences.getInstance();
      expect(sp.getKeys().where((k) => k.contains('preferences')), isEmpty);
    });

    test('A 账号的偏好不泄漏给 B 账号', () async {
      await PreferencesStore.write('1001', {'expandThinkingWhileStreaming': false});
      final b = await PreferencesStore.read('1002');
      expect(b['expandThinkingWhileStreaming'], isTrue, reason: 'B 应拿到默认值而非 A 的');
    });
  });

  group('严格布尔', () {
    test('非布尔值被忽略，回退默认', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        PreferencesStore.scopedKey('1001'),
        '{"expandThinkingWhileStreaming":"false","expandInsightReasoningByDefault":true}',
      );
      final prefs = await PreferencesStore.read('1001');
      // 字符串 "false" 不算有效值
      expect(prefs['expandThinkingWhileStreaming'], isTrue);
      expect(prefs['expandInsightReasoningByDefault'], isTrue);
    });

    test('损坏 JSON 不抛异常，回退默认', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(PreferencesStore.scopedKey('1001'), '{not json');
      expect(await PreferencesStore.read('1001'), PreferencesStore.defaults);
    });
  });

  group('字段独立与合并', () {
    test('一个字段损坏不影响另一个', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        PreferencesStore.scopedKey('1001'),
        '{"expandThinkingWhileStreaming":123,"expandInsightReasoningByDefault":true}',
      );
      final prefs = await PreferencesStore.read('1001');
      expect(prefs['expandThinkingWhileStreaming'], isTrue);
      expect(prefs['expandInsightReasoningByDefault'], isTrue);
    });

    test('改第二个开关不会丢掉第一个', () async {
      await PreferencesStore.write('1001', {'expandThinkingWhileStreaming': false});
      await PreferencesStore.write('1001', {'expandInsightReasoningByDefault': true});
      final prefs = await PreferencesStore.read('1001');
      expect(prefs['expandThinkingWhileStreaming'], isFalse, reason: '第一个不能被覆盖掉');
      expect(prefs['expandInsightReasoningByDefault'], isTrue);
    });
  });
}
