import 'package:flutter/material.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 登录页（M4-2b：纳入 Calm Signal Workbench 语义色板与统一字阶，移除块级入场动效）。
///
/// 行为对齐点：
/// - 手机号正则 `^1[3-9]\d{9}$`。
/// - 提交中禁用按钮并显示「验证中...」。
/// - 失败时展示后端返回原因，不伪造通用文案。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.client, required this.onLoggedIn});

  final NmClient client;
  final VoidCallback onLoggedIn;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _controller = TextEditingController();

  late final AuthApi _authApi = AuthApi(widget.client);

  bool _loading = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _mobile => _controller.text.trim();

  bool get _canSubmit => RegExp(r'^1[3-9]\d{9}$').hasMatch(_mobile);

  String get _fieldMessage {
    if (_mobile.isEmpty || _canSubmit) return '';
    return '请输入正确的 11 位手机号';
  }

  Future<void> _handleLogin() async {
    if (!_canSubmit) {
      setState(() => _error = '请输入正确的 11 位手机号');
      return;
    }

    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      final user = await _authApi.loginByMobile(_mobile);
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
                    '使用已开通的手机号进入工作台',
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
                    controller: _controller,
                    hintText: '请输入手机号',
                    keyboardType: TextInputType.phone,
                    maxLength: 11,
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
                      '暂不开放注册和密码登录。无法进入时，请联系管理员确认成员手机号已同步。',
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
