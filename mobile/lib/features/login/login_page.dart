import 'package:flutter/material.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../ui/nm_server_dialog.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'login_server_entry.dart';

/// 登录页（T3+T4：开源自托管手机号 + 密码登录，延续 Calm Signal Workbench 语义色板）。
///
/// 行为对齐点：
/// - 手机号正则 `^1[3-9]\d{9}$`，密码必填。
/// - 提交中禁用按钮并显示「验证中...」。
/// - 失败时直接展示后端统一返回文案（401 防枚举 / 429 限流），不伪造通用文案。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.client, required this.onLoggedIn});

  final NmClient client;
  final VoidCallback onLoggedIn;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _mobileController = TextEditingController();
  final _passwordController = TextEditingController();

  late final AuthApi _authApi = AuthApi(widget.client);

  bool _loading = false;
  bool _obscurePassword = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _mobileController.addListener(_onInputChanged);
    _passwordController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _mobileController.removeListener(_onInputChanged);
    _passwordController.removeListener(_onInputChanged);
    _mobileController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _mobile => _mobileController.text.trim();
  String get _password => _passwordController.text;

  bool get _mobileValid => RegExp(r'^1[3-9]\d{9}$').hasMatch(_mobile);

  bool get _canSubmit => _mobileValid && _password.isNotEmpty;

  String get _fieldMessage {
    if (_mobile.isEmpty || _mobileValid) return '';
    return '请输入正确的 11 位手机号';
  }

  Future<void> _handleLogin() async {
    if (!_mobileValid) {
      setState(() => _error = '请输入正确的 11 位手机号');
      return;
    }
    if (_password.isEmpty) {
      setState(() => _error = '请输入登录密码');
      return;
    }

    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      final user = await _authApi.loginByMobile(_mobile, password: _password);
      final saved = await AuthStore.instance.saveLoginUser(user);
      if (!saved) {
        throw Exception('登录响应缺少账号信息');
      }
      if (!mounted) return;
      widget.onLoggedIn();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openServerDialog() async {
    final outcome = await NmServerDialog.show(
      context,
      client: widget.client,
      isLoggedIn: false,
    );
    if (!mounted || outcome == null) return;
    setState(() {
      if (outcome.changed) _error = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return NmPage(
      center: true,
      child: Padding(
        padding: EdgeInsets.only(
          top: NmSpace.md,
          bottom: MediaQuery.viewInsetsOf(context).bottom * 0.28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Brand(),
            const SizedBox(height: NmSpace.xl),
            NmCard(
              padding: const EdgeInsets.all(NmSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '手机号登录',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NmTextStyles.pageTitle.copyWith(
                            fontSize: 20,
                            color: c.inkPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: NmSpace.xs),
                      const NmBadge(
                        label: '开源自托管',
                        tone: NmBadgeTone.brand,
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: NmSpace.xxs),
                  Text(
                    '使用已开通的手机号与登录密码进入工作台',
                    style: NmTextStyles.caption.copyWith(
                      fontSize: 13,
                      color: c.inkMuted,
                    ),
                  ),
                  const SizedBox(height: NmSpace.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '手机号',
                        style: NmTextStyles.label.copyWith(
                          fontSize: 13,
                          color: c.inkPrimary,
                        ),
                      ),
                      Text(
                        '仅限已开通成员',
                        style: NmTextStyles.caption.copyWith(
                          fontSize: 11.5,
                          color: c.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NmSpace.xs),
                  NmField(
                    key: const ValueKey('login-mobile-field'),
                    controller: _mobileController,
                    hintText: '请输入手机号',
                    keyboardType: TextInputType.phone,
                    maxLength: 11,
                    textInputAction: TextInputAction.next,
                    prefixIcon: Icon(
                      Icons.phone_iphone_rounded,
                      size: 19,
                      color: c.inkMuted,
                    ),
                  ),
                  if (_fieldMessage.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      _fieldMessage,
                      style: NmTextStyles.caption.copyWith(color: c.danger),
                    ),
                  ],
                  const SizedBox(height: NmSpace.md),
                  Text(
                    '登录密码',
                    style: NmTextStyles.label.copyWith(
                      fontSize: 13,
                      color: c.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: NmSpace.xs),
                  NmField(
                    key: const ValueKey('login-password-field'),
                    controller: _passwordController,
                    hintText: '请输入登录密码',
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (_canSubmit && !_loading) _handleLogin();
                    },
                    prefixIcon: Icon(
                      Icons.lock_outline_rounded,
                      size: 19,
                      color: c.inkMuted,
                    ),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 19,
                        color: c.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: NmSpace.md),
                  NmButton(
                    label: _loading ? '验证中...' : '进入工作台',
                    loading: _loading,
                    onPressed: _canSubmit ? _handleLogin : null,
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: c.inkInverse,
                    ),
                  ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: NmSpace.sm),
                    NmNotice(
                      tone: NmNoticeTone.error,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.error_outline, size: 16, color: c.danger),
                          const SizedBox(width: NmSpace.xs),
                          Expanded(child: Text(_error)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: NmSpace.sm),
                  const NmNotice(
                    child: Text(
                      '开源自托管模式默认启用密码校验。无法登录时，请联系管理员确认账号已开通并设置密码。',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: NmSpace.md),
            LoginServerEntry(
              disabled: _loading,
              onTap: _openServerDialog,
            ),
            const SizedBox(height: NmSpace.md),
            Text(
              '自托管工作区 · 联系管理员开通账号',
              style: NmTextStyles.caption.copyWith(color: c.inkPlaceholder),
            ),
          ],
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(NmTokens.radiusLg),
            boxShadow: NmTokens.shadowFloating,
          ),
          clipBehavior: Clip.antiAlias,
          child: const CustomPaint(
            size: Size(60, 60),
            painter: _NmBrandLogoPainter(),
          ),
        ),
        const SizedBox(height: NmSpace.sm),
        Text(
          'NeverMiss',
          style: NmTextStyles.pageTitle.copyWith(
            fontSize: 24,
            color: c.inkPrimary,
          ),
        ),
        const SizedBox(height: NmSpace.xxs),
        Text(
          '智群闪醒 · 开源自托管 AI 工作台',
          style: NmTextStyles.caption.copyWith(
            fontSize: 13,
            color: c.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// M4-2c 官方钴蓝 `N + ✦` 品牌矢量图标绘制器（与 `assets/logo.svg` 同源几何）。
class _NmBrandLogoPainter extends CustomPainter {
  const _NmBrandLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // 主背景钴蓝渐变
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.76, -0.88),
        end: Alignment(0.76, 0.88),
        colors: [Color(0xFF3B82F6), Color(0xFF2563EB), Color(0xFF1A3594)],
        stops: [0.0, 0.48, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // 映射 72×72 viewBox（原 108 坐标系裁切 18..90）
    double sx(double v) => ((v - 18) / 72) * size.width;
    double sy(double v) => ((v - 18) / 72) * size.height;
    double sw(double v) => (v / 72) * size.width;

    // 左竖柱
    final leftPillar = RRect.fromRectAndRadius(
      Rect.fromLTWH(sx(33.5), sy(34.5), sw(9.6), sw(39.0)),
      Radius.circular(sw(4.8)),
    );
    canvas.drawRRect(
      leftPillar,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF0FFFFFF), Color(0xCCDBEAFE)],
        ).createShader(leftPillar.outerRect),
    );

    // 右短柱
    final rightPillar = RRect.fromRectAndRadius(
      Rect.fromLTWH(sx(64.9), sy(49.5), sw(9.6), sw(24.0)),
      Radius.circular(sw(4.8)),
    );
    canvas.drawRRect(
      rightPillar,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF2EFF6FF), Color(0xD1BFDBFE)],
        ).createShader(rightPillar.outerRect),
    );

    // 居中斜连带
    canvas.drawLine(
      Offset(sx(38.3), sy(39.3)),
      Offset(sx(69.7), sy(68.7)),
      Paint()
        ..color = Colors.white
        ..strokeWidth = sw(9.6)
        ..strokeCap = StrokeCap.round,
    );

    // 右上星芒 ✦
    final spark = Path()
      ..moveTo(sx(69.7), sy(29.2))
      ..cubicTo(sx(70.35), sy(34.15), sx(72.15), sy(35.95), sx(77.3), sy(36.8))
      ..cubicTo(sx(72.15), sy(37.65), sx(70.35), sy(39.45), sx(69.7), sy(44.4))
      ..cubicTo(sx(69.05), sy(39.45), sx(67.25), sy(37.65), sx(62.1), sy(36.8))
      ..cubicTo(sx(67.25), sy(35.95), sx(69.05), sy(34.15), sx(69.7), sy(29.2))
      ..close();
    canvas.drawPath(spark, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
