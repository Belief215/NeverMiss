import 'package:flutter/material.dart';

import '../../core/server_config_store.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 登录页轻量服务器地址入口：展示完整 origin 与来源（默认 / 自定义），
/// 对明文 `http://` 或非默认地址给出醒目提示。
class LoginServerEntry extends StatelessWidget {
  const LoginServerEntry({
    super.key,
    required this.disabled,
    required this.onTap,
  });

  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final origin = ServerConfigStore.currentBaseUrl;
    final isCustom = ServerConfigStore.isCustom;
    final isCleartext = ServerConfigStore.isCleartext;
    final isNonLoopbackHttp =
        ServerConfigStore.isNonLoopbackCleartextOrigin(origin);
    final highlight = isCleartext || isCustom;

    final borderColor = isCleartext
        ? c.warningBorder
        : (isCustom ? c.brandBorder : c.borderHairline);
    final bgColor = isCleartext
        ? c.warningSoft.withValues(alpha: 0.45)
        : (isCustom ? c.brandSoft.withValues(alpha: 0.4) : c.surfaceCard);
    final iconColor = isCleartext ? c.warning : c.brand;

    return NmPressable(
      key: const ValueKey('login-server-entry'),
      soft: true,
      onTap: disabled ? null : onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: NmSpace.md,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isCleartext ? c.warningSoft : c.brandSoft,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Icon(
                isCleartext ? Icons.warning_amber_rounded : Icons.dns_outlined,
                size: 18,
                color: iconColor,
              ),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '服务器地址',
                        style: NmTextStyles.label.copyWith(
                          fontSize: 12.5,
                          color: c.inkPrimary,
                        ),
                      ),
                      NmBadge(
                        label: isCustom ? '自定义' : '默认',
                        tone: isCustom ? NmBadgeTone.brand : NmBadgeTone.neutral,
                        compact: true,
                      ),
                      if (isCleartext)
                        const NmBadge(
                          label: '明文 http',
                          tone: NmBadgeTone.warning,
                          compact: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    origin,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: highlight ? FontWeight.w600 : FontWeight.w500,
                      color: c.inkPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (isNonLoopbackHttp) ...[
                    const SizedBox(height: 2),
                    Text(
                      '局域网/私网明文连接未加密，公网请改用 https://',
                      style: NmTextStyles.caption.copyWith(
                        fontSize: 11,
                        color: c.warning,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: NmSpace.xs),
            Text(
              '修改',
              style: NmTextStyles.label.copyWith(
                fontSize: 12.5,
                color: iconColor,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: iconColor),
          ],
        ),
      ),
    );
  }
}
