# NeverMiss 正式应用图标说明（Icon Provenance）

本目录下及 iOS `AppIcon.appiconset` 中的全部正式应用图标资源（M4-2c）均由本项目原创矢量母版确定性生成，与 `mobile/DESIGN_SYSTEM.md`（Calm Signal Workbench · 单一品牌钴蓝 `#2563EB`）完全一致，版权归属本项目并随仓库以 **Apache-2.0** 协议自由再分发。

## 视觉规范
- **背景层**：NeverMiss 品牌钴蓝对角渐变（`#3B82F6` → `#2563EB` → `#1A3594`），左上微光与右下深邃过渡，在浅色/深色系统壁纸下均具清晰轮廓。
- **前景标志**：白色立体折带字母 `N` + 右上角 4 点 AI 信号星芒（`✦`），表达「NeverMiss · 捕捉关键信号，永不错过」。全部图形严格收束在 Android `108dp` 画布的 `66dp` 安全圆内（最大径向半径 `~27.8dp < 33dp`），在圆形、圆角矩形、超椭圆（ColorOS / iOS）与水滴蒙版下均不裁切。
- **单色层**：遵循 Android 13+ Material You 规范的单色纯白矢量剪影，自动响应系统主题色取色。
- **矢量母版**：[`mobile/design-system-preview/nevermiss_app_icon_master.svg`](../../../../../../design-system-preview/nevermiss_app_icon_master.svg)（未纳入 `pubspec.yaml` 资源列表，不增加安装包体积）。

## 资源清单
- **Android 自适应图标（API 26+）**：
  - `mipmap-anydpi-v26/ic_launcher.xml`、`mipmap-anydpi-v26/ic_launcher_round.xml`
  - `drawable-v24/ic_launcher_background.xml`（钴蓝多层次矢量渐变背景）
  - `drawable-v24/ic_launcher_foreground_vector.xml`（`N + ✦` 矢量前景）
  - `drawable-v24/ic_launcher_monochrome.xml`（Android 13+ 单色主题矢量）
- **Android 12+ 启动过渡（API 31+）**：
  - `values-v31/styles.xml`（浅色钴蓝底 `#2563EB` + 白色前景矢量，避免默认白底导致白标隐形）
  - `values-night-v31/styles.xml`（深色深钴蓝底 `#172E7C` + 白色前景矢量）
- **Android 传统与兼容位图（11 张）**：
  - `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`（48/72/96/144/192px 超椭圆 RGBA）
  - `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_round.png`（48/72/96/144/192px 圆形 RGBA）
  - `drawable/ic_launcher_foreground.png`（432×432px 透明前景 RGBA）
- **iOS 全尺寸图标（15 张，不透明 RGB 无 Alpha 通道，符合 App Store 规范）**：
  - `mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-*.png`（20/29/40/60/76/83.5/1024pt 全倍图）
