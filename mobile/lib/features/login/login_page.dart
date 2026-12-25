import 'package:flutter/material.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return NmPage(
      center: true,
      child: Padding(
        padding: EdgeInsets.only(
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
                        label: '租户成员',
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
            const SizedBox(height: NmSpace.lg),
            Text(
              '企业/租户内部使用',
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
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: c.brand,
            borderRadius: BorderRadius.circular(NmTokens.radiusLg),
            boxShadow: NmTokens.shadowSubtle,
          ),
          child: Icon(Icons.auto_awesome, color: c.inkInverse, size: 26),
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
          '专属 AI 工作助理',
          style: NmTextStyles.caption.copyWith(
            fontSize: 13,
            color: c.inkMuted,
          ),
        ),
      ],
    );
  }
}
