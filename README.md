<div align="center">

<img src="./assets/logo.svg" alt="NeverMiss Logo" width="96" height="96" />

<h1>NeverMiss · 智群闪醒</h1>

<p>
  <strong>开源自托管 AI 群聊工作台</strong> — 把飞书与通用 Webhook 群聊噪音，自动收敛为可执行的任务、日程、文件线索与每日简报。
</p>

[![CI](https://img.shields.io/github/actions/workflow/status/Belief215/NeverMiss/ci.yml?branch=main&style=flat-square&label=CI&color=2563EB&labelColor=0F172A)](https://github.com/Belief215/NeverMiss/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-%E7%94%A8%E6%88%B7%E6%89%8B%E5%86%8C-2563EB?style=flat-square&labelColor=0F172A)](https://belief215.github.io/NeverMiss-docs/)
[![Release](https://img.shields.io/badge/release-v0.1.0-2563EB?style=flat-square&labelColor=0F172A)](./CHANGELOG.md)
[![Self-Hosted](https://img.shields.io/badge/deploy-Self--Hosted-1D4ED8?style=flat-square&labelColor=0F172A)](#定位与安全边界v010-开源自托管)
[![License](https://img.shields.io/badge/license-Apache--2.0-334155?style=flat-square&labelColor=0F172A)](./LICENSE)

<p>
  <a href="https://belief215.github.io/NeverMiss-docs/"><strong>用户手册</strong></a> ·
  <a href="#界面预览纯合成演示数据">界面预览</a> ·
  <a href="#定位与安全边界v010-开源自托管">安全边界</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="#三端架构">三端架构</a> ·
  <a href="./SECURITY.md">SECURITY</a> ·
  <a href="./CHANGELOG.md">CHANGELOG</a>
</p>

</div>

---

## 界面预览（纯合成演示数据）

> 以下 6 组共 18 屏真机实测画面均基于纯合成演示数据与测试账号（`13800138000`）渲染，覆盖全部主页面、核心子抽屉、App 内服务器配置与深色模式，不包含任何真实个人或企业聊天数据。

![NeverMiss 核心工作台演示：首页、AI 洞察与已连接群组](./assets/screenshots/workbench-overview.png)

![NeverMiss 工作台子页面演示：日程时间线、文件详情与洞察场景还原](./assets/screenshots/workbench-subpages.png)

![NeverMiss 历史记忆与回溯演示：找内容、看回顾与记录详情](./assets/screenshots/history-workflow.png)

![NeverMiss 专属 AI 助理演示：流式对话、任务来源溯源与参考文件选择器](./assets/screenshots/assistant-workflow.png)

![NeverMiss 设置中心与自托管服务器配置演示](./assets/screenshots/settings-and-server.png)

![NeverMiss 深色模式与安全登录演示](./assets/screenshots/dark-mode-and-login.png)

## 定位与安全边界（v0.1.0 开源自托管）

> **重要说明**：NeverMiss `v0.1.0` 明确定位为**个人或小团队在私有网络 / 受控环境中自托管部署**，而非面向公网开放自助注册的多租户 SaaS 平台。部署到非本机环境前请务必阅读 [`SECURITY.md`](./SECURITY.md)。

| 类别 | v0.1.0 现状与边界 |
| --- | --- |
| **登录鉴权** | 默认启用 **BCrypt 密码登录**（`sys_account.password_hash`），免密演示开关（`NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED`）默认严格关闭；所有鉴权失败统一返回 HTTP `401` 防账号枚举，并开启对端 IP + 手机号双维度限流（超限返回 HTTP `429` + `Retry-After`）。 |
| **通用 Webhook** | `POST /webhooks/inbound/{sourceKey}` 采用前置流式限长拦截（默认 256 KB，超限返回 HTTP `413`）与常量时间 HMAC-SHA256 防重放验签；签名密钥经 **AES-256-GCM 静态加密落库**（`NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`）。**当前仅支持 `text` 文本消息**，外部附件自动下载链路尚未开放（传入附件类型返回 HTTP `400`）。 |
| **后端隔离与日志** | AI 死信管理 `/api/admin/**` 与助理只读工具 `/internal/**` 均受 `X-Service-Token` 双向 fail-closed 鉴权；MyBatis SQL 明文日志默认关闭（`NoLoggingImpl`）；历史无鉴权 `/ws/**`、`/group/**` 路由已关闭；CORS / Actuator / Swagger 默认 fail-closed。 |
| **移动端分发与连接** | Android Release 构建禁用 debug 签名回退，强制使用外部 keystore（`mobile/android/key.properties` 或 `NEVERMISS_KEYSTORE_*` 环境变量）；支持在 App 内（登录页 / 设置页）直接配置自托管服务器地址，内置代码级全出站安全护栏（公网与非 IP 主机名禁止明文 `http://`、绝不忽略证书错误、切服自动清登录态与缓存）；401 令牌过期自动清理登录态并回退登录页。 |
| **当前非目标（V1.1+ 规划）** | ① 不包含公网多用户自助注册 / 短信验证码 / 找回密码体系（账号与密码哈希由自托管管理员维护）；② 暂不支持子路径反向代理（需部署在根路径 `scheme://host[:port]`）；③ MinIO 文件下载当前直连后端签发的 `MINIO_ENDPOINT` 预签名地址（须对手机可达且满足协议护栏），后端文件流代理规划在 V1.1；④ 大规模高并发性能优化（列表 N+1 批量聚合、Redis Stream PEL 巡检回收、AI 客户端连接池复用等 T5 项）规划在 V1.1 迭代。 |

## 三端架构

| 模块 | 目录 | 技术栈 | 职责 |
| --- | --- | --- | --- |
| 后端服务 | [`backend/nevermiss-admin`](./backend/nevermiss-admin) | Java 21 / Spring Boot 3.5.7 / Flyway 11.7.2 / MyBatis-Plus / MySQL 8 / Redis 7 / MinIO | 统一入站管线（飞书长连接 + 通用 Webhook）、Redis Stream 解耦落库、AI 受控批次调度、JWT 与服务间双向鉴权、文档生成与转换 |
| 移动端 App | [`mobile`](./mobile) | Flutter（`dio` / `provider` / `shared_preferences`） | Calm Signal Workbench 移动工作台：每日简报、AI 洞察、历史回溯、双源群聊管理、流式 AI 助理、设置与密码登录 |
| AI 提炼引擎 | [`nevermiss-flashwake-ai`](./nevermiss-flashwake-ai) | Python 3.11+ / FastAPI / Uvicorn / OpenAI SDK（兼容 DeepSeek 等接口） | 群消息结构化任务提炼、每日简报生成与只读工具增强的 SSE 流式助理对话 |

## 快速开始

以下步骤均基于本机地址 `http://127.0.0.1` 与合成演示账号 `13800138000`（本地开发口令 `NeverMiss123!`）运行，不依赖任何线上私有环境。

### 方式一：Docker Compose 一键启动（推荐，3 步跑起）

内置编排 MySQL 8.0、Redis 7、MinIO、Python AI 服务与 Java 后端（移动端 `mobile/` 在宿主机使用 Flutter 启动）。后端启动时通过 **Flyway** 自动执行纯结构迁移（`V1` 基线 16 表 + `V2` Webhook + `V3` 密文扩列 + `V4` 密码哈希），并由独立的本地种子开关（`NEVERMISS_DEV_SEED_ENABLED=true`，不写入 `flyway_schema_history`）幂等导入合成演示账号 `13800138000`；存量旧数据卷在 `baseline-on-migrate=true` 下自动打基线版本 `1` 并增量执行 `V2–V4`，零数据丢失。

```bash
# 1. 克隆仓库并进入根目录
git clone <your-repo-url> NeverMiss && cd NeverMiss

# 2. 生成本地环境变量文件（默认值仅限本机开发，非本机环境必须替换全部密钥！）
cp .env.example .env

# 3. 一键构建并后台启动全部服务（按健康检查顺序启动，数据卷持久化）
docker compose up -d --build
```

查看状态与健康检查：

```bash
docker compose ps
curl -s http://127.0.0.1:8080/actuator/health   # 预期：{"status":"UP"}
curl -s http://127.0.0.1:8000/healthz           # 预期：{"code":200,"data":{"status":"ok","service":"nevermiss-flashwake-ai"}}
```

使用内置合成演示账号（`13800138000` / `NeverMiss123!`，默认强制密码校验）执行登录与核心接口冒烟：

```bash
TOKEN=$(curl -sS -X POST http://127.0.0.1:8080/auth/mobile/login \
  -H 'Content-Type: application/json' \
  -d '{"mobile":"13800138000","password":"NeverMiss123!"}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["token"])')
curl -sS http://127.0.0.1:8080/group-sources -H "Authorization: Bearer ${TOKEN}"
```

停止与清理（数据卷默认保留在 `nevermiss-mysql-data` / `nevermiss-redis-data` / `nevermiss-minio-data`）：

```bash
docker compose stop       # 仅停止容器，保留容器与数据卷
docker compose down       # 停止并移除容器与网络，保留持久化数据卷
docker compose down -v    # 停止并彻底清除全部本地数据卷（重置数据库与对象存储）
```

> 安全与端口说明：MySQL / Redis / MinIO 仅在 Compose 内部网络通信，不默认暴露到宿主机端口；后端与 AI 服务仅绑定 `127.0.0.1`（可通过 `.env` 的 `BACKEND_HOST_PORT` / `AI_HOST_PORT` 调整）。默认 `FEISHU_MESSAGE_ENABLED=false`、`NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED=false` 且 `DEEPSEEK_API_KEY` 留空，开箱即可本地跑起；接入真实飞书或 LLM 时请在本地 `.env` 填入对应凭据并重启。

### 方式二：本机手动分端启动

#### 1. 准备数据库与可选演示种子

准备 MySQL 8.0+、Redis 7+ 与 MinIO，预先创建空库（显式指定 `utf8mb4_unicode_ci` 以与 Flyway 及 Compose 对齐）：

```sql
CREATE DATABASE IF NOT EXISTS `never-miss`
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

- **表结构自动迁移**：后端启动时由 Flyway 自动执行 `V1`–`V4` 增量脚本；存量库平滑接入前请按 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md) 执行只读预检 SQL。
- **本地合成演示账号（`13800138000` / `NeverMiss123!`）**：由独立组件 `DevDemoSeedRunner` 按 `NEVERMISS_DEV_SEED_ENABLED` 注入（生产/默认 profile 为 `false`）；如需命令行手动导入，可执行：

```bash
mysql -h 127.0.0.1 -u root -p never-miss < backend/nevermiss-admin/seed-demo.sql
```

> 关闭 `NEVERMISS_DEV_SEED_ENABLED=false` 仅阻止后续启动继续注入，已写入库中的演示账号请手动 `DELETE` 清理（详见 `backend/nevermiss-admin/README.md`）。

#### 2. 启动后端服务（端口 8080）

```bash
cd backend/nevermiss-admin
cp src/main/resources/application.example.yml src/main/resources/application.yml
```

按 `application.example.yml` 注释通过环境变量注入数据库密码、`NEVERMISS_JWT_SECRET`、`NEVERMISS_SERVICE_TOKEN`、`NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY`、MinIO 与可选飞书凭据，然后启动：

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

`./tool/dev-run.sh` 会自动执行 `adb reverse tcp:8080 tcp:8080`，使 Android 真机或模拟器在默认配置下直接通过 `http://127.0.0.1:8080` 访问本机后端。

如需连接局域网、Tailscale 或公网 HTTPS 自托管后端，**无需重新编译 APK**：打开 App 后可在**登录页底部的「服务器地址」入口**或登录后进入**设置 →「服务器连接」→「服务器地址」**直接修改并先点「测试连接」验证连通性（仅支持根地址 `scheme://host[:port]`，公网须使用 `https://`，局域网/Tailscale 明文仅支持私网 IP 字面量；编译期 `--dart-define=NM_API_BASE_URL=...` 仍可作为默认回退地址）。详细规则与正式 Release 外部签名构建方式见 [`mobile/README.md`](./mobile/README.md) 与 [`SECURITY.md`](./SECURITY.md)。

## 消息源接入要点

### 1. 通用 Webhook（任意系统 / CI / 机器人）

通过 JWT 鉴权调用 `POST /group-sources/webhooks` 即可创建外部入站来源并一次性获取 256-bit HMAC 签名密钥（数据库强制 AES-256-GCM 密文存储），随后向 `POST /webhooks/inbound/{sourceKey}` 发送带 `X-NeverMiss-Timestamp` 与 `X-NeverMiss-Signature`（`sha256=<hex>`）的 `text` 载荷即可进入统一 AI 提炼链路。详细协议与密钥轮换参数见 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md)。

### 2. 飞书企业自建应用（长连接）

1. 在飞书开放平台创建企业自建应用并开启**机器人**能力。
2. 订阅事件 `im.message.receive_v1` 及机器人进群事件，订阅方式选择**使用长连接接收事件**（无需公网回调域名）。
3. 授予读取群信息、群成员及消息权限，发布版本并拉入目标测试群。
4. 注入 `FEISHU_MESSAGE_ENABLED=true`、`FEISHU_APP_ID`、`FEISHU_APP_SECRET` 即可。

## 目录结构

```text
NeverMiss/
├── assets/
│   ├── logo.svg              # 项目品牌矢量图标（钴蓝 N + ✦）
│   └── screenshots/          # 纯合成演示截图（无任何真实数据）
├── backend/
│   └── nevermiss-admin/      # Spring Boot 后端服务、Dockerfile、Flyway V1-V4 与合成种子
├── mobile/                   # Flutter 移动端工作台、正式应用图标与外部签名模板
├── nevermiss-flashwake-ai/   # FastAPI AI 提炼与助理服务、Dockerfile
├── docker-compose.yml        # 本地一键启动编排（MySQL + Redis + MinIO + AI + 后端）
├── .env.example              # Compose 环境变量模板（默认值仅限本机开发）
├── CHANGELOG.md              # 版本变更记录（v0.1.0）
├── SECURITY.md               # 安全边界、自托管核对清单与漏洞披露方式
├── CONTRIBUTING.md           # Git 协作与贡献规范
├── LICENSE                   # Apache-2.0 开源协议
└── README.md
```

## 应用图标与演示素材说明

- **正式品牌图标**：`mobile` 中 Android（API 26+ 自适应/单色矢量、Android 12+ 启动过渡与传统位图）及 iOS 全 15 尺寸不透明图标均为本项目原创钴蓝 `N + ✦` 正式品牌视觉资产（见 [`ICON_PROVENANCE.md`](./mobile/android/app/src/main/res/ICON_PROVENANCE.md) 与 [`m4_2c_icon_spec_sheet.png`](./mobile/design-system-preview/m4_2c_icon_spec_sheet.png)），随仓库以 Apache-2.0 协议分发。
- **演示截图与测试夹具**：[`assets/screenshots/`](./assets/screenshots) 演示画面与后端 `legacy-template.doc` / `legacy-template.docx` 均为完全虚构的合成样本，不含任何真实个人或企业信息。

## 持续集成（CI）

仓库配置了三端并行 GitHub Actions 流水线（[`.github/workflows/ci.yml`](./.github/workflows/ci.yml)），在向 `main` 发起 Pull Request 或推送到 `main` 时自动触发：

| Job | 工作目录 | 检查内容 | 依赖缓存 |
| --- | --- | --- | --- |
| `Backend (Maven Test)` | `backend/nevermiss-admin` | JDK 21 + 裸 `./mvnw --batch-mode test`（基于 `application-test.yml` 占位配置，无需本地 `application.yml` 或外部服务） | Maven 依赖缓存（`pom.xml`） |
| `Mobile (Flutter Analyze & Test)` | `mobile` | Flutter `3.47.0` + `flutter pub get` + `flutter analyze` + `flutter test` | Flutter SDK + `~/.pub-cache`（`pubspec.lock`） |
| `AI Service (Python Unittest)` | `nevermiss-flashwake-ai` | Python 3.12 + `compileall` + `python -m unittest discover` | pip 缓存（`requirements.txt`） |

## 文档与协作

- 在线用户手册（部署 / Webhook / 飞书 / 配置 / 安全 / FAQ）：[https://belief215.github.io/NeverMiss-docs/](https://belief215.github.io/NeverMiss-docs/)（独立文档站源码：[Belief215/NeverMiss-docs](https://github.com/Belief215/NeverMiss-docs)）
- 版本记录：[`CHANGELOG.md`](./CHANGELOG.md)
- 安全策略与自托管部署检查：[`SECURITY.md`](./SECURITY.md)
- 贡献与分支规范：[`CONTRIBUTING.md`](./CONTRIBUTING.md)

## 友情链接

- **[LINUX DO](https://linux.do)** — 新的理想型社区

## License

本项目采用 **[Apache-2.0](./LICENSE)** 开源协议。
