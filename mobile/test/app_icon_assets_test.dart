import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// M4-2c 正式应用图标资源完整性守门测试。
///
/// 校验：
/// 1. iOS `AppIcon.appiconset` 全部 15 张 PNG 存在、尺寸与 `Contents.json` 严格一致、
///    且无 Alpha 通道（PNG colorType == 2，满足 App Store 审核规范）；
/// 2. Android 5 档密度（mdpi..xxxhdpi）均具备精确尺寸的 `ic_launcher.png` 与
///    `ic_launcher_round.png`，以及 `drawable/ic_launcher_foreground.png` (432x432)；
/// 3. Android API 26+ 自适应图标 XML（含 background/foreground/monochrome 三层）
///    与 Android 12+ 启动过渡样式配置完整，`AndroidManifest.xml` 声明双图标入口。
void main() {
  ({int width, int height, int colorType}) readPngHeader(File file) {
    final bytes = file.readAsBytesSync();
    expect(bytes.length, greaterThan(26), reason: '${file.path} 不是有效 PNG');
    // PNG 魔数 89 50 4E 47 0D 0A 1A 0A
    expect(
      bytes.sublist(0, 8),
      equals(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      reason: '${file.path} PNG 文件头非法',
    );
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    return (
      width: data.getUint32(16),
      height: data.getUint32(20),
      colorType: bytes[25],
    );
  }

  group('iOS AppIcon.appiconset 完整性与无 Alpha 契约', () {
    test('Contents.json 声明的全部 15 张图标尺寸精确且为不透明 RGB', () {
      final dir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      final contentsFile = File('${dir.path}/Contents.json');
      expect(contentsFile.existsSync(), isTrue);

      final jsonMap =
          jsonDecode(contentsFile.readAsStringSync()) as Map<String, dynamic>;
      final images = (jsonMap['images'] as List).cast<Map<String, dynamic>>();
      final checked = <String>{};

      for (final entry in images) {
        final filename = entry['filename'] as String;
        if (!checked.add(filename)) continue;

        final basePt = double.parse((entry['size'] as String).split('x').first);
        final scale = int.parse((entry['scale'] as String).replaceAll('x', ''));
        final expectedPx = (basePt * scale).round();

        final file = File('${dir.path}/$filename');
        expect(file.existsSync(), isTrue, reason: '缺少 iOS 图标 $filename');
        final hdr = readPngHeader(file);
        expect(hdr.width, expectedPx, reason: '$filename 宽度不匹配');
        expect(hdr.height, expectedPx, reason: '$filename 高度不匹配');
        // PNG colorType 2 = Truecolor RGB（无 Alpha 通道）
        expect(
          hdr.colorType,
          2,
          reason: '$filename 不得含 Alpha 通道（App Store 审核规范）',
        );
      }

      expect(checked.length, 15);
    });
  });

  group('Android 传统位图、自适应图标与启动过渡契约', () {
    const densities = <String, int>{
      'mipmap-mdpi': 48,
      'mipmap-hdpi': 72,
      'mipmap-xhdpi': 96,
      'mipmap-xxhdpi': 144,
      'mipmap-xxxhdpi': 192,
    };

    test('5 档密度方/圆 ic_launcher 与 432x432 前景位图尺寸精确', () {
      const resRoot = 'android/app/src/main/res';
      for (final entry in densities.entries) {
        for (final name in const ['ic_launcher.png', 'ic_launcher_round.png']) {
          final file = File('$resRoot/${entry.key}/$name');
          expect(file.existsSync(), isTrue, reason: '缺少 ${file.path}');
          final hdr = readPngHeader(file);
          expect(hdr.width, entry.value, reason: '${file.path} 宽度不匹配');
          expect(hdr.height, entry.value, reason: '${file.path} 高度不匹配');
        }
      }

      final fg = File('$resRoot/drawable/ic_launcher_foreground.png');
      expect(fg.existsSync(), isTrue);
      final fgHdr = readPngHeader(fg);
      expect(fgHdr.width, 432);
      expect(fgHdr.height, 432);
    });

    test('API 26+ 自适应图标三层矢量与 API 31+ 启动过渡样式配置完整', () {
      const resRoot = 'android/app/src/main/res';
      for (final xmlName in const ['ic_launcher.xml', 'ic_launcher_round.xml']) {
        final file = File('$resRoot/mipmap-anydpi-v26/$xmlName');
        expect(file.existsSync(), isTrue, reason: '缺少 ${file.path}');
        final text = file.readAsStringSync();
        expect(text, contains('<adaptive-icon'));
        expect(text, contains('@drawable/ic_launcher_background'));
        expect(text, contains('@drawable/ic_launcher_foreground_vector'));
        expect(text, contains('@drawable/ic_launcher_monochrome'));
      }

      for (final vecName in const [
        'ic_launcher_background.xml',
        'ic_launcher_foreground_vector.xml',
        'ic_launcher_monochrome.xml',
      ]) {
        final file = File('$resRoot/drawable-v24/$vecName');
        expect(file.existsSync(), isTrue, reason: '缺少 ${file.path}');
        final text = file.readAsStringSync();
        expect(text, contains('<vector'));
        expect(text, contains('viewportWidth="108"'));
        expect(text, contains('viewportHeight="108"'));
      }

      for (final stylePath in const [
        '$resRoot/values-v31/styles.xml',
        '$resRoot/values-night-v31/styles.xml',
      ]) {
        final file = File(stylePath);
        expect(file.existsSync(), isTrue, reason: '缺少 $stylePath');
        final text = file.readAsStringSync();
        expect(text, contains('windowSplashScreenBackground'));
        expect(text, contains('@drawable/ic_launcher_foreground_vector'));
      }

      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
      expect(manifest, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
    });
  });
}
