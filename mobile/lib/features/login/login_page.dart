import 'package:flutter/material.dart';

import '../../api/nm_api.dart';
import '../../core/auth_store.dart';
import '../../core/nm_client.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 登录页。对应 `frontend/src/pages/login/login.vue`。
///
/// 行为对齐点：
/// - 手机号正则与 H5 完全相同（`^1[3-9]\d{9}$`），而不是"10 位以上数字"这类近似判断。
/// - 提交中禁用按钮并显示"验证中…"。
/// - 失败时展示后端返回的原因，不显示自造的通用文案。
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
    return NmPage(
      center: true,
      child: AnimatedPadding(
        duration: NmTokens.motionBase,
        curve: NmTokens.motionCurve,
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom * .28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Brand(),
          const SizedBox(height: 28),
          NmCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '手机号登录',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: NmTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: NmTokens.bgSoft,
                        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                      ),
                      child: const Text(
                        '租户成员',
                        style: TextStyle(fontSize: 11, color: NmTokens.textSecondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '使用已开通的手机号进入工作台',
                  style: TextStyle(fontSize: 13, color: NmTokens.textMuted),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      '手机号',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: NmTokens.textPrimary),
                    ),
                    Text(
                      '仅限已开通成员',
                      style: TextStyle(fontSize: 11, color: NmTokens.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                NmField(
                  controller: _controller,
                  hintText: '请输入手机号',
                  keyboardType: TextInputType.phone,
                  maxLength: 11,
                  prefixIcon: const Icon(Icons.person_outline, size: 20, color: NmTokens.textMuted),
                ),
                if (_fieldMessage.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _fieldMessage,
                    style: const TextStyle(fontSize: 12, color: NmTokens.red600),
                  ),
                ],
                const SizedBox(height: 16),
                NmButton(
                  label: _loading ? '验证中...' : '进入工作台',
                  loading: _loading,
                  onPressed: _canSubmit ? _handleLogin : null,
                  trailing: const Icon(Icons.chevron_right, size: 18, color: NmTokens.textInverse),
                ),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  NmNotice(
                    tone: NmNoticeTone.error,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.error_outline, size: 16, color: NmTokens.red600),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_error)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const NmNotice(
                  child: Text(
                    '暂不开放注册和密码登录。无法进入时，请联系管理员确认成员手机号已同步。',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
            const Text(
              '企业/租户内部使用',
              style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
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
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: NmTokens.motionEnter,
      curve: NmTokens.motionCurve,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: child),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: NmTokens.primary,
              borderRadius: BorderRadius.circular(NmTokens.radiusLg),
              boxShadow: NmTokens.shadowCard,
            ),
            child: const Icon(Icons.auto_awesome, color: NmTokens.textInverse, size: 26),
          ),
          const SizedBox(height: 12),
          const Text(
            'NeverMiss',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: NmTokens.textPrimary),
          ),
          const SizedBox(height: 4),
          const Text(
            '专属 AI 工作助理',
            style: TextStyle(fontSize: 13, color: NmTokens.textMuted),
          ),
        ],
      ),
    );
  }
}
