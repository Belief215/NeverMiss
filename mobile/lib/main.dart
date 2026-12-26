import 'package:flutter/material.dart';

import 'core/app_preferences.dart';
import 'core/auth_store.dart';
import 'core/download_preferences_store.dart';
import 'core/nm_client.dart';
import 'core/page_cache.dart';
import 'core/preferences_store.dart';
import 'core/server_config_store.dart';
import 'features/assistant/assistant_page.dart';
import 'features/groups/groups_page.dart';
import 'features/history/history_page.dart';
import 'features/home/home_page.dart';
import 'features/insights/insights_page.dart';
import 'features/login/login_page.dart';
import 'features/settings/settings_page.dart';
import 'ui/nm_theme.dart';
import 'ui/nm_tokens.dart';

void main() {
  runApp(const NeverMissApp());
}

class NeverMissApp extends StatelessWidget {
  const NeverMissApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppPreferences.themeModeNotifier,
      builder: (_, themeMode, _) => MaterialApp(
        title: 'NeverMiss',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: NmTheme.light(),
        darkTheme: NmTheme.dark(),
        themeMode: themeMode,
        home: _Bootstrap(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
        ),
      ),
    );
  }
}

/// 启动闸门：确认登录态后再决定进工作台还是登录页。
class _Bootstrap extends StatefulWidget {
  const _Bootstrap({
    required this.navigatorKey,
    required this.scaffoldMessengerKey,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey;

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late final NmClient _client = NmClient(
    onUnauthorized: _handleUnauthorized,
  );
  bool? _loggedIn;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _handleUnauthorized() async {
    if (!mounted) return;
    final wasLoggedIn = _loggedIn == true;
    widget.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    if (_loggedIn != false) {
      setState(() => _loggedIn = false);
    }
    if (wasLoggedIn) {
      widget.scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('登录状态已过期，请重新登录')),
      );
    }
  }

  void _handleLoggedOut() {
    if (!mounted) return;
    widget.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    if (_loggedIn != false) {
      setState(() => _loggedIn = false);
    }
  }

  Future<void> _check() async {
    await AppPreferences.warmUp();
    await ServerConfigStore.warmUp();
    _client.setBaseUrl(ServerConfigStore.currentBaseUrl);
    final logged = await AuthStore.instance.hasLoginUser();

    if (logged) {
      // 必须先预热缓存与本机偏好，再显示工作台，避免首帧闪空或开关重播动画。
      final accountId = AuthStore.instance.accountIdSync;
      PageCache.setAccount(accountId ?? '');
      await PageCache.warmUp(CacheKeys.warmUp);
      await PreferencesStore.warmUp(accountId);
      await DownloadPreferencesStore.warmUp(accountId);
    }

    if (!mounted) return;
    setState(() => _loggedIn = logged);
  }

  @override
  Widget build(BuildContext context) {
    if (_loggedIn == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_loggedIn!) {
      return LoginPage(client: _client, onLoggedIn: _check);
    }
    return WorkspaceShell(
      client: _client,
      onLoggedOut: _handleLoggedOut,
    );
  }
}

/// 工作台骨架。六页共用同一 `activeTab` 模型，切页即重建以保证信息动效从头播放。
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.client,
    required this.onLoggedOut,
  });

  final NmClient client;
  final VoidCallback onLoggedOut;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  late int _index = _initialTabIndex();

  static int _initialTabIndex() {
    final target = AppPreferences.defaultTab;
    final found = _tabs.indexWhere((t) => t.key == target);
    return found >= 0 ? found : 0;
  }

  /// M4 设计系统：六页底栏统一采用单一品牌主色（NeverMiss 钴蓝），
  /// 通过线框/实心图标与轻底胶囊区分激活态，退役旧版六色彩虹底栏。
  static const _tabs = <TabSpec>[
    TabSpec(
      'home',
      '首页',
      Icons.home_outlined,
      NmTokens.primary,
      activeIcon: Icons.home_rounded,
    ),
    TabSpec(
      'insights',
      'AI洞察',
      Icons.auto_awesome_outlined,
      NmTokens.primary,
      activeIcon: Icons.auto_awesome,
    ),
    TabSpec(
      'history',
      '历史',
      Icons.history,
      NmTokens.primary,
      activeIcon: Icons.history_rounded,
    ),
    TabSpec(
      'groups',
      '群聊',
      Icons.groups_outlined,
      NmTokens.primary,
      activeIcon: Icons.groups_rounded,
    ),
    TabSpec(
      'assistant',
      '助理',
      Icons.chat_bubble_outline,
      NmTokens.primary,
      activeIcon: Icons.chat_bubble_rounded,
    ),
    TabSpec(
      'settings',
      '设置',
      Icons.settings_outlined,
      NmTokens.primary,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nmColors.surfaceCanvas,
      // 只构建当前页（v-if 语义）：切页重建使数字跳动等统计动效在用户可见时从 0 播放。
      body: switch (_index) {
        0 => HomePage(client: widget.client),
        1 => InsightsPage(client: widget.client),
        2 => HistoryPage(client: widget.client),
        3 => GroupsPage(client: widget.client),
        4 => AssistantPage(client: widget.client),
        _ => SettingsPage(
            client: widget.client,
            onLoggedOut: widget.onLoggedOut,
            onSwitchTab: (tab) {
              final index = _tabs.indexWhere((t) => t.key == tab);
              if (index >= 0) setState(() => _index = index);
            },
          ),
      },
      bottomNavigationBar: NmTabBar(
        specs: _tabs,
        index: _index,
        onSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}

/// 底栏标签规格。对测试公开，使底栏布局可被直接断言。
class TabSpec {
  const TabSpec(
    this.key,
    this.label,
    this.icon,
    this.color, {
    this.activeIcon,
  });

  /// 语义键，用于按名字切换 tab（如设置页跳到群聊），避免硬编码下标。
  final String key;
  final String label;
  final IconData icon;
  final Color color;

  /// 激活态实心图标；缺省时复用 [icon]。
  final IconData? activeIcon;
}

/// 底部导航栏。纯白轻磨砂表面 + 1px 顶发丝线 + 品牌主色轻胶囊激活态。
class NmTabBar extends StatelessWidget {
  const NmTabBar({
    super.key,
    required this.specs,
    required this.index,
    required this.onSelected,
  });

  final List<TabSpec> specs;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Container(
      // 测试用 key：用于断言底栏确实贴底、且只有一行的厚度。
      key: const ValueKey('nm-tabbar'),
      decoration: BoxDecoration(
        color: c.surfaceElevated.withValues(alpha: 0.96),
        border: Border(top: BorderSide(color: c.divider)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            offset: Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        // heightFactor: 1 避免 Center 在宽松高度约束下撑满整屏。
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: NmTokens.pageMaxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NmSpace.xxs,
                vertical: NmSpace.xxs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < specs.length; i++)
                    _TabItem(
                      spec: specs[i],
                      active: i == index,
                      onTap: () => onSelected(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.spec,
    required this.active,
    required this.onTap,
  });

  final TabSpec spec;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final activeColor = c.brand;
    final color = active ? activeColor : c.inkMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        child: AnimatedContainer(
          duration: NmTokens.motionFast,
          curve: NmTokens.motionCurve,
          constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          decoration: BoxDecoration(
            color: active ? activeColor.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? (spec.activeIcon ?? spec.icon) : spec.icon,
                size: 20,
                color: color,
              ),
              const SizedBox(height: 3),
              Text(
                spec.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.micro.copyWith(
                  letterSpacing: 0,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
