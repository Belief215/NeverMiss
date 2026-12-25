# nevermiss-admin

`nevermiss-admin` 是 NeverMiss（智群闪醒，`v0.1.0` 开源自托管版）的 Java 后端服务。项目以**通用 Webhook 为入站地基、飞书等第三方平台为适配对象**，将多源群聊消息经 Redis Stream 解耦落库，再通过受控批次调度 Python AI 服务提炼任务、日程、文件与每日简报，并向移动端提供 JWT 鉴权 API 与文档生成/转换能力。

## 技术栈

- Java 21
- Spring Boot 3.5.7
- Flyway 11.7.2（`V1`–`V4` 增量迁移）
- MyBatis-Plus
- MySQL 8.0+
- Redis 7 / Redisson
- Spring Security（JWT + `X-Service-Token` + BCrypt）
- Feishu OpenAPI SDK
- MinIO 对象存储

## 核心能力

- 统一多源消息入站（飞书长连接 + 通用 HMAC-SHA256 Webhook，支持 AES-256-GCM 密钥静态加密与宽限期轮换）
- 通过统一 Redis Stream（`nevermiss:inbound:stream`）解耦落库与 L1 过滤去重
- 受控 AI 批次状态机（租约、重试与死信队列恢复）调度 Python AI 服务
- 存储 AI 结构化提取结果（`extracted_item`）与每日简报（`user_ai_daily_summary`）
- 提供密码登录（默认关闭免密、统一 401 防枚举、IP+手机号 429 限流）、洞察统计、分页查询与助理只读内部工具接口

## 模块图

```mermaid
flowchart LR
    A1[Feishu OpenAPI 长连接] --> B1[FeishuMessageAdapter]
    A2[External Webhook POST] --> B2[WebhookInboundController<br/>前置限长413 + HMAC验签]
    B1 --> C[Redis Stream<br/>nevermiss:inbound:stream]
    B2 --> C

    C --> D[InboundMessageConsumer<br/>L1过滤 / 幂等落库]
    D --> E[(MySQL<br/>raw_message)]
    B1 --> F[(MySQL<br/>sys_account / sys_user / sys_group)]
    B2 --> F

    E --> G[AiTaskDispatchJob<br/>受控批次调度]
    G --> H[AiHttpClientServiceImpl<br/>X-Service-Token 双向鉴权]
    H --> I[Python AI Service<br/>127.0.0.1:8000]
    I --> H
    H --> J[(MySQL<br/>extracted_item / ai_batch)]

    K[Mobile / Admin APIs] --> L[GroupServiceImpl / AuthController]
    L --> F
    L --> E
    L --> J

    O[SecurityConfig / ServiceTokenFilter / AuthLoginRateLimiter] -.安全基线.-> K
    P[AiThreadPoolConfig] -.异步线程池.-> H
```

## 主业务时序图

```mermaid
sequenceDiagram
    participant FS as Feishu
    participant FM as FeishuMessageServiceImpl
    participant RS as Redis Stream
    participant FC as FeishuMessageConsumer
    participant DB as MySQL
    participant JOB as AiTaskDispatchJob
    participant AIHTTP as AiHttpClientServiceImpl
    participant PY as Python AI Service
    participant API as InsightController
    participant SVC as GroupServiceImpl

    FS->>FM: 推送群消息事件
    FM->>RS: add(message fields)

    loop 每 3 秒
        FC->>RS: readGroup(count=10)
        RS-->>FC: 未投递消息
        FC->>FC: 文本过滤/L1 规则
        FC->>DB: insert raw_message
        FC->>RS: ack
    end

    loop 每 30 秒
        JOB->>SVC: getPendingMessages()
        SVC->>DB: query raw_message(processed=0)
        DB-->>SVC: pending messages
        SVC-->>JOB: 待处理消息

        JOB->>JOB: 按 groupId 分组
        JOB->>SVC: updateProcessedStatus(..., 1)
        SVC->>DB: update raw_message

        JOB->>AIHTTP: callPythonAgentAsync(batchDTO)
        AIHTTP->>PY: POST /api/analyze_group_messages
        PY-->>AIHTTP: AI 结构化结果 JSON
        AIHTTP->>SVC: saveBatch(extractedItems)
        SVC->>DB: insert extracted_item

        alt AI 调用失败
            AIHTTP->>SVC: updateProcessedStatus(..., 3)
            SVC->>DB: update raw_message
        end
    end

    API->>SVC: getStats / getTaskPage
    SVC->>DB: query sys_user_group_relation + extracted_item
    DB-->>SVC: 统计/分页结果
    SVC-->>API: VO / PageDTO
```

