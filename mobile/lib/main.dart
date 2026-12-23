import 'package:flutter/material.dart';

import 'core/auth_store.dart';
import 'core/nm_client.dart';
import 'core/page_cache.dart';
import 'core/preferences_store.dart';
import 'features/assistant/assistant_page.dart';
import 'features/groups/groups_page.dart';
import 'features/history/history_page.dart';
import 'features/home/home_page.dart';
import 'features/insights/insights_page.dart';
import 'features/login/login_page.dart';
import 'features/settings/settings_page.dart';
import 'ui/nm_tokens.dart';

void main() {
  runApp(const NeverMissApp());
}

class NeverMissApp extends StatelessWidget {
  const NeverMissApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NeverMiss',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: NmTokens.bgPage,
        colorScheme: ColorScheme.fromSeed(seedColor: NmTokens.primary),
      ),
      home: const _Bootstrap(),
    );
  }
}

/// 启动闸门：确认登录态后再决定进工作台还是登录页。
/// 对应 H5 `pages/index/index.vue` 的 `hasLoginUser()` + `reLaunch` 行为。
class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  final NmClient _client = NmClient();
  bool? _loggedIn;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final logged = await AuthStore.instance.hasLoginUser();

    if (logged) {
      // **必须先预热、再显示工作台**。
      //
      // 之前把 `setState(_loggedIn)` 放在预热之前，工作台会立刻渲染，
      // 而此刻缓存尚未就绪——各页首帧仍拿默认值，于是：
      //   - 设置页开关从默认值滑向真实值（多播一次动画）；
      //   - 数据页闪一下空白。
      // 预热期间展示的是启动态（`_loggedIn == null`），用户看不到这段等待。
      await PageCache.warmUp(CacheKeys.warmUp);

      // 展示偏好同样要预热：设置页首帧就应拿到真实值，
      // 否则开关会因"默认值 → 真实值"播放一次滑动动画。
      await PreferencesStore.warmUp(AuthStore.instance.accountIdSync);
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
      onLoggedOut: () => setState(() => _loggedIn = false),
    );
  }
}

/// 工作台骨架。六个页面共用同一 `activeTab` 模型，对齐 H5
/// `pages/index/index.vue` 的单页 + tab 切换结构，而不是多路由堆叠。
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({super.key, required this.client, required this.onLoggedOut});

  final NmClient client;
  final VoidCallback onLoggedOut;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  int _index = 0;

  static const _tabs = <TabSpec>[
    TabSpec('home', '首页', Icons.home_outlined, NmTokens.blue600),
    TabSpec('insights', 'AI洞察', Icons.auto_awesome_outlined, NmTokens.purple600),
    TabSpec('history', '历史', Icons.history, NmTokens.indigo600),
    TabSpec('groups', '群聊', Icons.groups_outlined, NmTokens.green600),
    TabSpec('assistant', '助理', Icons.chat_bubble_outline, NmTokens.orange600),
    TabSpec('settings', '设置', Icons.settings_outlined, NmTokens.gray700),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NmTokens.bgPage,
      // **只构建当前页**，与 H5 的 `v-if` 语义一致
      // （H5: `<DailyBriefing v-if="activeTab === 'home'" />` 等）。
      //
      // 为什么不用 `IndexedStack` 保留状态：它会在 App 启动时构建全部 6 个
      // 页面，于是页面内的动画（信号板数字跳动等）在**用户还看不到的时候就
      // 跑完了**——切过去只能看到终值，表现为"数字不跳"。
      //
      // 曾尝试用 `TickerMode` + `InheritedWidget` 做可见性门控来兼顾两者，
      // 但**真机实测无效**，且该方案的单元测试无法判别（反向验证时假通过）。
      // 因此改用最直接、与 H5 一致的方式：切页即重建。
      //
      // 代价：切回某页会重新拉取数据、丢失滚动位置。这与 H5 行为相同，
      // 维护者已确认接受。
      body: switch (_index) {
        0 => HomePage(client: widget.client),
        1 => InsightsPage(client: widget.client),
        2 => HistoryPage(client: widget.client),
        3 => GroupsPage(client: widget.client),
        4 => AssistantPage(client: widget.client),
        _ => SettingsPage(
            client: widget.client,
            onLoggedOut: widget.onLoggedOut,
            // 「管理数据来源」跳到「群聊」页（H5 的 goGroups）。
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
  const TabSpec(this.key, this.label, this.icon, this.color);

  /// 语义键。用于按名字切换 tab（如设置页的「管理数据来源」跳到群聊），
  /// 避免调用方硬编码下标——下标会随 tab 增删而失效。
  final String key;
  final String label;
  final IconData icon;
  final Color color;
}

/// 底栏。主题色短标记 + 轻微上移，对应 H5 `.tab-item.active::before`。
/// 底部导航栏。命名为 NmTabBar 以避免与 Material 的 `TabBar` 冲突。
/// 对测试公开，使布局契约可被直接断言（见 tabbar_layout_test.dart）。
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
    return Container(
      // 测试用 key：用于断言底栏确实贴底、且只有一行的厚度。
      key: const ValueKey('nm-tabbar'),
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF), // rgba(255,255,255,0.95)
        border: Border(top: BorderSide(color: NmTokens.divider)),
        boxShadow: [BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, -6), blurRadius: 22)],
      ),
      child: SafeArea(
        top: false,
        // heightFactor: 1 是关键。`Scaffold.bottomNavigationBar` 给的是宽松的
        // 高度约束，而裸 `Center` 会撑满可用高度——于是底栏占满整屏、图标被
        // 垂直居中，表现为"导航栏跑到屏幕中间、上下都是白底"。
        // 加 heightFactor 后 Center 只占子组件的实际高度。
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: NmTokens.pageMaxWidth),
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
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.spec, required this.active, required this.onTap});

  final TabSpec spec;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? spec.color : NmTokens.textMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        child: AnimatedContainer(
          duration: NmTokens.motionBase,
          curve: NmTokens.motionCurve,
          constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          decoration: BoxDecoration(
            color: active ? spec.color.withValues(alpha: 0.09) : Colors.transparent,
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: NmTokens.motionFast,
                curve: NmTokens.motionCurve,
                width: active ? 22 : 0,
                height: 3,
                margin: EdgeInsets.only(bottom: active ? 4 : 7),
                decoration: BoxDecoration(
                  color: spec.color,
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                ),
              ),
              Icon(spec.icon, size: 20, color: color),
              const SizedBox(height: 2),
              Text(spec.label, style: TextStyle(fontSize: 10.5, fontWeight: active ? FontWeight.w600 : FontWeight.w400, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
