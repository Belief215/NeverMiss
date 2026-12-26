import 'package:flutter/material.dart';

import '../../ui/nm_theme.dart';
import '../../ui/nm_tokens.dart';

export '../../ui/nm_motion.dart' show NmAnimatedNumber;

/// 洞察分段筛选控件：6 项等分一行，所有选项在小屏下均完整可见不溢出。
class NmSegmentedFilter extends StatelessWidget {
  const NmSegmentedFilter({
    super.key,
    required this.options,
    required this.active,
    required this.onChanged,
    required this.accent,
  });

  final Map<String, String> options;
  final String active;
  final ValueChanged<String> onChanged;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final keys = options.keys.toList();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
        border: Border.all(color: c.borderHairline),
      ),
      child: Row(
        children: [
          for (final key in keys)
            Expanded(
              child: _segment(
                context,
                label: options[key]!,
                selected: key == active,
                onTap: () => onChanged(key),
              ),
            ),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.nmColors;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: NmTokens.motionFast,
        curve: NmTokens.easeStandard,
        constraints: const BoxConstraints(minHeight: 36),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(NmTokens.radiusPill),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? c.inkInverse : c.inkSecondary,
          ),
        ),
      ),
    );
  }
}
