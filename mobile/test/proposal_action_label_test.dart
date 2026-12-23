import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/assistant/chat_sheet.dart';

/// 文档提案的动作 → 文案。
///
/// 三种动作对用户是三件不同的事，界面必须区分：
/// - `create_document` 从零新建（**没有参考文件**）
/// - `generate_document` 按用户附加的文件生成
/// - `convert_document` 格式转换
///
/// 统一显示「生成文档」时，用户不知道点下去会发生什么；尤其从零创建若被
/// 说成「按文件生成」，会让人以为自己选错了参考文件（真实困惑来源）。
void main() {
  group('提案动作文案', () {
    test('从零创建显示「新建文档 / 确认新建」', () {
      final (label, button) = proposalActionLabels('create_document');
      expect(label, '新建文档');
      expect(button, '确认新建');
    });

    test('按模板生成显示「生成文档 / 确认生成」', () {
      final (label, button) = proposalActionLabels('generate_document');
      expect(label, '生成文档');
      expect(button, '确认生成');
    });

    test('格式转换显示「格式转换 / 确认转换」', () {
      final (label, button) = proposalActionLabels('convert_document');
      expect(label, '格式转换');
      expect(button, '确认转换');
    });

    test('三种动作的文案互不相同', () {
      final labels = {
        proposalActionLabels('create_document').$1,
        proposalActionLabels('generate_document').$1,
        proposalActionLabels('convert_document').$1,
      };
      expect(labels.length, 3, reason: '三种动作必须有可区分的文案');
    });

    test('未知动作回退到「生成文档」，而不是显示原始标识', () {
      final (label, button) = proposalActionLabels('something_new');
      expect(label, '生成文档');
      expect(button, '确认生成');
    });

    test('空动作同样回退，不抛异常', () {
      final (label, _) = proposalActionLabels('');
      expect(label, '生成文档');
    });
  });
}
