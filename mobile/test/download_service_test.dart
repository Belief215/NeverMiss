import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/download_preferences_store.dart';
import 'package:nevermiss_mobile/core/download_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 下载能力契约。
///
/// 背景：此前 App **根本不下载文件**——点「下载」只解析出一个 URL 就关掉抽屉。
/// 这里固定住真实落盘所需的几件事：
/// 1. 文件名清洗（服务端/模型给的名字可能带路径分隔符，必须挡住 `../`）；
/// 2. 下载位置偏好按账号隔离、仅本机；
/// 3. 空地址/非法名等边界给出明确失败，而不是写出一个坏文件。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('文件名清洗', () {
    test('路径分隔符被替换，不能越出目标目录', () {
      // 这是安全相关而非美观：`../../x` 必须无法逃出下载目录。
      expect(DownloadService.sanitizeFileName('../../etc/passwd'),
          isNot(contains('/')));
      expect(DownloadService.sanitizeFileName(r'a\b\c.docx'),
          isNot(contains(r'\')));
      expect(DownloadService.sanitizeFileName('dir/file.docx'), 'dir_file.docx');
    });

    test('控制字符被剔除', () {
      expect(DownloadService.sanitizeFileName('a\u0000b\u001fc.docx'), 'abc.docx');
    });

    test('前导点被去除，避免隐藏文件与上级目录语义', () {
      expect(DownloadService.sanitizeFileName('...hidden.docx'), 'hidden.docx');
    });

    test('全空白或清洗后为空 → 返回空串（调用方据此拒绝）', () {
      expect(DownloadService.sanitizeFileName('   '), '');
      expect(DownloadService.sanitizeFileName('///'), '');
    });

    test('正常中文名原样保留', () {
      expect(DownloadService.sanitizeFileName('周报 2026.docx'), '周报 2026.docx');
    });

    test('超长名被截断且保留扩展名', () {
      final long = '${'很长的名字' * 60}.docx';
      final out = DownloadService.sanitizeFileName(long);
      expect(out.length, lessThanOrEqualTo(120));
      expect(out.endsWith('.docx'), isTrue, reason: '截断不能吃掉扩展名');
    });
  });

  group('下载位置偏好', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      DownloadPreferencesStore.clearMemory();
    });

    test('无账号时读取返回 null，写入失败', () async {
      expect(await DownloadPreferencesStore.read(''), isNull);
      final ok = await DownloadPreferencesStore.write('', '/tmp/x');
      expect(ok, isFalse, reason: '不得落到共享 key——否则偏好会跨账号串');
    });

    test('写入后能读回同一个值', () async {
      final ok = await DownloadPreferencesStore.write('900', '/data/downloads');
      expect(ok, isTrue);
      expect(await DownloadPreferencesStore.read('900'), '/data/downloads');
    });

    test('按账号隔离：A 的目录不会给到 B', () async {
      await DownloadPreferencesStore.write('900', '/a');
      await DownloadPreferencesStore.write('901', '/b');
      // 清掉内存层，强制走磁盘读取——否则测的只是内存缓存。
      DownloadPreferencesStore.clearMemory();

      expect(await DownloadPreferencesStore.read('900'), '/a');
      expect(await DownloadPreferencesStore.read('901'), '/b');
    });

    test('传 null/空白表示恢复默认', () async {
      await DownloadPreferencesStore.write('900', '/a');
      expect(await DownloadPreferencesStore.write('900', null), isTrue);
      expect(await DownloadPreferencesStore.read('900'), isNull);
      expect(await DownloadPreferencesStore.read('900'), isNull);
    });

    test('损坏的存储值回退为「未自定义」，不抛出', () async {
      SharedPreferences.setMockInitialValues({
        '${DownloadPreferencesStore.keyPrefix}900': 'not-json{{{',
      });
      DownloadPreferencesStore.clearMemory();
      expect(await DownloadPreferencesStore.read('900'), isNull);
    });

    test('兼容裸字符串的历史形状', () async {
      SharedPreferences.setMockInitialValues({
        '${DownloadPreferencesStore.keyPrefix}900': '"/legacy/path"',
      });
      DownloadPreferencesStore.clearMemory();
      expect(await DownloadPreferencesStore.read('900'), '/legacy/path');
    });
  });
}
