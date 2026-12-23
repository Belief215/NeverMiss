import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/preferences_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 偏好的同步读取（`peek`）与预热。
///
/// 背景（维护者反馈的 bug）：设置页开关**每次进入都会播放一次动画**。
/// 根因是首帧只能拿到 `defaults`，异步 `read()` 返回真实值后 `setState`，
/// 开关的值与首帧不同 → `Switch` 播放滑动动画；页面每次重建就重播一次。
///
/// 修法是给偏好加**同步内存缓存**，让首帧就是真实值——而不是禁用开关动画
/// （那会让用户手动切换时也失去反馈）。
void main() {
  const account = 'acc-1';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PreferencesStore.clearMemory();
  });

  test('未预热时 peek 返回 null（表示"还不知道"，不是默认值）', () {
    expect(PreferencesStore.peek(account), isNull,
        reason: 'null 与默认值是两种语义，调用方需要能区分');
  });

  test('预热后 peek 同步返回真实值', () async {
    SharedPreferences.setMockInitialValues({
      '${PreferencesStore.keyPrefix}$account':
          '{"expandThinkingWhileStreaming":false,"expandInsightReasoningByDefault":true}',
    });
    await PreferencesStore.warmUp(account);

    final peeked = PreferencesStore.peek(account);
    expect(peeked, isNotNull);
    expect(peeked!['expandThinkingWhileStreaming'], isFalse,
        reason: '首帧必须拿到真实值 false，而不是默认的 true');
    expect(peeked['expandInsightReasoningByDefault'], isTrue);
  });

  test('无账号时 peek 返回 null（不落到共享 key）', () {
    expect(PreferencesStore.peek(null), isNull);
    expect(PreferencesStore.peek(''), isNull);
  });

  test('write 后 peek 立即反映新值（无需再次读盘）', () async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesStore.warmUp(account);
    await PreferencesStore.write(account, {'expandThinkingWhileStreaming': false});

    expect(PreferencesStore.peek(account)!['expandThinkingWhileStreaming'], isFalse,
        reason: '写入后同步缓存必须同步更新，否则切换页面会读到旧值');
  });

  test('跨账号隔离：peek 不会读到别的账号的值', () async {
    SharedPreferences.setMockInitialValues({
      '${PreferencesStore.keyPrefix}acc-A': '{"expandThinkingWhileStreaming":false}',
    });
    await PreferencesStore.warmUp('acc-A');
    expect(PreferencesStore.peek('acc-A')!['expandThinkingWhileStreaming'], isFalse);

    // acc-B 未预热 → null，而不是 A 的值
    expect(PreferencesStore.peek('acc-B'), isNull,
        reason: '不得把 A 的偏好当成 B 的——那属于跨账号数据泄漏');
  });

  test('clearMemory 后 peek 回到 null（退出登录用）', () async {
    await PreferencesStore.warmUp(account);
    expect(PreferencesStore.peek(account), isNotNull);
    PreferencesStore.clearMemory();
    expect(PreferencesStore.peek(account), isNull);
  });

  test('peek 返回的是副本，调用方改动不影响内存缓存', () async {
    await PreferencesStore.warmUp(account);
    final first = PreferencesStore.peek(account)!;
    first['expandThinkingWhileStreaming'] = false;
    expect(PreferencesStore.peek(account)!['expandThinkingWhileStreaming'], isTrue,
        reason: 'peek 必须返回副本，否则调用方会意外改坏缓存');
  });
}
