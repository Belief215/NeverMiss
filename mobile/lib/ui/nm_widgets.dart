/// 通用基础 UI 组件统一导出入口。
///
/// 按职责拆分为页面骨架（`nm_page_chrome`）、基础控件（`nm_controls`）、
/// 反馈装饰（`nm_feedback`）、手势系统（`nm_gestures`）、弹窗（`nm_dialog`）
/// 与全局主题（`nm_theme`），保持既有 `import '.../ui/nm_widgets.dart'` 零改动兼容。
library;

export 'nm_controls.dart';
export 'nm_dialog.dart';
export 'nm_feedback.dart';
export 'nm_gestures.dart';
export 'nm_page_chrome.dart';
export 'nm_theme.dart';
