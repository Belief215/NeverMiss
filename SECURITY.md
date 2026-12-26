# Security Policy

## 部署定位与适用边界（v0.1.0）

NeverMiss（智群闪醒）`v0.1.0` 明确定位为**开源自托管（个人 / 小团队内网或受控私有环境）**工作台，而非开箱即用的公网多租户 SaaS 平台：

- **默认安全基线（Fail-closed）**：
  - `POST /auth/mobile/login` 默认要求 BCrypt 密码校验（`sys_account.password_hash`），免密演示开关（`NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED`）默认严格为 `false`，所有鉴权失败统一返回 HTTP `401` 防账号枚举，并开启对端 IP + 手机号双维度限流（超限返回 HTTP `429` + `Retry-After`）。
  - 通用 Webhook 入站端点（`POST /webhooks/inbound/{sourceKey}`）执行前置流式限长拦截（超限返回 HTTP `413`）与常量时间 HMAC-SHA256 防重放验签；签名密钥经 AES-256-GCM 静态加密落库（`NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`）。
  - Java 后端与 Python AI 服务间通信以及运维死信接口（`/internal/**`、`/api/admin/**`）强制校验共享令牌 `X-Service-Token`，普通用户 JWT 无法越权访问。
  - MyBatis-Plus 控制台 SQL 明文日志默认关闭（`NoLoggingImpl`）；Actuator 默认仅暴露 `health`/`info`；Swagger/OpenAPI 生产环境默认关闭；CORS 禁止通配符 `*`。
  - Android Release 构建禁用 debug 签名回退，强制使用外部 keystore（`key.properties` 或 `NEVERMISS_KEYSTORE_*` 环境变量）。
- **当前明确的非目标与已知边界**：
  - 不内置公网多用户自助注册、短信 OTP 验证码、邮箱验证与找回密码体系；账号与密码哈希由自托管管理员直接维护。
  - 通用 Webhook 当前仅支持 `text` 文本消息，外部附件自动下载链路尚未开放（传入 `image`/`file`/`folder` 将返回 HTTP `400`）。
  - 移动端暂不支持子路径反向代理（须部署在根 origin `scheme://host[:port]`），且文件下载依赖后端 `MINIO_ENDPOINT` 签发的预签名地址对手机可达（后端文件流代理规划在 V1.1）。
  - 如需经由公网访问自托管实例，请务必在前端部署 TLS/HTTPS 反向代理、配置内网/VPN 或 IP 白名单访问控制。

## 移动端服务器地址配置与出站安全模型（方案 A：代码级护栏版）

移动端支持在 App 内（登录页 / 设置页）直接配置自托管服务器地址，同时通过**方案 A（代码级护栏版）**防止公网凭据明文传输或出站绕过：

### 1. Android 与 iOS 平台层配置的取舍与理由

- **Android（`base-config` 放行 + App 层全出站强拦截）**：Android 的 `network_security_config.xml` `<domain-config>` 语法**不支持 CIDR 网段白名单**，无法在 XML 中仅放行 `192.168.0.0/16`、`10.0.0.0/8`、`172.16.0.0/12`、`100.64.0.0/10`（Tailscale/CGNAT）与 `fc00::/7`。为兼顾局域网 / NAS / Tailscale 自托管用户的开箱可用性，[`mobile/android/app/src/main/res/xml/network_security_config.xml`](./mobile/android/app/src/main/res/xml/network_security_config.xml) 在系统层配置 `<base-config cleartextTrafficPermitted="true" />`（于 `AndroidManifest.xml` 中引用），**将全部明文安全边界收口到 App 层全出站护栏中强制执行**，确保不存在系统层放开后公网明文被静默放行的问题。
- **iOS（仅放行本地网络，严禁全量降级）**：[`mobile/ios/Runner/Info.plist`](./mobile/ios/Runner/Info.plist) 在 `NSAppTransportSecurity` 中启用 `NSAllowsLocalNetworking=true`（及 `localhost` / `127.0.0.1` 例外），**明确禁止配置 `NSAllowsArbitraryLoads`**，与 App 层护栏形成双层约束。

### 2. App 层全出站强制护栏（无任何覆盖/绕过开关）

配置保存（`ServerConfigStore`）、业务请求（`NmClient.request()`）、SSE 流式对话（`NmClient.stream()`）、文件下载（`DownloadService.download()`）与手动健康检查（`NmClient.checkHealth()`）**全部共用同一套 `ServerUrlValidator`**：

