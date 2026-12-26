# NeverMiss FlashWake AI

`nevermiss-flashwake-ai` 是 NeverMiss（智群闪醒）的 Python AI 提炼与助理服务，基于 FastAPI 构建，面向 DeepSeek 等 OpenAI 兼容模型接口，提供群消息任务提取、每日简报生成和只读工具增强的对话助理能力。

## 接口概览

以 [`main.py`](./main.py) 与 [`api/routes/assistant.py`](./api/routes/assistant.py) 实际暴露路由为准：

| 方法 | 路径 | 鉴权 | 说明 |
| --- | --- | --- | --- |
| `GET` | `/healthz` | 公开 | 服务健康检查，返回 `{"code": 200, "data": {"status": "ok", "service": "nevermiss-flashwake-ai"}}`（不含任何敏感信息） |
| `POST` | `/api/analyze_group_messages` | `X-Service-Token` | 接收后端批量群聊消息与历史任务上下文，提炼结构化任务/日程条目 |
| `POST` | `/api/generate_daily_summary` | `X-Service-Token` | 按日期汇总当日已提取条目，生成每日简报 |
| `POST` | `/api/assistant/chat` | `X-Service-Token` | 非流式助理对话接口（按需通过内部只读工具查询后端上下文） |
| `POST` | `/api/assistant/chat/stream` | `X-Service-Token` | 流式（SSE）助理对话接口，按事件流输出工具状态与回复增量 |

> **鉴权说明（fail-closed）**：除 `GET /healthz` 外，所有业务端点及 OpenAPI 文档端点均由 ASGI 中间件校验 `X-Service-Token` 请求头（常量时间比对 `SERVICE_INTERNAL_TOKEN`）。未配置 `SERVICE_INTERNAL_TOKEN`、缺失请求头或令牌不匹配时统一返回 `HTTP 401`。

## 本地运行

### 1. 环境准备（Python 3.11+）

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

### 2. 配置环境变量

```bash
cp .env.example .env
```

编辑 `.env`（该文件已被 `.gitignore` 忽略，请勿提交）。`env_loader.py` 会在导入核心模块时自动加载 `.env`，且**不会覆盖**进程中已存在的真实环境变量（注意：加载器不支持行尾注释，注释需独占一行）。

### 3. 启动服务

```bash
uvicorn main:app --host 127.0.0.1 --port 8000
```

健康检查：

```bash
curl -s http://127.0.0.1:8000/healthz
```

## 环境变量配置表

下表对应 [`.env.example`](./.env.example) 中的全部配置项：

| 配置项 | 默认值 | 说明 |
| --- | --- | --- |
| `DEEPSEEK_API_KEY` | 空（必填） | 模型 API Key；留空时服务采用 fail-closed 策略，调用模型时返回 HTTP 503 |
| `DEEPSEEK_BASE_URL` | `https://api.deepseek.com` | OpenAI 兼容接口基础地址 |
| `DEEPSEEK_CHAT_MODEL` | `deepseek-chat` | 默认对话与提炼模型标识（官方可选 `deepseek-chat` / `deepseek-reasoner`） |
| `DEEPSEEK_EXTRACTION_MODEL` | 空（回退 `DEEPSEEK_CHAT_MODEL`） | 群聊提炼专用模型覆盖（推荐非思考模型） |
| `DEEPSEEK_SUMMARY_MODEL` | 空（回退 `DEEPSEEK_CHAT_MODEL`） | 每日简报专用模型覆盖 |
| `DEEPSEEK_ASSISTANT_MODEL` | 空（回退 `DEEPSEEK_CHAT_MODEL`） | 智能助理专用模型覆盖（需要思考链时可单独配 `deepseek-reasoner`） |
| `DEEPSEEK_TIMEOUT_SECONDS` | `60` | 单次模型请求超时时间（秒） |
| `DEEPSEEK_MAX_RETRIES` | `2` | 非流式上游请求瞬态错误（429/5xx/连接抖动）重试次数 |
| `AI_AGENT_MAX_CONCURRENCY` | `4` | 群聊提炼与每日简报最大并发度 |
| `AI_ASSISTANT_MAX_CONCURRENCY` | `8` | 智能助理对话最大并发度 |
| `AI_ASSISTANT_MAX_DURATION_SECONDS` | `120` | 智能助理单次对话最大总耗时（秒） |
| `AI_AGENT_MAX_MESSAGES` | `200` | 单批次允许分析的最大消息条数 |
| `AI_AGENT_MAX_HISTORY_TASKS` | `30` | 单批次注入的历史任务参考上限 |
| `AI_AGENT_MAX_INPUT_CHARS` | `120000` | 单批次输入总字符上限 |
| `AI_AGENT_MAX_OUTPUT_ITEMS` | `50` | 单批次最多输出的提炼条目数 |
| `AI_AGENT_MAX_TURNS` | `2` | 受控提炼最大轮次（含至多 1 次校验失败受控自修复） |
| `AI_ENABLE_DOCS` | `false` | 是否开启 `/docs`、`/redoc` 与 `/openapi.json`（生产默认关闭） |
| `BACKEND_API_URL` | `http://127.0.0.1:8080` | 助理只读工具回查后端的基础地址 |
| `SERVICE_INTERNAL_TOKEN` | 空（必填） | Java 后端与 AI 服务双向通信的共享令牌（**必须与后端 `NEVERMISS_SERVICE_TOKEN` / `nevermiss.service.token` 一致**）；用于校验 AI 入站 `/api/**` 请求（fail-closed：留空时所有业务端点返回 401）及携带至后端 `/internal/**` 只读工具接口 |
| `ASSISTANT_TOOL_TIMEOUT_SECONDS` | `10` | 助理工具调用后端接口的超时时间（秒） |

## 提示词目录（`prompts/`）

- `prompts/task_extractor.txt`：群消息任务/日程结构化提炼系统提示词（内置均为虚构的合成对话示例，用于约束 JSON 输出格式与去重规则）。
- `prompts/daily_summary.txt`：每日简报汇总提示词模板。

## 代理环境变量注意事项

如果本机 Shell 配置了全局代理（尤其是 `ALL_PROXY=socks://...`、`http_proxy`/`https_proxy`，或包含方括号的 `NO_PROXY=[::1]`），可能会影响：

- `httpx` / `openai` 客户端在未安装 `socksio` 时报 SOCKS 代理协议错误；
- 助理工具回查本机后端 `http://127.0.0.1:8080` 或本地测试访问回环地址时被错误转发至代理。

建议在本地运行测试或仅访问本机回环时显式设置 `NO_PROXY`（包含 `localhost,127.0.0.1`），或在启动命令前按需清理代理变量：

```bash
NO_PROXY="localhost,127.0.0.1" uvicorn main:app --host 127.0.0.1 --port 8000
```

## 运行测试

```bash
NO_PROXY="localhost,127.0.0.1" ALL_PROXY= all_proxy= HTTP_PROXY= http_proxy= HTTPS_PROXY= https_proxy= \
  python -m unittest discover -s tests -p "test_*.py" -v
```

## License

Apache-2.0