## 入群同步时序图

```mermaid
sequenceDiagram
    participant FS as Feishu
    participant FM as FeishuMessageServiceImpl
    participant LARK as Feishu OpenAPI
    participant DB as MySQL
    participant SVC as GroupServiceImpl

    FS->>FM: 机器人被拉入群
    FM->>LARK: 获取群信息
    LARK-->>FM: chat info
    FM->>SVC: createGroup()
    SVC->>DB: insert sys_group

    FM->>LARK: 获取群成员
    LARK-->>FM: members
    FM->>DB: select/insert sys_user
    FM->>DB: insert sys_user_group_relation
    FM->>DB: update sys_group.member_count
```

## 主要模块说明

### 1. 飞书接入层

- `FeishuMessageServiceImpl`
- 职责：接收飞书事件、监听机器人入群、接收群消息、写入 Redis Stream

### 2. 消息缓冲层

- Redis Stream `feishu:message:stream`
- 职责：削峰、解耦、避免飞书事件处理和数据库落库强绑定

### 3. 消费落库层

- `FeishuMessageConsumer`
- 职责：消费 Stream、过滤低价值消息、写入 `raw_message`

### 4. AI 调度层

- `AiTaskDispatchJob`
- 职责：扫描 `processed=0` 的消息，按群组打包成批次任务

### 5. AI 调用层

- `AiHttpClientServiceImpl`
- 职责：异步调用 Python 服务，解析返回结果，写入 `extracted_item`

### 6. 查询接口层

- `InsightController`
- `GroupServiceImpl`
- 职责：统计今日洞察、高优先级事项、分页查询 AI 提取结果

### 7. 辅助模块

- `AiThreadPoolConfig`：AI 异步线程池
- `SecurityConfig` / `ServiceTokenFilter` / `AuthLoginRateLimiter`：JWT 鉴权、服务间令牌（`/internal/**` 与 `/api/admin/**`）与登录双维度限流
- `CorsConfig`：精确 Origin 白名单配置（禁止 `*`）
- `StreamGroupInit`、`FeishuMessageTaskRunner`、`DevDemoSeedRunner`：启动初始化与可选开发演示种子注入

## 数据表概览

核心表共 17 张（Flyway `V1` 基线 16 张 + `V2` 新增 `inbound_webhook_source`，`V3` 扩宽密文列至 `varchar(512)`，`V4` 为 `sys_account` 新增 `password_hash`）：

- `sys_account` / `sys_user` / `sys_group` / `sys_user_group_relation`：主账号（含 BCrypt 密码哈希）、多平台身份、群组与监控关系
- `inbound_webhook_source`：通用 Webhook 来源与 AES-256-GCM 静态加密签名密钥
- `raw_message`：原始消息流水（`processed = 2` 用于洞察统计「已分析消息」）
- `ai_batch` / `ai_batch_message` / `ai_batch_operation`：AI 受控批次账本与死信恢复
- `extracted_item` / `user_ai_daily_summary`：AI 结构化提炼结果与每日简报
- `sys_file` / `generated_document` / `assistant_conversation` / `assistant_message`：文件资产、助理生成文档与会话记录

## 数据库迁移（Flyway）

表结构由 **Flyway**（Spring Boot 3.5.7 托管 `11.7.2`，`flyway-core` + `flyway-mysql`）统一管理，迁移脚本位于 [`src/main/resources/db/migration/`](./src/main/resources/db/migration/)：

