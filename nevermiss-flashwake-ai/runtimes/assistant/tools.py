"""Read-only tool registry for the Assistant Runtime.

Security contract (docs/specs/Assistant_Runtime.md section 3):
- Only whitelisted tools are callable; unknown tools are rejected.
- No write tools may ever be registered (asserted by unit test).
- Every tool receives the request scope and must pass it through so Java can
  enforce tenant / group visibility.
"""
from __future__ import annotations

import inspect

from dataclasses import dataclass
from typing import Callable, Dict, List, Sequence

from schemas.assistant import AssistantChatRequestDTO


class ToolError(RuntimeError):
    """Raised when a tool is unknown or fails."""


@dataclass(frozen=True)
class ToolSpec:
    name: str
    label: str
    description: str
    parameters: Dict[str, object]
    handler: Callable[..., List[dict]]

    def to_openai_schema(self) -> dict:
        return {
            "type": "function",
            "function": {
                "name": self.name,
                "description": self.description,
                "parameters": self.parameters,
            },
        }


# Hard-coded allow-list. Never build this dynamically from model output.
TOOL_SPECS: Dict[str, ToolSpec] = {}


def register(spec: ToolSpec) -> None:
    TOOL_SPECS[spec.name] = spec


def known_tool_names() -> Sequence[str]:
    return tuple(TOOL_SPECS.keys())


def tool_schemas() -> List[dict]:
    return [spec.to_openai_schema() for spec in TOOL_SPECS.values()]


def execute_tool(name: str, arguments: dict, request: AssistantChatRequestDTO) -> List[dict]:
    """Execute a whitelisted read-only tool.

    Scope (accountId / groupIds) comes from the request, never from the model.
    """
    spec = TOOL_SPECS.get(name)
    if spec is None:
        raise ToolError(f"unknown tool: {name}")

    try:
        return spec.handler(request=request, **(arguments or {}))
    except ToolError:
        raise
    except TypeError as exc:
        # 参数不匹配（模型多传/漏传字段）。这是可预期的模型行为，
        # 必须给出可诊断的原因——否则只会看到含糊的"执行失败"，
        # 既无法自查也无法让模型自我纠正。
        allowed = ", ".join(inspect.signature(spec.handler).parameters)
        raise ToolError(
            f"invalid arguments for {name}: {exc}. allowed parameters: {allowed}"
        ) from exc
    except Exception as exc:  # noqa: BLE001 - normalise all tool failures
        # 保留异常类型与消息，避免真实原因被吞掉
        raise ToolError(f"tool execution failed: {name} ({type(exc).__name__}: {exc})") from exc


# ---------- read-only tool definitions ----------

def _tool_tasks(request, limit: int = 20):
    from runtimes.assistant import tool_client
    return tool_client.fetch_tasks(request.accountId, request.groupIds, limit=limit)


def _tool_files(request, limit: int = 20):
    from runtimes.assistant import tool_client
    return tool_client.fetch_files(request.accountId, request.groupIds, limit=limit)


def _tool_insights(request, limit: int = 20):
    from runtimes.assistant import tool_client
    return tool_client.fetch_insights(request.accountId, request.groupIds, limit=limit)


def _tool_document_structure(request):
    """Read the structure of the files the user attached.

    Takes no file argument on purpose: the ids come from the request scope so the
    model cannot name a file to read. Supports multiple attachments.
    """
    from runtimes.assistant import tool_client

    file_ids = list(getattr(request, "referenceFileIds", None) or [])
    if not file_ids:
        raise ToolError("no reference file attached")

    return [
        tool_client.fetch_document_structure(request.accountId, request.groupIds, str(fid))
        for fid in file_ids
    ]


def _brief_validation_error(exc: Exception) -> str:
    """把 Pydantic 的校验错误压缩成一行可读原因。

    只保留字段位置与错误类型，避免把整段堆栈塞进 prompt。
    """
    errors = getattr(exc, "errors", None)
    if callable(errors):
        try:
            parts = []
            for item in errors()[:5]:
                loc = ".".join(str(x) for x in item.get("loc", ()))
                msg = item.get("msg", "")
                parts.append(f"{loc}: {msg}" if loc else str(msg))
            if parts:
                return "; ".join(parts)
        except Exception:  # noqa: BLE001 - fall back to str(exc)
            pass
    return str(exc)[:200]


