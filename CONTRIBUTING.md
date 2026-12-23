# 贡献指南（Contributing）

欢迎向 NeverMiss（智群闪醒）提交 Issue 与 Pull Request。本项目为单人维护的开源仓库，采用轻量的 `main` 单主干 + Fork & Pull Request 协作约定，不设内部团队分支。

## 开始之前

- **小改动**（文档勘误、Bug 修复、补充单测）：直接按下方流程提 Pull Request 即可。
- **较大改动**（新增功能模块、接口协议变更、表结构调整）：建议先提交 Issue 说明背景与方案，与维护者对齐后再动手，避免返工。

## 分支命名

所有变更均基于最新的 `main` 分支切出，严禁直接向 `main` 推送：

| 分支类型 | 命名格式 | 示例 |
| --- | --- | --- |
| **功能** | `feat/<简短描述>` | `feat/feishu-card-preview` |
| **修复** | `fix/<简短描述>` | `fix/redis-stream-ack` |
| **文档** | `docs/<简短描述>` | `docs/quickstart-env` |
| **重构** | `refactor/<简短描述>` | `refactor/assistant-sse-parser` |
| **测试** | `test/<简短描述>` | `test/download-policy-edge-cases` |
| **工程维护** | `chore/<简短描述>` | `chore/update-gitignore` |

## PR 流程

1. **Fork 并同步主干**：Fork 本仓库后，从最新 `main` 创建独立功能分支（`git checkout -b feat/xxx`）。
2. **保持单次 PR 聚焦**：每个 PR 只解决一个明确问题，避免将无关格式化或跨模块改动混在一起。
3. **完成本地测试**：按下方“本地测试要求”运行受影响模块的静态检查与单元测试，并在 PR 描述中贴出实跑结果。
4. **安全与隐私自检**：确认变更中不含任何真实凭据、本机路径或真实个人数据（详见下方清单）。
5. **发起 Pull Request**：将分支推送到个人 Fork（或协作者任务分支），向本仓库 `main` 发起 PR，在描述中说明：**改动背景、主要变更点、验证命令与结果**（如涉及 UI 调整，建议附截图）。
6. **评审与合并**：由仓库维护者完成 Code Review 后合并入 `main`；PR 评审期间请勿对共享评审分支强推（`git push -f`）覆写历史。

## 提交格式

提交信息采用 **Conventional Commits**（`<type>: <description>`），简明描述本次改动意图：

- `feat:` 新增用户可见功能
- `fix:` 修复缺陷
- `docs:` 仅文档或注释变更
- `refactor:` 不改变外部行为的代码重构
- `test:` 新增或修正自动化测试
- `style:` 仅代码格式/样式调整（不影响逻辑）
- `chore:` 构建脚本、依赖、配置模板或仓库元数据维护

示例：

```text
feat: support custom base URL via dart-define
fix: handle malformed SSE frame without dropping stream
docs: clarify clean-checkout test commands in CONTRIBUTING
```

## 本地测试要求

提交 PR 前，请至少运行本次改动涉及模块的对应检查（均可在无真实外部凭据、无线上环境的全新检出中离线/本地执行）：

### 1. 后端（`backend/nevermiss-admin`）

在无本地 `application.yml` 的干净检出中，通过 `application.example.yml` 与仅测试用占位环境变量运行全部单测：

```bash
cd backend/nevermiss-admin
SPRING_CONFIG_LOCATION="classpath:/application.example.yml" \
NEVERMISS_JWT_SECRET="test-only-jwt-secret-32-bytes-min!!" \
MINIO_ACCESS_KEY="test-only-access" \
MINIO_SECRET_KEY="test-only-secret" \
FEISHU_APP_ID="test-only-app-id" \
FEISHU_APP_SECRET="test-only-secret" \
./mvnw test
```

> 如本机已按 [`backend/nevermiss-admin/README.md`](./backend/nevermiss-admin/README.md) 准备好 `application.yml`，也可直接运行 `./mvnw test`。

### 2. 移动端（`mobile`）

```bash
cd mobile
flutter pub get
dart analyze lib test integration_test
flutter test
```

> 如改动涉及端到端交互，可按 [`mobile/README.md`](./mobile/README.md) 在本机后端 + 合成测试账号 `13800138000` 下额外运行 `integration_test/`。

### 3. AI 服务（`nevermiss-flashwake-ai`）

```bash
cd nevermiss-flashwake-ai
python3 -m compileall -q . -x '(\.venv|__pycache__)'
NO_PROXY="localhost,127.0.0.1" ALL_PROXY= all_proxy= HTTP_PROXY= http_proxy= HTTPS_PROXY= https_proxy= \
  python3 -m unittest discover -s tests -p "test_*.py" -v
```

> 依赖安装步骤见 [`nevermiss-flashwake-ai/README.md`](./nevermiss-flashwake-ai/README.md)。

## 提交前检查清单

- **禁止提交敏感与本机文件**：不得提交 `application.yml`、`.env`、`local.properties`、`key.properties`、`*.jks`/`*.keystore`/`*.p12`/`*.pem`/`*.key`、`google-services.json`、`GoogleService-Info.plist`、`.idea/` 或真实个人手机号/业务数据。
- **使用合成测试数据**：新增测试或示例请统一使用回环地址（`127.0.0.1`）与合成占位数据（如 `13800138000`、`example.com`）。
- **DDL 同步更新**：涉及数据库表结构变更时，请同步更新 [`backend/nevermiss-admin/init.sql`](./backend/nevermiss-admin/init.sql)（及必要的幂等合成种子 [`backend/nevermiss-admin/seed-demo.sql`](./backend/nevermiss-admin/seed-demo.sql)）。
- **开源协议**：所有提交至本仓库的贡献均默认按根目录 [`LICENSE`](./LICENSE)（**Apache-2.0**）发布。
