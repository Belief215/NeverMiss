# NeverMiss Mobile（Flutter 移动工作台）

`mobile` 是 NeverMiss（智群闪醒）的跨平台移动客户端，基于 Flutter 构建，使用 `dio` 通信、`provider` 管理状态、`shared_preferences` 持久化本地偏好与登录态。

## 功能概览

- **账号登录与会话管理**：手机号登录、JWT 令牌持久化与退出登录。
- **任务与日程工作台**：浏览、筛选和跟进从飞书群聊提取的任务与截止事项。
- **群聊洞察与每日简报**：查看群组统计概览、待办优先级分布和每日 AI 简报。
- **AI 助理与文档协作**：流式对话检索群聊上下文、查看与处理文档素材。
- **应用设置与主题偏好**：管理连接状态、外观与基础设置。

## 设计系统

六页共用的色彩、排版、间距、圆角与组件规范见 [`DESIGN_SYSTEM.md`](./DESIGN_SYSTEM.md)（Light-first + Dark-ready `ThemeExtension<NmColors>` 架构）。

## 本地开发

### 1. 安装依赖

```bash
flutter pub get
```

### 2. 启动调试（推荐）

Android 模拟器或 USB 真机推荐使用仓库自带脚本启动：

```bash
./tool/dev-run.sh
# 指定设备（设备 ID 通过 flutter devices 查看）
./tool/dev-run.sh <device-id>
```

脚本会自动清理干扰本机回环的代理环境变量，并为 Android 设备配置 `adb reverse tcp:8080 tcp:8080`，使 App 默认请求 `http://127.0.0.1:8080` 即可直达本机后端。更多说明见 [`tool/README.md`](./tool/README.md)。

### 3. 覆盖后端地址

App 默认后端地址为 `http://127.0.0.1:8080`。如需指向局域网或自定义端口，可在运行或构建时通过 `--dart-define` 覆盖：

```bash
flutter run --dart-define=NM_API_BASE_URL=http://127.0.0.1:8080
```

## 测试

### 单元测试与组件测试

不依赖外部后端，可直接运行：

```bash
flutter test
```

### 端到端集成测试（`integration_test`）

`integration_test/` 下的用例会连接真实后端并执行完整交互链路：

1. 启动本机后端（`http://127.0.0.1:8080`，Flyway 自动完成建表），并确保已通过 `dev` profile / Docker Compose 开发种子或手工执行 `backend/nevermiss-admin/seed-demo.sql` 导入合成测试账号 `13800138000`。
2. 默认测试手机号由 [`integration_test/support/test_account.dart`](./integration_test/support/test_account.dart) 提供，默认值为 `13800138000`；如需覆盖，传入 `--dart-define=NM_TEST_MOBILE=<合成测试号>`：

```bash
flutter test integration_test/login_flow_test.dart \
  -d <device-id> \
  --dart-define=NM_API_BASE_URL=http://127.0.0.1:8080 \
  --dart-define=NM_TEST_MOBILE=13800138000
```

## Release 签名说明

- 本仓库**不包含**任何 keystore、签名证书或 `key.properties` 文件。
- 当前 `android/app/build.gradle.kts` 中 `release` 构建类型暂复用 `debug` 签名配置以便本地验证打包。
- 正式发布前，请自行生成签名证书并在本地配置 `key.properties`（切勿提交至版本库）。

## 应用图标占位说明

当前 Android（`android/app/src/main/res/mipmap-*/ic_launcher.png`、`drawable/ic_launcher_foreground.png`）与 iOS（`ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-*.png`）共 21 张应用图标均为程序生成的纯色字母标（`NM`）开源占位图（详见 [`android/app/src/main/res/ICON_PROVENANCE.md`](./android/app/src/main/res/ICON_PROVENANCE.md)）。启动图占位配置保持不变。正式发版前请替换为自有品牌图标。

## License

Apache-2.0