def _tool_propose_document(request, action: str, output_kind: str = "", file_name: str = "",
                           target_format: str = "", content: dict | None = None,
                           create_content: dict | None = None):
    """Validate and capture a document proposal.

    This tool performs no I/O and no side effect: it only validates the model's
    structured intent and hands it back, so the runtime can surface it as a
    proposal event for the user to confirm. Java does the actual generation.

    The reference file is taken from the request scope, never from tool
    arguments — the model cannot name a file to read or overwrite.

    `create_document` deliberately does **not** require a reference file: asking
    for a brand-new report used to be impossible because every path demanded a
    template, which is why the assistant could only ever answer "attach one
    first". Everything is still server-rendered from structured fields; the
    model never emits bytes.
    """
    from schemas.assistant import DocumentProposalEvent

    file_ids = [str(x) for x in (getattr(request, "referenceFileIds", None) or [])]
    is_create = action == "create_document"

    # 只有"从零创建"允许没有参考文件；填充与转换仍必须绑定用户附加的文件。
    if not file_ids and not is_create:
        raise ToolError("no reference file attached to this conversation")

    payload = {
        "action": action,
        # 提案绑定到用户实际附加的文件；多份时取首份作为生成依据，
        # 其余作为补充参考（服务端按首份的格式生成）
        "referenceFileId": file_ids[0] if file_ids else None,
        "fileName": file_name or "",
        "content": content,
        "createContent": create_content,
        "outputKind": output_kind or None,
        "targetFormat": target_format or None,
    }
    try:
        # 第一层校验：超限/畸形结构在此被拒绝
        proposal = DocumentProposalEvent.model_validate(payload)
    except Exception as exc:  # noqa: BLE001 - normalise to tool failure
        # 给出字段级原因：模型据此可以自我纠正，
        # 含糊的"invalid proposal"只会让它反复重试同样的错误形状。
        raise ToolError(f"invalid document proposal: {_brief_validation_error(exc)}") from exc

    # 语义一致性：动作与必填字段必须匹配
    if proposal.action == "generate_document":
        if proposal.outputKind not in ("docx", "xlsx"):
            raise ToolError("generate_document requires outputKind docx or xlsx")
        if proposal.content is None:
            raise ToolError("generate_document requires content")
    elif proposal.action == "create_document":
        if proposal.outputKind not in ("docx", "xlsx"):
            raise ToolError("create_document requires outputKind docx or xlsx")
        if proposal.createContent is None:
            raise ToolError("create_document requires createContent")
        # 空文档不是"创建成功"：必须至少有正文或至少一张表。
        has_docx_body = bool(proposal.createContent.sections)
        has_sheet = bool(proposal.createContent.sheets)
        if proposal.outputKind == "docx" and not has_docx_body:
            raise ToolError("create_document for docx requires at least one section")
        if proposal.outputKind == "xlsx" and not has_sheet:
            raise ToolError("create_document for xlsx requires at least one sheet")
    else:
        if proposal.targetFormat not in ("pdf", "docx", "xlsx"):
            raise ToolError("convert_document requires a supported targetFormat")

    return [proposal.model_dump()]


def _tool_task_context(request, task_id: int, limit: int = 20):
    from runtimes.assistant import tool_client
    return tool_client.fetch_task_context(request.accountId, request.groupIds, task_id=task_id, limit=limit)


_LIMIT_PARAM = {
    "type": "integer",
    "description": "返回条数上限",
    "default": 20,
}

register(ToolSpec(
    name="query_tasks",
    label="查询任务",
    description=(
        "查询当前用户可见的待办事项与日程安排（只读）。"
        "返回的是“需要用户去做的事”，包括任务（TASK）与日程（SCHEDULE）两类，"
        "含标题、优先级、截止时间、负责人与所属群组。"
        "不含 AI 洞察结论、也不含文件；需要这两类请改用对应工具。"
    ),
    parameters={"type": "object", "properties": {"limit": _LIMIT_PARAM}},
    handler=_tool_tasks,
))

register(ToolSpec(
    name="query_files",
    label="查询文件",
    description="查询当前用户可见的最近文件列表（只读）",
    parameters={"type": "object", "properties": {"limit": _LIMIT_PARAM}},
    handler=_tool_files,
))

register(ToolSpec(
    name="query_insights",
    label="查询洞察",
    description=(
        "查询当前用户可见的 AI 洞察结论（只读）。"
        "洞察是系统对群聊内容的分析与归纳（INSIGHT 类），例如风险提示、"
        "趋势判断、重点结论；它**不是**待办事项，也不含日程与文件。"
        "需要待办或日程请改用查询任务工具。"
    ),
    parameters={"type": "object", "properties": {"limit": _LIMIT_PARAM}},
    handler=_tool_insights,
))

register(ToolSpec(
    name="read_document_structure",
    label="读取参考文件结构",
    description=(
        "读取用户附加的参考文件的结构（只读）。"
        "用于了解该文件的段落、表格与占位内容，作为生成新文件的依据。"
    ),
    parameters={"type": "object", "properties": {}},
    handler=_tool_document_structure,
))