- **公网 `http://` 一律拒绝**：任何公网域名或公网 IP 走明文 `http://` 均在发包前直接拦截，不提供「强行继续 / 忽略风险」绕过选项；公网部署必须使用 `https://`。
- **非 IP 主机名明文不放行**：明文 `http://` 白名单严格限定为 `localhost` 以及固定本机/私网 IP 字面量——`127.0.0.1`、`::1`、RFC1918（`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`）、Tailscale/CGNAT（`100.64.0.0/10`）与 IPv6 ULA（`fc00::/7`）。局域网内非 IP 主机名（含 `*.local`、`nas.lan`、`minio` 等容器名/mDNS 名）、`0.0.0.0`、链路本地（`169.254/16`、`fe80::/10`）、组播、保留段、IPv4 映射 IPv6（`::ffff:*`）以及八进制/短格式/整数 IP 绕过走 `http://` **一律拒绝**；若局域网希望使用域名，请配置有效 `https://` 证书。
- **暂不支持子路径反向代理**：服务器地址仅接受根 origin（`scheme://host[:port]`），自动规范化小写、去默认端口、去 FQDN 尾点与 IPv6 压缩，拒绝非根 `path`、`userInfo`（`@`）、`query`、`fragment`。
- **绝不提供忽略 TLS 证书错误选项**：全代码库不配置 `badCertificateCallback`，自签名/过期/域名不匹配证书将被系统 TLS 栈直接拦截。
- **禁止重定向降级与凭据外泄**：全部出站请求、SSE、文件下载与健康探活均强制 `followRedirects: false` 并拒绝 `3xx` 重定向；手动「测试连接」（`GET <origin>/actuator/health`）使用独立短超时客户端，**绝不附带 `Authorization` 或 `Cookie`**，流式响应体上限 `64 KB`，仅认 HTTP `200` + JSON `status == "UP"`。
- **切服会话与本机存储隔离**：切服时严格先取消在途请求/SSE/下载并重建会话 `CancelToken`，再清理旧 JWT、`PageCache`、图片缓存与内存偏好，随后持久化新 origin 并切换 `baseUrl` 退回登录页（持久化失败自动回滚）；展示偏好与下载位置偏好按 `SHA-256(origin) + accountId` 双维度命名空间隔离。
- **MinIO 文件下载边界**：预签名下载链接同样过 `DownloadService.download()` 的全出站护栏；Compose 默认内部地址 `http://minio:9000` 属于非 IP 容器名且不对手机可达，需确保 `MINIO_ENDPOINT` 对手机直连可达并满足上述协议规则（后端代理下载规划在 V1.1）。

## 自托管部署安全核对清单

在非本机环境启动前，请逐项确认：

1. **替换全部默认凭据**：切勿直接沿用 `.env.example` 中的本地开发占位值，必须使用高强度随机值替换 `MYSQL_PASSWORD`、`MYSQL_ROOT_PASSWORD`、`MINIO_ROOT_PASSWORD`、`NEVERMISS_JWT_SECRET`（≥32 字节）、`NEVERMISS_SERVICE_TOKEN` 与 `NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`（≥32 字符）。
2. **关闭开发演示种子并清理演示账号**：设置 `NEVERMISS_DEV_SEED_ENABLED=false`（生产默认即 `false`），若数据库中曾写入演示账号 `13800138000` 请手动执行 `DELETE` 移除。
3. **保持免密演示开关关闭**：确认 `NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED=false` 且 `NEVERMISS_AUTH_RATE_LIMIT_ENABLED=true`。
4. **收紧 CORS 与暴露面**：将 `NEVERMISS_CORS_ALLOWED_ORIGINS` 显式设为可信前端域名，保持 `SPRING_PROFILES_ACTIVE=prod`（或留空默认安全基线），勿向公网暴露 MySQL / Redis / MinIO / AI 8000 端口。
5. **保护本地凭据文件**：确保 `application.yml`、`.env`、`mobile/android/key.properties` 与 `*.jks` / `*.keystore` 仅存于受控本地或密钥管理系统中，切勿提交至 Git。

## 支持的版本

| Version | Supported |
| --- | --- |
| `0.1.x` | Yes |
| `< 0.1.0` | No |

## 漏洞披露方式

如发现安全漏洞，请**不要**在公开 Issue 或 PR 中直接披露可利用细节，请通过以下渠道私密反馈：

- 优先使用 GitHub 仓库的 **Security Advisories（Report a vulnerability）** 功能提交私密报告；
- 请附上复现步骤、影响范围（后端 / 移动端 / AI 服务 / 部署配置）与建议修复方向（如有）。

维护者将在收到报告后尽快确认影响范围、评估修复排期并在发布补丁后同步致谢。
