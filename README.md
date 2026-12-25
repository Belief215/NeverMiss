# NeverMiss 智群闪醒

[![CI](https://github.com/Belief215/NeverMiss/actions/workflows/ci.yml/badge.svg)](https://github.com/Belief215/NeverMiss/actions/workflows/ci.yml)

NeverMiss（智群闪醒）是一个把飞书群聊消息用 AI 提取成任务、日程与文件线索，并汇总成每日简报的移动工作台。

## 三端架构

| 模块 | 目录 | 技术栈 | 职责 |
| --- | --- | --- | --- |
| 后端服务 | [`backend/nevermiss-admin`](./backend/nevermiss-admin) | Java 21（17+）/ Spring Boot 3.5.7 / MyBatis-Plus / MySQL / Redis / MinIO | 接入飞书事件流、Redis Stream 解耦落库、调度 AI 提炼、提供 JWT 鉴权 API 与文档处理 |
| 移动端 App | [`mobile`](./mobile) | Flutter（`dio` / `provider` / `shared_preferences`） | 移动工作台：任务/日程视图、群聊洞察、每日简报、AI 助理对话与文档管理 |
| AI 提炼引擎 | [`nevermiss-flashwake-ai`](./nevermiss-flashwake-ai) | Python 3.11+ / FastAPI / Uvicorn / OpenAI SDK（兼容 DeepSeek 等接口） | 群消息结构化任务提炼、每日简报生成与只读工具增强的流式助理对话 |

## 快速开始

以下步骤均基于本机地址 `http://127.0.0.1` 与合成测试账号 `13800138000` 运行，不依赖任何线上私有环境。

### 方式一：Docker Compose 一键启动（推荐，3 步跑起）

内置编排 MySQL 8.0、Redis 7、MinIO、Python AI 服务与 Java 后端（移动端 `mobile/` 仍在宿主机使用 Flutter 启动）。后端启动时通过 **Flyway** 自动执行纯结构基线建表（`V1__baseline_schema.sql`），并由独立的本地种子注入开关（`NEVERMISS_DEV_SEED_ENABLED=true`，不进入 `flyway_schema_history`）幂等导入合成演示账号 `13800138000`；已有旧数据卷会在 `baseline-on-migrate=true` 下自动打基线版本 `1` 并跳过 `V1`，无需清空数据即可平滑升级。

```bash
# 1. 克隆仓库并进入根目录
git clone <your-repo-url> NeverMiss && cd NeverMiss

# 2. 生成本地环境变量文件（默认值仅限本机开发，勿用于共享/公网环境；按需填入 DEEPSEEK_API_KEY 等）
cp .env.example .env

# 3. 一键构建并后台启动全部服务（按依赖健康检查顺序启动，数据卷持久化）
docker compose up -d --build
```

查看状态与健康检查：

```bash
docker compose ps
curl -s http://127.0.0.1:8080/actuator/health   # 预期：{"status":"UP"}
curl -s http://127.0.0.1:8000/healthz           # 预期：{"code":200,"data":{"status":"ok","service":"nevermiss-flashwake-ai"}}
```

使用内置合成演示账号 `13800138000` 做核心接口冒烟：

```bash
TOKEN=$(curl -sS -X POST http://127.0.0.1:8080/auth/mobile/login \
  -H 'Content-Type: application/json' \
  -d '{"mobile":"13800138000"}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["token"])')
curl -sS http://127.0.0.1:8080/group-sources -H "Authorization: Bearer ${TOKEN}"
```

停止与清理（数据卷默认保留在 `nevermiss-mysql-data` / `nevermiss-redis-data` / `nevermiss-minio-data`）：

```bash
docker compose stop       # 仅停止容器，保留容器与数据卷
docker compose down       # 停止并移除容器与网络，保留持久化数据卷
docker compose down -v    # 停止并彻底清除全部本地数据卷（重置数据库与对象存储）
```

> 安全与端口说明：MySQL / Redis / MinIO 仅在 Compose 内部网络通信，不默认暴露到宿主机端口；后端与 AI 服务仅绑定 `127.0.0.1`（可通过 `.env` 的 `BACKEND_HOST_PORT` / `AI_HOST_PORT` 调整）。默认 `FEISHU_MESSAGE_ENABLED=false` 且 `DEEPSEEK_API_KEY` 留空，开箱即可本地跑起；接入真实飞书或 LLM 时请在本地 `.env` 填入对应凭据并重启。

### 方式二：本机手动分端启动

#### 1. 准备数据库与可选演示种子

准备 MySQL 8.0+、Redis 7+ 与 MinIO，只需预先创建空库（如 `CREATE DATABASE IF NOT EXISTS \`never-miss\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;`）：

- **表结构自动迁移**：后端启动时由 **Flyway** 自动执行 `backend/nevermiss-admin/src/main/resources/db/migration/V1__baseline_schema.sql` 及后续增量脚本（`V2+`）；新建空库请显式指定 `utf8mb4_unicode_ci` 以与 `V1` 及 Compose 对齐。
- **存量库升级（`baseline-on-migrate`）**：若库已通过历史脚本建好表但尚无 `flyway_schema_history`，请先按 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md) 执行 **baseline 前只读预检 SQL**（确认历史结构齐全且 collation 对齐）；默认 `spring.flyway.baseline-on-migrate=true` + `baseline-version=1` 会自动标记基线 `1` 并跳过 `V1`，不破坏任何存量数据。
- **本地合成演示账号（`13800138000`）**：由独立组件 `DevDemoSeedRunner` 注入（**不进入 `flyway_schema_history`**），仅在 `dev`/`local` profile 或显式设 `NEVERMISS_DEV_SEED_ENABLED=true`（如本地 Compose）时生效；生产/默认 profile 默认 `false` 不会注入。注意：**关闭 `NEVERMISS_DEV_SEED_ENABLED=false` 仅阻止后续启动继续注入，已注入库中的演示账号需手动执行 `DELETE` 清理**（详见 `backend/nevermiss-admin/README.md`）。如需命令行手动补齐，可执行：

```bash
mysql -h 127.0.0.1 -u root -p never-miss < backend/nevermiss-admin/seed-demo.sql
```

合成演示账号默认手机号为 `13800138000`（已绑定合成平台身份，可直接用于本地联调和集成测试登录）。

#### 2. 启动后端服务（端口 8080）

```bash
cd backend/nevermiss-admin
cp src/main/resources/application.example.yml src/main/resources/application.yml
```

按 `application.example.yml` 注释通过环境变量注入本机数据库、JWT 密钥、MinIO、飞书凭据与内部服务令牌（`NEVERMISS_SERVICE_TOKEN`），然后启动：

```bash
./mvnw spring-boot:run
```

默认监听 `http://127.0.0.1:8080`。详见 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md)。

