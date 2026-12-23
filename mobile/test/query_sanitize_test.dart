import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';

/// 复刻 H5 曾经踩过的参数序列化缺陷：`null` 必须剔除，
/// **空字符串必须保留**（部分接口用 "" 表达"全部/不限"）。
void main() {
  test('剔除 null', () {
    expect(NmClient.sanitizeQuery({'a': null, 'b': 'x'}), {'b': 'x'});
  });

  test('保留空字符串——这是 H5 的既有语义', () {
    expect(NmClient.sanitizeQuery({'filterType': ''}), {'filterType': ''});
  });

  test('保留数值 0', () {
    expect(NmClient.sanitizeQuery({'current': 0}), {'current': 0});
  });

  test('剔除历史缺陷遗留的字符串化哨兵值', () {
    expect(NmClient.sanitizeQuery({'from': 'undefined', 'to': 'null'}), isEmpty);
  });

  test('混合场景', () {
    expect(
      NmClient.sanitizeQuery({'from': null, 'to': '', 'size': 20, 'k': 'undefined'}),
      {'to': '', 'size': 20},
    );
  });
}