- **基线脚本与 Collation 对齐**：[`V1__baseline_schema.sql`](./src/main/resources/db/migration/V1__baseline_schema.sql) 锁定现有全部 16 张业务表（纯结构 DDL，不硬编码库名、不含 `DROP TABLE`、不含演示种子数据），且显式统一为 `DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci`（与历史 `init.sql` 及 Compose `--collation-server=utf8mb4_unicode_ci` 一致）。**全新建库请显式指定 `utf8mb4_unicode_ci`**；若存量现库使用其他排序规则（如 MySQL 8.0 默认 `utf8mb4_0900_ai_ci`），后续新增 `V2+` 表或字符串字段时须与现库实际 collation 对齐（或先统一排序规则），避免联表查询触发 `Illegal mix of collations`。
- **全新空库**：先创建空库（`utf8mb4_unicode_ci`），启动后端即自动执行 `V1` 及后续增量脚本并在 `flyway_schema_history` 记录版本。
- **存量库平滑接入与 Baseline 前只读预检**：默认开启 `spring.flyway.baseline-on-migrate=true`（`NEVERMISS_FLYWAY_BASELINE_ON_MIGRATE`）且 `baseline-version=1`。对已通过旧版 `init.sql` 建表且无 `flyway_schema_history` 的存量库，首次启动会自动打基线版本 `1` 并**跳过 `V1`**，零数据破坏；后续新增 `V2__*.sql` 时自动按序增量执行。**接入存量库前，请先执行以下只读预检 SQL**（核对是否已有 Flyway 元数据表、现库/现表 collation 是否一致，以及原 `init.sql` 历史 5 处结构演进是否已全部就位，避免半新老库被误打基线 `1`）：

```sql
-- 1) 检查是否已有 flyway_schema_history 及库级默认排序规则
SELECT SCHEMA_NAME, DEFAULT_CHARACTER_SET_NAME, DEFAULT_COLLATION_NAME
FROM information_schema.SCHEMATA
WHERE SCHEMA_NAME = DATABASE();

SELECT COUNT(*) AS has_flyway_history
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'flyway_schema_history';

-- 2) 检查现库业务表数量与排序规则是否一致（预期 16 张业务表且 collation 统一）
SELECT TABLE_NAME, TABLE_COLLATION
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;

-- 3) 检查原 init.sql 末尾 5 处历史演进是否均已存在（任一项为 0 则先补齐再启用 baseline-on-migrate）
SELECT 'assistant_message.reasoning' AS check_item, COUNT(*) AS ok
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'assistant_message' AND COLUMN_NAME IN ('reasoning', 'thinking_duration_ms')
UNION ALL
SELECT 'extracted_item.idx_created_at', COUNT(DISTINCT INDEX_NAME)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'extracted_item' AND INDEX_NAME = 'idx_created_at'
UNION ALL
SELECT 'user_ai_daily_summary.uk_user_date', COUNT(DISTINCT INDEX_NAME)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'user_ai_daily_summary' AND INDEX_NAME = 'uk_user_date'
UNION ALL
SELECT 'sys_group.owner_columns', COUNT(*)
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_group' AND COLUMN_NAME IN ('owner_id', 'owner_name')
UNION ALL
SELECT 'generated_document.table', COUNT(*)
  FROM information_schema.TABLES
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'generated_document';
```

- **演示种子隔离（独立于 Flyway 历史）**：合成演示账号 `13800138000` 位于 [`src/main/resources/db/dev-seed/demo-account.sql`](./src/main/resources/db/dev-seed/demo-account.sql)，由 `DevDemoSeedRunner` 在 Flyway 完成后按 `nevermiss.dev-seed.enabled`（`NEVERMISS_DEV_SEED_ENABLED`）独立幂等执行，**不会写入 `flyway_schema_history`**。默认/生产配置为 `false`；`dev`/`local` profile 与本地 Docker Compose 默认 `true`。随时切换关闭 `NEVERMISS_DEV_SEED_ENABLED=false` 或从 `dev` 切回默认/生产 profile 均不会触发 Flyway 校验失败。**注意：关闭该开关仅停止后续启动继续注入，已写入库中的演示账号不会自动删除，如需移除请手动执行**：

```sql
DELETE FROM `sys_user` WHERE `id` = 1000000000000000002;
DELETE FROM `sys_account` WHERE `id` = 1000000000000000001;
```

- **增量演进与回滚约定**：严禁修改已合并的历史 `V*.sql`（Flyway 校验和会拦截篡改）；MySQL DDL 触发隐式提交，生产变更遵循 **变更前备份 + Expand-and-Contract + 前滚修复（新增 `V(n+1)` 脚本）**。

## 本地运行前提

启动项目前，需要准备以下依赖与环境：

