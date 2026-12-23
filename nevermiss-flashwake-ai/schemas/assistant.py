"""Schemas for the Assistant Runtime.

Mirrors the event model consumed by the frontend
(docs/history/specs/Assistant_Conversation_UX.md，已归档) and the Java <-> Python contract
(docs/specs/Assistant_Runtime.md).
"""
from __future__ import annotations

from typing import List, Literal, Optional, Union

from pydantic import AliasChoices, BaseModel, ConfigDict, Field


class AssistantChatMessage(BaseModel):
    """One message in the conversation history."""

    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    role: Literal["user", "assistant"] = Field(
        validation_alias=AliasChoices("role")
    )
    content: str = ""


class AssistantChatRequestDTO(BaseModel):
    """Java -> Python request. Scope is decided by Java, Python only passes it through."""

    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    accountId: int = Field(validation_alias=AliasChoices("accountId", "account_id"))
    groupIds: List[int] = Field(
        default_factory=list,
        validation_alias=AliasChoices("groupIds", "group_ids"),
    )
    conversationId: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("conversationId", "conversation_id"),
    )
    # 用户选定的参考文件；由请求作用域下发，模型无法指定。
    # 用户指定一份文件，助理读取它并在此基础上生成新文件——
    # 不限于"空白模板"，任何文件都可作为蓝本。
    # 见 docs/specs/Assistant_Document_Generation.md 5.2。
    referenceFileIds: List[str] = Field(
        default_factory=list,
        validation_alias=AliasChoices("referenceFileIds", "reference_file_ids"),
    )
    messages: List[AssistantChatMessage] = Field(default_factory=list)


class ThinkingEvent(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: Literal["thinking"] = "thinking"
    text: str = ""
    durationMs: int = Field(
        default=0,
        validation_alias=AliasChoices("durationMs", "duration_ms"),
    )


class ToolCallEvent(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: Literal["tool_call"] = "tool_call"
    tool: str
    label: str
    status: Literal["running", "success", "failed"] = "success"
    summary: str = ""


class TextEvent(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: Literal["text"] = "text"
    content: str


# ---------- 文档生成提案（见 docs/specs/Assistant_Document_Generation.md 6.2 / 6.4）----------
#
# 三层校验的第一层：模型输出必须先通过这里的约束，否则不进 Java。
# 所有列表都带上限，避免超长 payload；extra="forbid" 拒绝模型夹带未定义字段。


class ParagraphPatch(BaseModel):
    """段落填充：按 index 定位，text 为替换内容。"""

    model_config = ConfigDict(extra="forbid")

    index: int = Field(ge=0, le=10_000)
    text: str = Field(max_length=10_000)
    style: Optional[str] = Field(default=None, max_length=64)


class TablePatch(BaseModel):
    """表格填充：headers 可选（不传则沿用模板表头），rows 为数据行。"""

    model_config = ConfigDict(extra="forbid")

    index: int = Field(ge=0, le=1_000)
    headers: List[str] = Field(default_factory=list, max_length=100)
    rows: List[List[str]] = Field(default_factory=list, max_length=10_000)


class DocumentContent(BaseModel):
    model_config = ConfigDict(extra="forbid")

    paragraphs: List[ParagraphPatch] = Field(default_factory=list, max_length=2_000)
    tables: List[TablePatch] = Field(default_factory=list, max_length=500)


class SectionInput(BaseModel):
    """从零创建文档时的一段内容。

    与 `ParagraphPatch` 的区别：后者按 index **替换模板里已有的段落**，
    这里没有模板，所以只表达"要写什么"，顺序即列表顺序。
    """

    model_config = ConfigDict(extra="forbid")

    heading: Optional[str] = Field(default=None, max_length=200)
    body: str = Field(default="", max_length=10_000)
    bullets: List[str] = Field(default_factory=list, max_length=200)


class SheetInput(BaseModel):
    """从零创建工作簿时的一张表。"""

    model_config = ConfigDict(extra="forbid")

    name: str = Field(default="", max_length=64)
    headers: List[str] = Field(default_factory=list, max_length=100)
    rows: List[List[str]] = Field(default_factory=list, max_length=10_000)


class CreateContent(BaseModel):
    """从零创建所需的内容。

    没有 `referenceFileId`——这正是本次增强的目的：用户说"帮我写份周报"时，
    此前因为必须绑定一份参考文件而**完全无路可走**。
    """

    model_config = ConfigDict(extra="forbid")

    title: str = Field(default="", max_length=200)
    sections: List[SectionInput] = Field(default_factory=list, max_length=500)
    sheets: List[SheetInput] = Field(default_factory=list, max_length=100)


class DocumentProposalEvent(BaseModel):
    """文档提案事件。

    只是数据，不代表文件已生成——用户确认后由 Java 执行（只读契约不变）。
    """

    model_config = ConfigDict(extra="forbid")

    type: Literal["document_proposal"] = "document_proposal"
    action: Literal["generate_document", "convert_document", "create_document"]
    # 从零创建时**没有**参考文件，因此可为空；填充/转换仍必须提供。
    referenceFileId: Optional[str] = Field(default=None, max_length=64)
    outputKind: Optional[Literal["docx", "xlsx"]] = None
    fileName: str = Field(default="", max_length=200)
    content: Optional[DocumentContent] = None
    createContent: Optional[CreateContent] = None
    targetFormat: Optional[Literal["pdf", "docx", "xlsx"]] = None


AssistantEvent = Union[ThinkingEvent, ToolCallEvent, TextEvent, DocumentProposalEvent]


class CitationDTO(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: str
    id: str
    title: str
    # 来源：GROUP=群聊收到；GENERATED=助理生成。
    # 前端据此区分标注，避免把生成物显示成"关联群聊信源"。
    source: str = "GROUP"


class AssistantChatResponseDTO(BaseModel):
    """Python -> Java response payload."""

    model_config = ConfigDict(extra="forbid")

    events: List[AssistantEvent] = Field(default_factory=list)
    citations: List[CitationDTO] = Field(default_factory=list)
    model: Optional[str] = None
    turns: int = 0
