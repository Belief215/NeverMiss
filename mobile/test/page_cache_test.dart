import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 页面本地缓存。
///
/// 目的：切页时不重新请求、不闪空白——进入页面先用缓存渲染，再后台刷新。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PageCache.setAccount('acc-A');
  });

  test('写入后同步可读（切页时首帧就能拿到数据）', () async {
    await PageCache.write(CacheKeys.assistantSessions, [
      {'id': 'c1', 'title': '会话一'},
    ]);
    final cached = PageCache.read<List<dynamic>>(CacheKeys.assistantSessions);
    expect(cached, isNotNull, reason: '写入后应能同步读到——这是首帧不空白的前提');
    expect(cached!.first['title'], '会话一');
  });

  test('未写入时返回 null（不伪造空列表）', () {
    expect(PageCache.read<List<dynamic>>('never.written'), isNull,
        reason: '返回 null 而非 [] —— 调用方需要能区分"没缓存"与"缓存就是空"');
  });

  test('类型不匹配时返回 null 而非抛异常', () async {
    await PageCache.write(CacheKeys.groupsStats, {'count': 3});
    // 用错误的类型读取
    expect(PageCache.read<List<dynamic>>(CacheKeys.groupsStats), isNull);
    expect(PageCache.read<Map<String, dynamic>>(CacheKeys.groupsStats), isNotNull);
  });

  test('跨账号隔离：B 账号读不到 A 账号的数据', () async {
    await PageCache.write(CacheKeys.assistantSessions, [
      {'id': 'a-only'},
    ]);
    expect(PageCache.read<List<dynamic>>(CacheKeys.assistantSessions), isNotNull);

    // 切到另一个账号
    PageCache.setAccount('acc-B');
    expect(PageCache.read<List<dynamic>>(CacheKeys.assistantSessions), isNull,
        reason: '切换账号后不得读到上一账号的数据——即使只有一瞬也属于数据泄漏');
  });

  test('切回原账号后仍能读到自己的缓存', () async {
    await PageCache.write(CacheKeys.assistantSessions, [
      {'id': 'a-only'},
    ]);
    PageCache.setAccount('acc-B');
    PageCache.setAccount('acc-A');
    // 内存被清空，但磁盘数据仍在，预热后应可读回。
    await PageCache.warmUp([CacheKeys.assistantSessions]);
    expect(PageCache.read<List<dynamic>>(CacheKeys.assistantSessions), isNotNull);
  });

  test('clear 只清当前账号，不影响其他账号', () async {
    await PageCache.write(CacheKeys.groupsList, [1, 2, 3]);
    PageCache.setAccount('acc-B');
    await PageCache.write(CacheKeys.groupsList, ['b']);

    await PageCache.clear(); // 清 B
    expect(PageCache.read<List<dynamic>>(CacheKeys.groupsList), isNull);

    PageCache.setAccount('acc-A');
    await PageCache.warmUp([CacheKeys.groupsList]);
    expect(PageCache.read<List<dynamic>>(CacheKeys.groupsList), isNotNull,
        reason: '清 B 的缓存不应动到 A 的');
  });

  test('写入 null 等于清除该项', () async {
    await PageCache.write(CacheKeys.historyRows, [1]);
    expect(PageCache.read<List<dynamic>>(CacheKeys.historyRows), isNotNull);
    await PageCache.write(CacheKeys.historyRows, null);
    expect(PageCache.read<List<dynamic>>(CacheKeys.historyRows), isNull);
  });

  test('缓存内容跨实例可读（模拟冷启动）', () async {
    await PageCache.write(CacheKeys.homeTasks, [
      {'id': 't1'},
    ]);
    // 模拟冷启动：清空内存层，模拟进程重启
    PageCache.setAccount('acc-other');
    PageCache.setAccount('acc-A');
    await PageCache.warmUp([CacheKeys.homeTasks]);
    expect(PageCache.read<List<dynamic>>(CacheKeys.homeTasks), isNotNull,
        reason: '缓存应持久化到磁盘，冷启动后仍可用');
  });
}