- JDK 21（Spring Boot 3.5.7 要求 JDK 17+，本项目 `pom.xml` 配置为 Java 21），支持直接使用仓库内置 `./mvnw`
- MySQL 8.0+：创建空库后由后端启动时经 Flyway 自动建表；本地开发使用 `dev` profile 会自动注入合成演示账号 `13800138000`，也可单独幂等执行 [`seed-demo.sql`](./seed-demo.sql)
- Redis 7+（用于 Redis Stream 缓冲与 Redisson 分布式锁，默认 `127.0.0.1:6379`）
- MinIO（对象存储，用于文件上传与文档生成产物存储，默认 `http://127.0.0.1:9000`）
- 飞书应用配置（通过环境变量 `FEISHU_APP_ID` / `FEISHU_APP_SECRET` 注入）
- Python AI 服务，默认地址为 `http://127.0.0.1:8000/api/analyze_group_messages`

配置方式：先复制示例模板再通过环境变量注入敏感项（真实 `application.yml` 不入仓，已在 `.gitignore` 中忽略）：

```bash
cp src/main/resources/application.example.yml src/main/resources/application.yml
```

关键环境变量见 `application.example.yml`（含 `NEVERMISS_DB_PASSWORD`、`NEVERMISS_JWT_SECRET`、`NEVERMISS_SERVICE_TOKEN`、`FEISHU_APP_ID`、`FEISHU_APP_SECRET`、`MINIO_ACCESS_KEY`、`MINIO_SECRET_KEY`）。

## 统一消息入站地基与通用 Webhook（M5）

后端采用**通用 Webhook 为入站地基、飞书等第三方平台为适配对象**的统一消息模型架构：

- **统一消息模型与消费管线**：所有消息源经 `InboundMessageAdapter<T>` 规范化为 `NormalizedInboundMessage`，投递至统一 Redis Stream（`nevermiss:inbound:stream`，由 `InboundMessageGateway` / `InboundMessageConsumer` / `InboundMessageProcessor` 统一执行 L1 过滤、幂等去重与 `raw_message` 落库，复用下游 `AiTaskDispatchJob` -> Python AI -> `extracted_item` 全链路）；历史 `feishu:message:stream` 仅保留只读兼容排空消费，滚动升级零丢消息。
- **平台资源下载抽象**：`PlatformResourceDownloader` + `PlatformResourceDownloaderRegistry` 按 `PlatformType` 动态路由附件下载，按 `PlatformType.slug` 构造对象存储前缀，消除多处飞书硬编码。
- **Webhook 来源管理接口（JWT 鉴权）**：
  - `POST /group-sources/webhooks`：创建入站来源，同步生成账号下的 `Webhook` 平台身份、`sys_group` 与默认开启监控的 `sys_user_group_relation`，仅此一次返回明文 `signingSecret`（256-bit 随机密钥）。
  - `GET /group-sources/webhooks`：列出当前账号的 Webhook 来源（仅返回脱敏摘要 `secretPreview`，永不暴露明文密钥）。
  - `POST /group-sources/webhooks/{sourceId}/rotate-secret`：支持宽限期双密钥平滑轮换（`gracePeriodMinutes` 默认 60 分钟，设为 `0` 立即作废旧密钥），仅本次返回新明文密钥。
  - `PUT /group-sources/webhooks/{sourceId}/status`：启用或禁用来源（同步联动 `sys_group.status`）。
- **外部入站投递端点（体积前置限长 + Fail-closed HMAC-SHA256）**：
  - 端点：`POST /webhooks/inbound/{sourceKey}`（`SecurityConfig` 仅对 `POST` 放行绕过用户 JWT；控制器先按 `Content-Length` 快速拒收、再流式有界分片读取请求体，超 `maxPayloadBytes` 立即中断并返回 HTTP `413`，随后校验总开关、来源启用态、防重放时间戳与常量时间 HMAC-SHA256 签名，失败返回真实 HTTP `401`/`400`/`403`/`413`）。
  - **密钥静态加密落库**：数据库 `inbound_webhook_source.active_secret` / `previous_secret`（Flyway `V3` 扩列 `varchar(512)`）强制以 AES-256-GCM 版本化密文（`enc:v1:...`）存储，主密钥由 `NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`（至少 32 字符）注入；未配置时 Fail-closed 拒绝写入/解密，绝不回退明文。
  - **附件下载能力边界（明确未成立）**：通用 Webhook 当前仅支持 `text` 文本消息；外部附件自动下载链路（需独立 SSRF 防护与签名上传通道）明确尚未开放，传入 `image`/`file`/`folder` 将返回 HTTP `400`，且 `FileSyncJob` 按已注册平台下载器定向拉取，彻底隔离未支持平台以防队头阻塞。
  - 请求头：
    - `X-NeverMiss-Timestamp`：Unix Epoch 秒级时间戳（默认容差 `±300s`）。
    - `X-NeverMiss-Signature`：`sha256=<hex(HMAC-SHA256(secret, timestamp + "." + rawBody))>`。
  - 请求体示例：

