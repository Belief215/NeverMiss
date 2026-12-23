# 贡献指南（Contributing）

感谢你关注并参与 NeverMiss（智群闪醒）开源项目。为了保证代码质量与可维护性，贡献代码时请遵循以下协作规范。

## 分支策略

项目采用以 `main` 为默认主分支的 **Feature Branch + Pull Request** 模式：

| 分支类型 | 命名格式 | 说明 |
| --- | --- | --- |
| **主分支** | `main` | 保护分支，仅存放通过测试的可运行代码，禁止直接 Push。 |
| **功能分支** | `feat/<功能描述>` | 新增功能（如 `feat/feishu-login`）。 |
| **修复分支** | `fix/<缺陷描述>` | 缺陷修复（如 `fix/redis-timeout`）。 |
| **文档分支** | `docs/<内容描述>` | 文档与说明更新（如 `docs/quick-start`）。 |
| **工程维护** | `chore/<维护描述>` | 构建、依赖、脚本或测试基础设施调整。 |

## 提交信息规范

请使用清晰的 `<type>: <description>` 格式（Conventional Commits）：

- `feat:` 新增功能
- `fix:` 缺陷修复
- `docs:` 文档变更
- `style:` 代码格式调整（不影响逻辑）
- `refactor:` 重构（既非新功能也非修复）
- `test:` 测试补充或修复
- `chore:` 构建配置、依赖或辅助工具变更

## 协作流程

1. **同步主干**：从最新 `main` 切出工作分支：`git checkout -b feat/xxx`。
2. **小步提交**：按逻辑单元提交，保持 diff 清晰可读。
3. **本地验证**：提交 PR 前按各模块 `README.md` 运行对应的单测与静态检查（后端 `./mvnw test`、移动端 `dart analyze && flutter test`、AI 服务 `python -m unittest`）。
4. **安全自检**：确认未提交任何真实凭据、`.env`、`application.yml`、签名密钥（`*.jks`/`*.keystore`/`key.properties`）或真实个人数据。
5. **发起 PR**：推送分支并向 `main` 发起 Pull Request，在描述中说明改动背景、影响范围与验证结果，等待维护者 Code Review 后合并。

## 基本准则

- **禁止对共享分支强推**：避免使用 `git push -f` 覆盖公共提交历史。
- **DDL 同步更新**：涉及数据库表结构变更时，请同步更新 `backend/nevermiss-admin/init.sql`（及必要的幂等合成种子脚本）。
- **协议一致性**：提交至本项目的贡献均默认遵循项目根目录的 [Apache-2.0](./LICENSE) 开源协议。