register(ToolSpec(
    name="propose_document",
    label="生成文档提案",
    description=(
        "提出一份文档方案供用户确认。支持三种动作："
        "create_document（**从零新建**，不需要参考文件）、"
        "generate_document（按用户附加的参考文件填充）、"
        "convert_document（把用户附加的文件转换格式）。"
        "用户说“帮我写一份周报/清单/表格”这类**没有附加任何文件**的请求时，"
        "用 create_document 直接产出内容，不要要求用户先上传模板。"
        "本工具只产出方案，不生成文件；实际生成由服务端在用户确认后执行。"
        "方案提交后，界面会显示确认按钮供用户点击——"
        "不要要求用户回复文字来确认，也不要声称文件已生成。"
    ),
    parameters={
        "type": "object",
        "properties": {
            "action": {
                "type": "string",
                "enum": ["create_document", "generate_document", "convert_document"],
                "description": (
                    "create_document=从零新建（无需参考文件）；"
                    "generate_document=按模板填充（需用户附加文件）；"
                    "convert_document=格式转换（需用户附加文件）"
                ),
            },
            "output_kind": {
                "type": "string",
                "enum": ["docx", "xlsx"],
                "description": "生成文档时的输出格式",
            },
            "file_name": {"type": "string", "description": "建议的输出文件名"},
            "target_format": {
                "type": "string",
                "enum": ["pdf", "docx", "xlsx"],
                "description": "转换时的目标格式",
            },
            # content 的内部结构必须显式声明：先前只写 items:{type:object}，
            # 模型只能靠 description 猜，猜错就被 extra="forbid" 拒绝，
            # 表现为含糊的"执行失败"。
            "content": {
                "type": "object",
                "description": "填充内容。paragraphs 按 index 替换模板段落；tables 按 index 填充表格。",
                "properties": {
                    "paragraphs": {
                        "type": "array",
                        "description": "段落填充；index 为模板中的段落序号（从 0 开始）",
                        "items": {
                            "type": "object",
                            "properties": {
                                "index": {"type": "integer", "description": "段落序号，从 0 开始"},
                                "text": {"type": "string", "description": "该段落的完整替换文字"},
                                "style": {"type": "string", "description": "可选样式名，留空则沿用模板"},
                            },
                            "required": ["index", "text"],
                        },
                    },
                    "tables": {
                        "type": "array",
                        "description": "表格填充；index 为模板中的表格序号（从 0 开始）",
                        "items": {
                            "type": "object",
                            "properties": {
                                "index": {"type": "integer", "description": "表格序号，从 0 开始"},
                                "headers": {
                                    "type": "array",
                                    "items": {"type": "string"},
                                    "description": "表头；留空则保留模板表头",
                                },
                                "rows": {
                                    "type": "array",
                                    "description": "数据行，每行一个字符串数组；从表头之后的第一行开始写",
                                    "items": {"type": "array", "items": {"type": "string"}},
                                },
                            },
                            "required": ["index"],
                        },
                    },
                },
            },
            # 从零创建用的内容。结构与 content 不同：没有模板，因此不存在
            # index，顺序即列表顺序。
            "create_content": {
                "type": "object",
                "description": "create_document 的内容。docx 用 sections；xlsx 用 sheets。",
                "properties": {
                    "title": {"type": "string", "description": "文档标题"},
                    "sections": {
                        "type": "array",
                        "description": "docx 的段落块，按顺序写入",
                        "items": {
                            "type": "object",
                            "properties": {
                                "heading": {"type": "string", "description": "小标题，可留空"},
                                "body": {"type": "string", "description": "正文段落"},
                                "bullets": {
                                    "type": "array",
                                    "items": {"type": "string"},
                                    "description": "要点列表，可留空",
                                },
                            },
                        },
                    },
                    "sheets": {
                        "type": "array",
                        "description": "xlsx 的工作表，按顺序创建",
                        "items": {
                            "type": "object",
                            "properties": {
                                "name": {"type": "string", "description": "工作表名，可留空"},
                                "headers": {
                                    "type": "array",
                                    "items": {"type": "string"},
                                    "description": "表头",
                                },
                                "rows": {
                                    "type": "array",
                                    "description": "数据行，每行一个字符串数组",
                                    "items": {"type": "array", "items": {"type": "string"}},
                                },
                            },
                        },
                    },
                },
            },
        },
        "required": ["action"],
    },
    handler=_tool_propose_document,
))

register(ToolSpec(
    name="get_task_context",
    label="获取任务上下文",
    description="获取指定任务关联的原始消息上下文（只读）",
    parameters={
        "type": "object",
        "properties": {
            "task_id": {"type": "integer", "description": "任务 ID"},
            "limit": _LIMIT_PARAM,
        },
        "required": ["task_id"],
    },
    handler=_tool_task_context,
))