```json
{
  "messageId": "ext-msg-001",
  "text": "请在明天下午三点前提交 M5 联调验收报告，优先级 P1，负责人张三",
  "senderId": "ci-bot",
  "senderName": "研发机器人"
}
```

| 配置项（`application.yml`） | 环境变量 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `nevermiss.ingestion.stream-key` | `NEVERMISS_INGESTION_STREAM_KEY` | `nevermiss:inbound:stream` | 统一入站 Redis Stream Key（Webhook 与飞书共用）。 |
| `nevermiss.webhook.enabled` | `NEVERMISS_WEBHOOK_ENABLED` | `true` | Webhook 入站总开关，关闭时返回 HTTP `403`。 |
| `nevermiss.webhook.timestamp-tolerance-seconds` | `NEVERMISS_WEBHOOK_TIMESTAMP_TOLERANCE_SECONDS` | `300` | 防重放时间戳容差窗口（秒）。 |
| `nevermiss.webhook.default-rotation-grace-minutes` | `NEVERMISS_WEBHOOK_DEFAULT_ROTATION_GRACE_MINUTES` | `60` | 密钥轮换默认宽限期（分钟）；`0` 表示立即作废旧密钥。 |
| `nevermiss.webhook.max-payload-bytes` | `NEVERMISS_WEBHOOK_MAX_PAYLOAD_BYTES` | `262144` | 单次 Webhook 请求体最大字节数（默认 256 KB），前置流式截断并返回 HTTP `413`。 |
| `nevermiss.webhook.secret-encryption-key` | `NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY` | 留空（必填） | Webhook 签名密钥静态加密主密钥（AES-256-GCM，至少 32 字符）；未配置时 Fail-closed 拒绝写入/解密密钥。 |

## 安全基线配置（CORS / Actuator / Swagger）

所有暴露面均采用 **fail-closed** 默认策略，可通过 `application.yml` 或环境变量显式覆盖：

