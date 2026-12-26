# Changelog

All notable changes to **NeverMiss（智群闪醒）** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **移动端 App 内服务器地址配置（PR #20, #21）**：
  - 新增设备级持久化存储 `ServerConfigStore`、规范化与安全护栏 `ServerUrlValidator`、独立无凭据短超时健康探针 `ServerHealthChecker`（`NmClient.checkHealth`，响应体限 64 KB、禁重定向、仅认 `200` + `status == "UP"`）。
  - 新增登录页轻量服务器地址入口、设置页「服务器连接」面板及复用配置弹窗 `NmServerDialog`（支持实时校验、非本机 `http://` 安全提示、「测试连接」仅提示「已连通」不自动保存、测试失败带警告保存、「恢复默认」与已登录切服二次确认）。
  - 新增 `ServerSwitchCoordinator` 防崩溃窗口切服协调器（取消在途 HTTP/SSE/下载 → 清理旧 JWT / `PageCache.clearAll()` / 图片缓存 / 内存偏好 → 持久化新 origin → 切换 `baseUrl` → 回登录页，持久化失败自动回滚；同 origin 保存不退出登录）。

### Security
- **移动端方案 A 全出站明文护栏与跨服命名空间隔离（PR #20, #21）**：
  - `NmClient.request()`、SSE `NmClient.stream()`、`DownloadService.download()` 与 `checkHealth()` 统一过 `ServerUrlValidator` 且强制 `followRedirects: false` 拦截 `3xx`；公网与非 IP 主机名（含 `*.local`/`nas.lan`/`minio`）走 `http://` 一律拒绝且无绕过开关，绝不提供忽略 TLS 证书错误选项。
  - Android 新增 `network_security_config.xml`（`base-config cleartextTrafficPermitted="true"` 配合 App 层全出站强护栏兼容私网/Tailscale CIDR），iOS `Info.plist` 启用 `NSAllowsLocalNetworking=true`（禁用 `NSAllowsArbitraryLoads`）。
  - `PreferencesStore` 与 `DownloadPreferencesStore` 升级为 `origin 哈希 + accountId` 双维度命名空间（`v2`），默认服首次缺失 `v2` 时一次性回退读取并迁移清理旧 `v1` 键，实现存量升级零丢失、不掉登录与跨服隔离。

## [0.1.0] - 2026-12-25

NeverMiss 首个**开源自托管（Self-Hosted）**正式候选版本，打通「飞书 + 通用 Webhook 双消息源 → Redis Stream → MySQL → Python AI（DeepSeek / OpenAI 兼容）→ Flutter 移动工作台 + 流式助理 + 文档生成」完整闭环，并完成发布前安全止血、移动端视觉/体验统一与三端自动化测试基线。

### Added
- **通用 Webhook 入站地基与多源解耦（M5 / PR #14）**：
  - 引入平台无关入站管线 `InboundMessageAdapter<T>`、`NormalizedInboundMessage` 与统一 Redis Stream（`nevermiss:inbound:stream`），同时保留历史 `feishu:message:stream` 只读兼容排空消费。
  - 新增 Webhook 来源管理 API（`POST/GET /group-sources/webhooks`、宽限期双密钥平滑轮换、状态启停联动）与外部投递端点 `POST /webhooks/inbound/{sourceKey}`（HMAC-SHA256 常量时间验签 + 时间戳防重放）。
  - 抽象 `PlatformResourceDownloader` / `PlatformResourceDownloaderRegistry`，解耦对象存储路径前缀与飞书下载实现。
- **Calm Signal Workbench 设计系统与正式应用图标（M4 / PR #10–#13）**：
  - 建立 `ThemeExtension<NmColors>` Light-first 视觉体系，统一首页、AI 洞察、历史、群聊、助理、设置与登录页交互及 `NmBottomSheet` / `NmDialog` / `NmContextMenu` / `NmSwipeAction` / `NmEdgeSwipeBack` 手势与窗口规范。
  - 落地原创钴蓝 `N + ✦` 正式品牌应用图标（Android API 26+ 自适应/单色矢量、Android 12+ 启动过渡、全档位位图与 iOS 15 尺寸不透明图标）。
