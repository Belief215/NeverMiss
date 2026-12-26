import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用级设备偏好（外观主题与默认启动页）。
///
/// 独立于账号与服务器：外观主题在登录页也需即时生效，默认启动页用于决定
/// 进入工作台时默认落点的 Tab。
class AppPreferences {
  AppPreferences._();

  static const String themeModeKey = 'nevermiss:app:theme_mode';
  static const String defaultTabKey = 'nevermiss:app:default_tab';

  static const List<({String key, String label})> startupTabs = [
    (key: 'home', label: '首页'),
    (key: 'insights', label: 'AI洞察'),
    (key: 'history', label: '历史'),
    (key: 'groups', label: '群聊'),
    (key: 'assistant', label: '助理'),
  ];

  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  static String _defaultTab = 'home';
  static String get defaultTab => _defaultTab;

  static ThemeMode get themeMode => themeModeNotifier.value;

  static Future<void> warmUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      themeModeNotifier.value = _decodeThemeMode(prefs.getString(themeModeKey));
      final savedTab = prefs.getString(defaultTabKey);
      _defaultTab = _isValidTab(savedTab) ? savedTab! : 'home';
    } catch (_) {
      themeModeNotifier.value = ThemeMode.system;
      _defaultTab = 'home';
    }
  }

  static Future<bool> setThemeMode(ThemeMode mode) async {
    final previous = themeModeNotifier.value;
    themeModeNotifier.value = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(themeModeKey, _encodeThemeMode(mode));
    } catch (_) {
      themeModeNotifier.value = previous;
      return false;
    }
  }

  static Future<bool> setDefaultTab(String tabKey) async {
    if (!_isValidTab(tabKey)) return false;
    final previous = _defaultTab;
    _defaultTab = tabKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(defaultTabKey, tabKey);
    } catch (_) {
      _defaultTab = previous;
      return false;
    }
  }

  static String themeModeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => '跟随系统',
        ThemeMode.light => '浅色',
        ThemeMode.dark => '深色',
      };

  static String tabLabel(String key) {
    for (final item in startupTabs) {
      if (item.key == key) return item.label;
    }
    return '首页';
  }

  static void resetMemory() {
    themeModeNotifier.value = ThemeMode.system;
    _defaultTab = 'home';
  }

  static bool _isValidTab(String? key) =>
      key != null && startupTabs.any((t) => t.key == key);

  static ThemeMode _decodeThemeMode(String? raw) => switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static String _encodeThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
}
