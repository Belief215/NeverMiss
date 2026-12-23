# 应用图标占位说明（Icon Provenance）

本目录下及 iOS `AppIcon.appiconset` 中的全部 21 张应用图标 PNG 均为**程序生成的开源占位图**（深蓝底色 `#1E3A5F` + 白色几何字母标 `NM`，由 Python/Pillow 几何路径脚本按原尺寸重新生成），版权归属本项目并随仓库以 **Apache-2.0** 协议自由再分发。

包含文件：
- Android（6 张）：`mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`、`drawable/ic_launcher_foreground.png`
- iOS（15 张）：`mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-*.png`

注：`launch_background.xml` 与 iOS `LaunchImage` 启动图占位保持原样；正式发布应用前，请替换为自有品牌视觉图标。
