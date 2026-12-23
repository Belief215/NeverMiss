import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 长按上下文菜单的一项。
class NmMenuItem {
  const NmMenuItem({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelected;

  /// 危险操作（如删除）用红色，与其他项区分。
  final bool destructive;
}

/// 长按弹出的上下文菜单。
///
/// **为什么不用 `showMenu`**：Flutter 自带的 `showMenu` 位置由
/// `RelativeRect` 决定，在触摸点靠近屏幕边缘时会溢出或跑出可视区，
/// 需要调用方自己算边界；且它的样式与全站卡片语言不一致。
///
/// 本组件按维护者要求实现：
/// - **弹出位置取决于手指触点**，并以触点为基准做**屏幕自适应**——
///   靠近右/下边缘时向左/上翻转，保证完整可见；
/// - 圆角卡片 + 细边框 + 阴影，与全站一致；
/// - 危险项红色，项间细分隔线；
/// - 点击遮罩或任一项后关闭。
///
/// 模块化设计：任何需要"长按出菜单"的地方都可复用（会话列表是首个使用方）。
class NmContextMenu {
  /// 在 [globalPosition]（手指触点）处弹出菜单。
  ///
  /// 返回被选中项的 label；未选择（点遮罩关闭）返回 null。
  static Future<String?> show(
    BuildContext context, {
    required Offset globalPosition,
    required List<NmMenuItem> items,
    double width = 168,
  }) {
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final overlaySize = overlayBox?.size ?? MediaQuery.of(context).size;

    // 单项目高度（含内边距），用于估算整体高度以做垂直翻转判断。
    const itemHeight = 48.0;
    const padding = 6.0;
    final menuHeight = items.length * itemHeight + padding * 2 + (items.length - 1) * 1;

    // 自适应：默认让触点在菜单左上角稍偏内（手感更自然），
    // 超出右/下边缘时翻转，保证完整可见；再统一夹在安全边距内。
    const gap = 8.0;
    var left = globalPosition.dx;
    if (left + width > overlaySize.width - gap) {
      left = overlaySize.width - width - gap;
    }
    if (left < gap) left = gap;

    var top = globalPosition.dy;
    if (top + menuHeight > overlaySize.height - gap) {
      // 下方放不下 → 向上翻转，让菜单底边对齐触点上方。
      top = globalPosition.dy - menuHeight;
    }
    if (top < gap) top = gap;
    if (top + menuHeight > overlaySize.height - gap) {
      top = overlaySize.height - menuHeight - gap;
    }

    // 用 `showGeneralDialog` 而不是 `showDialog`：后者会把内容居中，
    // 而我们要把它精确定位到触点。
    return showGeneralDialog<String>(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: '长按菜单',
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, _) {
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: _MenuCard(
                width: width,
                items: items,
                onDismiss: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, _, child) {
        // 轻微缩放淡入，符合长按菜单的观感；不做位移避免"从别处飞来"。
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOut),
            ),
            child: child,
          ),
        );
      },
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.width,
    required this.items,
    required this.onDismiss,
  });

  final double width;
  final List<NmMenuItem> items;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          border: Border.all(color: NmTokens.borderSoft),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F0F172A),
              offset: Offset(0, 8),
              blurRadius: 24,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                const Divider(height: 1, thickness: 1, color: NmTokens.borderSoft),
              InkWell(
                onTap: () {
                  // 先关闭菜单，再执行动作——否则动作若打开新页面，
                  // 菜单会残留在新页面上。
                  onDismiss();
                  items[i].onSelected();
                },
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      Icon(
                        items[i].icon,
                        size: 18,
                        color: items[i].destructive
                            ? NmTokens.red600
                            : NmTokens.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        items[i].label,
                        style: TextStyle(
                          fontSize: 14,
                          color: items[i].destructive
                              ? NmTokens.red600
                              : NmTokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