| 配置项（`application.yml`） | 环境变量 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `nevermiss.security.cors.allowed-origins` | `NEVERMISS_CORS_ALLOWED_ORIGINS` | `http://localhost:{5173,3000,8080}` 与 `http://127.0.0.1:{5173,3000,8080}` | 逗号分隔的精确 Origin 白名单（同时应用于 HTTP CORS 与 `/ws` WebSocket）；**禁止通配符 `*`**，生产环境请显式设置为前端域名（如 `https://app.example.com`），置空则拒绝所有跨域请求。 |
| `management.endpoints.web.exposure.include` | `NEVERMISS_ACTUATOR_EXPOSED_ENDPOINTS` | `health,info` | 通过 HTTP 暴露的 Actuator 端点清单；配合 `management.endpoint.health.show-details`（`NEVERMISS_ACTUATOR_HEALTH_SHOW_DETAILS`，默认 `never`）避免泄漏依赖详情。 |
| `nevermiss.security.actuator.public-endpoints` | `NEVERMISS_ACTUATOR_PUBLIC_ENDPOINTS` | `health,info` | 允许匿名 `GET` 访问的 Actuator 端点白名单（仅允许 `health`/`info`，启动时拒绝 `*` 及 `env`/`beans`/`heapdump`/`mappings` 等敏感端点）；其余 `/actuator/**` 均强制鉴权，置空则全部需鉴权。 |
| `springdoc.api-docs.enabled` / `springdoc.swagger-ui.enabled` | `NEVERMISS_OPENAPI_ENABLED` | 默认 `false`；`dev`/`local` profile 为 `true` | 控制是否启用 OpenAPI JSON 与 Swagger UI；生产 profile 默认关闭。 |
| `nevermiss.security.openapi.public-access` | `NEVERMISS_OPENAPI_PUBLIC_ACCESS` | 留空（按 profile 自动判定） | 留空时仅在激活 `dev`/`local` profile（且未同时激活 `prod`/`production`）时允许匿名访问 `/v3/api-docs/**` 与 `/swagger-ui/**`；其余环境默认需鉴权，也可显式设为 `true`/`false` 覆盖。 |
| `nevermiss.service.token` | `NEVERMISS_SERVICE_TOKEN` | 留空（必填） | Java 与 AI 服务双向通信及内部运维接口的共享密钥（请求头 `X-Service-Token`），须与 AI 服务 `SERVICE_INTERNAL_TOKEN` 一致；后端调用 AI `/api/**` 时自动携带，入站 `/internal/**` 与 `/api/admin/**`（AI 死信运维）亦据此 fail-closed 校验，普通用户 JWT 无法越权访问。 |
| `nevermiss.auth.passwordless-demo-enabled` | `NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED` | `false` | 开源自托管登录免密演示开关（默认严格关闭）。默认要求校验 `sys_account.password_hash`（BCrypt，由 Flyway `V4` 增量添加；演示账号 `13800138000` 本地口令为 `NeverMiss123!`），所有认证失败统一返回 HTTP `401` 防账号枚举。 |
| `nevermiss.auth.rate-limit-*` | `NEVERMISS_AUTH_RATE_LIMIT_ENABLED` / `WINDOW_SECONDS` / `MAX_ATTEMPTS_PER_IP` / `MAX_ATTEMPTS_PER_MOBILE` | `true` / `60` / `15` / `5` | `POST /auth/mobile/login` 的 IP + 手机号双维度登录限流（Redis 优先、无 Redis 自动降级本地固定窗口），超限返回 HTTP `429` 与 `Retry-After` 响应头。 |
| `mybatis-plus.configuration.log-impl` | `NEVERMISS_MYBATIS_LOG_IMPL` | `NoLoggingImpl` | 默认关闭 SQL 明文控制台日志，避免将 Webhook 密钥或私聊正文输出至 stdout。 |

## 启动方式

```bash
# 本地开发（开启 Swagger UI / OpenAPI）
./mvnw spring-boot:run -Dspring-boot.run.profiles=dev

# 生产部署（关闭 Swagger，显式注入生产 CORS 白名单与敏感凭据）
SPRING_PROFILES_ACTIVE=prod \
NEVERMISS_CORS_ALLOWED_ORIGINS="https://app.example.com" \
java -jar target/nevermiss-admin-0.1.0.jar
```

## 当前状态与边界说明（v0.1.0）

项目已围绕**开源自托管（个人 / 小团队受控私有部署）**完成核心链路与安全基线收敛：

- **容器与迁移就绪**：仓库根目录已提供 `docker-compose.yml` 一键编排与 Flyway `V1`–`V4` 增量迁移（支持空库新建与存量库 `baseline-on-migrate` 无损升级）；
- **安全基线完备**：默认 BCrypt 密码登录（免密开关默认关闭）+ 统一 HTTP 401 防枚举 + IP/手机号 HTTP 429 限流、Webhook 密钥 AES-256-GCM 静态加密落库 + 前置流式 413 拒收、`/api/admin/**` 与 `/internal/**` 双向 `X-Service-Token` 鉴权、MyBatis SQL 明文日志默认关闭、历史无鉴权路由关闭；
- **自动化测试覆盖**：后端已建立 **326+ 条**自动化单元测试与 MockMvc 安全回归测试，涵盖多源入站、Webhook 加固、登录限流、IDOR 防护、Flyway 迁移守门、AI 批处理与文档生成链路。

同时，以下能力按 `v0.1.0` 定位明确划为非目标或延后至 V1.1：

- 不包含公网多用户自助注册 / 短信验证码 / 找回密码体系；
- 通用 Webhook 附件自动下载链路尚未开放（当前仅支持 `text` 消息）；
- 高并发性能优化（列表 N+1 批量聚合查询、Redis Stream PEL 巡检回收、AI 客户端连接池复用等）规划在 V1.1 推进。
- 生产级可观测性（结构化审计日志、指标监控与告警）
- 接口限流、熔断降级与高并发压测验证
- 部分早期演示代码（如 WebSocket 演示端点）的清理与收敛

更准确地说，这是一个已经跑通主业务闭环与基础安全/测试基线、但仍需按实际部署场景补齐生产化治理的后端服务。

## License

Apache-2.0