- **数据库迁移与一键自托管编排（M2–M3 / PR #4, #5, #9）**：
  - 落地 `docker-compose.yml`（MySQL 8.0 + Redis 7 + MinIO + Python AI + Java 后端）一键本地部署编排。
  - 接入 Flyway 11.7.2 管理纯结构增量迁移（`V1` 基线锁定 16 张表、`V2` Webhook 表、`V3` 密钥密文扩列、`V4` 账号密码哈希列），支持存量库 `baseline-on-migrate=true` 无损接入；开发演示账号种子独立为 `DevDemoSeedRunner`（不污染 `flyway_schema_history`）。
  - 建立三端并行 GitHub Actions CI（Backend Maven Test / Mobile Flutter Analyze & Test / AI Service Python Unittest）。
- **开源发布门面与安全治理文档（T6）**：
  - 新增 `SECURITY.md`、`CHANGELOG.md`、纯合成演示截图（`assets/screenshots/`）与 `mobile/android/key.properties.example`。

### Security
- **P0 安全止血（T1 / PR #15）**：
  - `/api/admin/ai/dlq/**` 移出普通用户 JWT 访问范围，纳入 `ServiceTokenFilter` + `ROLE_SERVICE_ADMIN` 保护。
  - 修复 `MarkdownSummaryController` 跨群组/跨租户 IDOR 越权漏洞。
  - 默认禁用 MyBatis-Plus `StdOutImpl`（改为 `NoLoggingImpl`）并对密钥字段标注 `@ToString(exclude = ...)`，杜绝明文密钥打印到 stdout 日志。
  - 关闭遗留未鉴权 `/ws/**`、`/app/**`、`/topic/**`、`/group/**` 路由放行。
- **Webhook 静态加密与抗滥用加固（T2 / PR #16）**：
  - 新增 Flyway `V3`（`varchar(512)`）与 `WebhookSecretCipher`（AES-256-GCM 随机 96-bit IV + 128-bit Tag，`enc:v1:` 前缀），严格 Fail-closed 校验主密钥 `NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`，兼容存量行并在轮换时自动升级密文。
  - 重写 `WebhookInboundController` 为流式前置限长读取（`Content-Length` 0 字节快速拒收 + 8KB 分片有界读取中断），覆盖 `chunked` 请求并返回 HTTP `413`。
  - 明确关闭未成立的 Webhook 附件自动下载链路（`image`/`file`/`folder` 返回 HTTP `400`），且 `FileSyncJob` 按已注册平台下载器过滤拉取，彻底消除队头阻塞。
- **登录鉴权与 Android Release 外部签名（T3 / PR #17）**：
  - 新增 Flyway `V4`（`sys_account.password_hash`）与 BCrypt 密码校验，免密演示开关（`NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED`）全线默认关闭；所有鉴权失败统一返回 HTTP `401`（`手机号或密码错误`）并配恒定耗时占位校验防枚举。
  - 新增 `AuthLoginRateLimiter` 对端 IP + 手机号双维度限流（Redis 优先、无 Redis 自动降级本地固定窗口），超限返回 HTTP `429` + `Retry-After`。
  - `mobile/android/app/build.gradle.kts` 移除 `release` 回退 `debug` 签名，强制读取外部 `key.properties` 或 `NEVERMISS_KEYSTORE_*` 环境变量，缺配置直接阻断 Release 构建。

### Fixed
- **首屏与移动端体验修正（T4 & T6 / PR #17, #18）**：
  - 修正 `GET /insight/stats` 中 `processedMessageCount` 口径为 `raw_message.processed = 2`（命中 `idx_group_status` 索引），并解除移动端跨天高优数误拦截。
  - 修复 `NmEdgeSwipeBack` 回弹动画 listener 累积泄漏。
  - 修复洞察详情抽屉归档接口失败时仍误关抽屉的问题。
  - 新增 `NmClient` 全局 401 自动清理登录态并回退 `LoginPage`（含并发与陈旧令牌去重）。
  - 隐藏群聊页未接通前端流程的「添加来源」占位死按钮；清理无用空文件 `TaskController.java`；替换旧版含个人测试账号信息的实机预览截图为纯合成演示素材。

### Known Boundaries (Planned for V1.1+)
- 本版本定位开源自托管，不包含公网多用户自助注册 / 短信验证码 / 找回密码体系。
- 通用 Webhook 附件自动下载链路尚未开放（当前仅支持 `text` 消息）。
- 后端热点列表 N+1 批量聚合查询、Redis Stream PEL 巡检回收、AI 客户端连接池复用等性能优化项（T5）延后至 V1.1。
