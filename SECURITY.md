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
  - 如需经由公网访问自托管实例，请务必在前端部署 TLS/HTTPS 反向代理、配置内网/VPN 或 IP 白名单访问控制。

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
