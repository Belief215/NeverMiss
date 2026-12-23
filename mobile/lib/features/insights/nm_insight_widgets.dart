import 'package:flutter/material.dart';

import '../../ui/nm_tokens.dart';

export '../../ui/nm_motion.dart' show NmAnimatedNumber;

/// 洞察筛选条。
///
/// **刻意的重新设计**：H5 用横向滚动的 chip（6 项必然溢出 480px，
/// 末尾的「紧急」在小屏上根本看不到），且激活态只是浅紫底，层级很弱。
///
/// 这里改成**等宽分段控件**：
/// - 6 项等分一行，一次看全，不需要横向滚动；
/// - 筛选是**单选**语义，分段控件比 chip 更准确；
/// - 激活项用页面主题色实底 + 白字，非激活仅文字，层级一眼可辨。
///
/// 视觉上仍是"工作台表面"的一份子：白底、细边框、pill 圆角，
/// 与全站卡片语言一致，不引入新色彩体系。
class NmSegmentedFilter extends StatelessWidget {
  const NmSegmentedFilter({
    super.key,
    required this.options,
    required this.active,
    required this.onChanged,
    required this.accent,
  });

  /// 选项：key → 显示文案。顺序即展示顺序。
  final Map<String, String> options;
  final String active;
  final ValueChanged<String> onChanged;

  /// 页面主题色（洞察页为紫）。
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final keys = options.keys.toList();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: NmTokens.bgSoft,
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
        border: Border.all(color: NmTokens.borderSoft),
      ),
      child: Row(
        children: [
          for (final key in keys)
            Expanded(
              child: _segment(
                label: options[key]!,
                selected: key == active,
                onTap: () => onChanged(key),
              ),
            ),
        ],
      ),
    );
  }

  Widget _segment({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: NmTokens.motionFast,
        curve: NmTokens.easeEmphasis,
        constraints: const BoxConstraints(minHeight: 36),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(NmTokens.radiusPill),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            // 6 项等分后在 480px 内容宽下每格约 76px；11.5px 可容纳
            // 「截止日期」四个字而不截断。
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? NmTokens.textInverse : NmTokens.textSecondary,
          ),
        ),
      ),
    );
  }
}