#### 3. 启动 AI 服务（端口 8000）

```bash
cd nevermiss-flashwake-ai
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

在 `.env` 中填入 `DEEPSEEK_API_KEY` 与 `SERVICE_INTERNAL_TOKEN`（须与后端 `NEVERMISS_SERVICE_TOKEN` 一致），启动服务：

```bash
uvicorn main:app --host 127.0.0.1 --port 8000
```

详见 [`nevermiss-flashwake-ai/README.md`](./nevermiss-flashwake-ai/README.md)。

#### 4. 启动移动端（Flutter，独立于 Compose）

```bash
cd mobile
flutter pub get
./tool/dev-run.sh
```

`./tool/dev-run.sh` 会自动执行 `adb reverse tcp:8080 tcp:8080`，使 Android 真机或模拟器直接通过 `http://127.0.0.1:8080` 访问本机后端（无论是 Docker Compose 启动还是本机手动启动）。详见 [`mobile/README.md`](./mobile/README.md)。

## 配置与安全说明

- **环境变量注入**：后端敏感项（数据库密码、`NEVERMISS_JWT_SECRET`、`FEISHU_APP_ID` / `FEISHU_APP_SECRET`、`MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY`、`NEVERMISS_SERVICE_TOKEN`）及 AI 服务密钥（`DEEPSEEK_API_KEY`、`SERVICE_INTERNAL_TOKEN`）默认留空，推荐通过环境变量或本地未跟踪配置文件注入。
- **服务间双向鉴权**：Java 后端与 Python AI 服务通过共享令牌（`NEVERMISS_SERVICE_TOKEN` 与 `SERVICE_INTERNAL_TOKEN` 一致，请求头 `X-Service-Token`）做双向 fail-closed 鉴权，保护 AI 全部 `/api/**` 端点与后端 `/internal/**` 工具端点；AI 仅公开无敏感信息的 `GET /healthz`。
- **后端暴露面收紧**：CORS 默认仅放行本地回环来源并禁止 `*` 通配（`NEVERMISS_CORS_ALLOWED_ORIGINS`）；Actuator 默认仅匿名公开 `health`/`info` 且敏感端点强制鉴权（`NEVERMISS_ACTUATOR_EXPOSED_ENDPOINTS` / `NEVERMISS_ACTUATOR_PUBLIC_ENDPOINTS`）；Swagger/OpenAPI 默认关闭并需鉴权，仅在 `dev`/`local` profile 下开启（`NEVERMISS_OPENAPI_ENABLED` / `NEVERMISS_OPENAPI_PUBLIC_ACCESS`）。详见 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md)。
- **真实配置不入仓**：`application.yml`、`.env`、签名密钥库（`*.jks` / `*.keystore` / `key.properties`）等均已在 `.gitignore` 中忽略，请勿提交到版本库。

