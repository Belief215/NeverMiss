# NeverMiss Mobile（Flutter 移动工作台）

`mobile` 是 NeverMiss（智群闪醒）的跨平台移动客户端，基于 Flutter 构建，使用 `dio` 通信、`provider` 管理状态、`shared_preferences` 持久化本地偏好与登录态。

## 功能概览

- **账号登录与会话管理**：开源自托管手机号 + 密码登录、JWT 令牌持久化、401 令牌过期自动清理登出、App 内自托管服务器地址配置与切服状态隔离。
- **任务与日程工作台**：浏览、筛选和跟进从飞书及通用 Webhook 群聊来源提取的任务与截止事项。
- **群聊洞察与每日简报**：查看群组统计概览（已分析消息真实口径）、待办优先级分布和每日 AI 简报。
- **AI 助理与文档协作**：流式对话检索群聊上下文、查看与处理文档素材。
- **应用设置与主题偏好**：管理服务器地址、连接状态、按服务器与账号双维度隔离的本机阅读偏好与下载位置。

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

### 3. 配置服务器地址（App 内修改 / 编译期默认值）

App 默认回退地址为 `http://127.0.0.1:8080`（可通过编译参数 `--dart-define=NM_API_BASE_URL=...` 预设默认地址）。连接到局域网、Tailscale 或公网 HTTPS 自托管后端时，**推荐直接在 App 内修改，无需重新编译安装包**：

- **未登录时**：点击登录页下方的**「服务器地址」**卡片（完整展示当前 `scheme://host[:port]` 及 `默认`/`自定义`、`明文 http` 标识）即可修改。
- **已登录时**：进入**设置 →「服务器连接」→「服务器地址」**修改；切换至不同服务器前会二次确认，确认后按防崩溃窗口顺序取消在途请求/SSE/下载、清空旧服登录态与本机页面缓存（按 `origin 哈希 + accountId` 隔离偏好），保存新地址并退回登录页。保存等价同地址不退出登录；点击**「恢复默认」**会恢复编译期默认地址（若 origin 变化同样按切服处理）。
- **测试连接**：弹窗内「测试连接」按钮使用独立短超时客户端探测 `GET <origin>/actuator/health`，**不携带 `Authorization` 或 `Cookie`**、禁用重定向并限制响应体 `<= 64 KB`，仅在 HTTP `200` 且 `status == "UP"` 时提示「已连通」且**不会自动保存**；测试未通过时允许带警告二次确认后保存。

#### 地址格式与安全护栏（方案 A：代码级护栏版）

- 仅接受服务器根地址 `scheme://host[:port]`，**不支持子路径反向代理**（如 `https://example.com/nevermiss`），且拒绝 `userInfo`、`query`、`fragment`。
- **`https://`**：允许任意合法公网/内网主机，**不提供忽略 TLS 证书错误选项**。
- **`http://` 明文白名单**：仅允许 `localhost` 及本机/私网 IP 字面量（`127.0.0.1`、`::1`、`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`、`100.64.0.0/10`、`fc00::/7`）；**公网 IP、公网域名以及非 IP 局域网主机名（如 `*.local`、`nas.lan`、`minio`）走 `http://` 一律拒绝**且无绕过开关。
- **MinIO 文件下载已知边界**：所有文件下载链接同样过上述出站护栏；配置好 API 服务器地址只保证接口与 AI 对话连通，下载文件还要求后端 `MINIO_ENDPOINT` 签发的预签名地址对手机直连可达且满足协议要求（详见根目录 [`SECURITY.md`](../SECURITY.md)）。

如需在构建或调试时预设默认地址，仍可传入 `--dart-define`：

```bash
flutter run --dart-define=NM_API_BASE_URL=https://api.example.com
```

## 测试

### 单元测试与组件测试

不依赖外部后端，可直接运行：

```bash
flutter test
```

### 端到端集成测试（`integration_test`）

`integration_test/` 下的用例会连接真实后端并执行完整交互链路：

1. 启动本机后端（`http://127.0.0.1:8080`，Flyway 自动完成建表），并确保已通过 `dev` profile / Docker Compose 开发种子或手工执行 `backend/nevermiss-admin/seed-demo.sql` 导入合成测试账号 `13800138000`（本地开发口令 `NeverMiss123!`）。
2. 默认测试账号与口令由 [`integration_test/support/test_account.dart`](./integration_test/support/test_account.dart) 提供（`13800138000` / `NeverMiss123!`）；如需覆盖，传入 `--dart-define=NM_TEST_MOBILE=...` 与 `--dart-define=NM_TEST_PASSWORD=...`：

```bash
flutter test integration_test/login_flow_test.dart \
  -d <device-id> \
  --dart-define=NM_API_BASE_URL=http://127.0.0.1:8080 \
  --dart-define=NM_TEST_MOBILE=13800138000 \
  --dart-define=NM_TEST_PASSWORD=NeverMiss123!
```

## Release 签名说明

- 本仓库**不包含**任何 keystore、签名证书或 `key.properties` 文件（均已在根 `.gitignore` 忽略）。
- `android/app/build.gradle.kts` 已**禁用 Release 静默回退 debug 签名**：执行 `flutter build apk --release` 或 `flutter build appbundle --release` 时，必须提供外部正式签名配置，否则构建将显式报错阻断（不影响 `debug` 调试与 `flutter test`）。
- 外部签名配置支持以下两种方式（优先读取 `key.properties`）：
  1. 复制 [`android/key.properties.example`](./android/key.properties.example) 为 `android/key.properties` 并填入真实 `storeFile` / `storePassword` / `keyAlias` / `keyPassword`；
  2. 或在构建环境中注入环境变量 `NEVERMISS_KEYSTORE_PATH`、`NEVERMISS_KEYSTORE_PASSWORD`、`NEVERMISS_KEY_ALIAS`、`NEVERMISS_KEY_PASSWORD`。

## 正式应用图标说明

Android（API 26+ 自适应三层矢量 `background` / `foreground` / `monochrome`、Android 12+ 钴蓝启动过渡与传统方/圆位图）及 iOS 全 15 尺寸不透明 RGB 图标均为本项目原创钴蓝 `N + ✦` 正式品牌视觉资产（详见 [`ICON_PROVENANCE.md`](./android/app/src/main/res/ICON_PROVENANCE.md) 与 [`m4_2c_icon_spec_sheet.png`](./design-system-preview/m4_2c_icon_spec_sheet.png)），以 Apache-2.0 协议随仓库发布。

## License

Apache-2.0