## 飞书应用接入要点

如需连接真实飞书群聊事件：
1. 在飞书开放平台创建企业自建应用并开启**机器人**能力。
2. 订阅事件：`im.message.receive_v1`（接收群消息）及机器人进群事件，事件订阅方式选择**使用长连接接收事件**（WebSocket 模式，后端已集成 Feishu SDK 长连接客户端，无需公网回调域名）。
3. 授予读取群信息、群成员及消息所需权限，发布应用版本并拉入目标测试群。
4. 将应用的 `App ID` 和 `App Secret` 通过 `FEISHU_APP_ID`、`FEISHU_APP_SECRET` 注入后端即可。

## 目录结构

```text
NeverMiss/
├── backend/
│   └── nevermiss-admin/      # Spring Boot 后端服务、Dockerfile、SQL 初始化与合成种子
├── mobile/                   # Flutter 移动端工作台与开发脚本（独立于 Compose）
├── nevermiss-flashwake-ai/   # FastAPI AI 提炼与助理服务、Dockerfile
├── docker-compose.yml        # 本地一键启动编排（MySQL + Redis + MinIO + AI + 后端）
├── .env.example              # Compose 环境变量模板（默认值仅限本机开发）
├── CONTRIBUTING.md           # Git 协作与贡献规范
├── LICENSE                   # Apache-2.0 开源协议
└── README.md
```

## 占位素材说明

- **应用图标**：`mobile` 中 Android（`mipmap-*`、`drawable/ic_launcher_foreground.png`）与 iOS（`AppIcon.appiconset`）全部 21 张应用图标 PNG 均为程序生成的纯色字母标（`NM`）开源占位图，并非最终品牌视觉素材；正式发版前请替换为自有版权图标。
- **测试文档样本**：后端测试夹具 `legacy-template.doc` / `legacy-template.docx` 为完全虚构的合成样本，可自由再分发。

## 持续集成（CI）

仓库配置了三端并行 GitHub Actions 流水线（[`.github/workflows/ci.yml`](./.github/workflows/ci.yml)），在向 `main` 发起 Pull Request 或推送到 `main` 时自动触发：

| Job | 工作目录 | 检查内容 | 依赖缓存 |
| --- | --- | --- | --- |
| `Backend (Maven Test)` | `backend/nevermiss-admin` | JDK 21 + 裸 `./mvnw --batch-mode test`（基于 `src/test/resources/application-test.yml` 占位配置，无需本地 `application.yml` 或外部服务） | Maven 依赖缓存（`pom.xml`） |
| `Mobile (Flutter Analyze & Test)` | `mobile` | Flutter `3.47.0` + `flutter pub get` + `flutter analyze` + `flutter test` | Flutter SDK + `~/.pub-cache`（`pubspec.lock`） |
| `AI Service (Python Unittest)` | `nevermiss-flashwake-ai` | Python 3.12 + `compileall` + `python -m unittest discover` | pip 缓存（`requirements.txt`） |

所有 CI 任务均使用占位/合成配置运行，不依赖任何真实密钥、数据库、Redis、MinIO 或外部 LLM 接口；PR 连续推送会自动取消同分支未完成的旧运行以控制 Actions 用量。

## 贡献与协作

分支命名、PR 流程、提交格式与本地测试要求请见 [`CONTRIBUTING.md`](./CONTRIBUTING.md)。

## License

本项目采用 **[Apache-2.0](./LICENSE)** 开源协议。
