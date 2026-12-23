from pydantic import AliasChoices, BaseModel, ConfigDict, Field
from typing import List, Literal, Optional, Union


# 接收 Java 传来的单条消息
class AiMessageItem(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    msgId: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("msgId", "msg_id", "messageId", "message_id", "id"),
    )
    time: Optional[str] = None
    senderName: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("senderName", "sender_name"),
    )
    content: Optional[str] = None
    messageType: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("messageType", "message_type"),
    )
    imageKey: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("imageKey", "image_key"),
    )
    fileKey: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("fileKey", "file_key"),
    )
    fileName: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("fileName", "file_name"),
    )
    parentId: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("parentId", "parent_id"),
    )


class HistoryTask(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    id: int
    item_type: str = Field(default="TASK", validation_alias=AliasChoices("item_type", "itemType"))
    title: str = ""
    content: str = ""
    owners: List[str] = Field(default_factory=list)
    priority: str = "P2"
    due_time: Optional[Union[str, int, float]] = Field(
        default=None,
        validation_alias=AliasChoices("due_time", "dueTime"),
    )
    source_messages: List[AiMessageItem] = Field(
        default_factory=list,
        validation_alias=AliasChoices("source_messages", "sourceMessages"),
    )


# 接收 Java 传来的总包
class AiBatchRequestDTO(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    groupId: int = Field(validation_alias=AliasChoices("groupId", "group_id"))
    tenantId: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("tenantId", "tenant_id"),
    )
    batchId: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("batchId", "batch_id"),
    )
    protocolVersion: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("protocolVersion", "protocol_version"),
    )
    asOf: Optional[str] = Field(
        default=None,
        validation_alias=AliasChoices("asOf", "as_of"),
    )
    timezone: Optional[str] = None
    attempt: Optional[int] = None
    messages: List[AiMessageItem] = Field(default_factory=list)
    extractedItems: List[HistoryTask] = Field(
        default_factory=list,
        validation_alias=AliasChoices("extractedItems", "extracted_items"),
    )


# 返回给 Java 的提取结果
class ExtractedTaskItem(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)

    item_type: Literal["TASK", "SCHEDULE", "FILE", "INSIGHT"] = Field(
        validation_alias=AliasChoices("item_type", "itemType")
    )
    title: str = Field(min_length=1, max_length=255, description="一句话标题")
    content: str = Field(min_length=1, max_length=8000, description="详细描述")
    priority: Literal["P0", "P1", "P2"] = Field(description="优先级：P0/P1/P2")
    due_time: Optional[str] = Field(
        default=None,
        pattern=r"^\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}$",
        validation_alias=AliasChoices("due_time", "dueTime"),
        description="截止时间，格式 yyyy-MM-dd HH:mm:ss",
    )
    ai_reasoning: str = Field(
        min_length=1,
        max_length=4000,
        validation_alias=AliasChoices("ai_reasoning", "aiReasoning"),
        description="AI 提取这条任务的逻辑/理由",
    )
    source_msg_ids: List[str] = Field(
        min_length=1,
        max_length=100,
        validation_alias=AliasChoices("source_msg_ids", "sourceMsgIds"),
        description="该任务关联的原始消息 ID 列表",
    )
    importance_percentage: int = Field(
        ge=0,
        le=100,
        validation_alias=AliasChoices("importance_percentage", "importancePercentage"),
        description="重要度打分 0-100",
    )
    tag: Optional[str] = Field(default=None, max_length=255)
    file_count: int = Field(
        default=0,
        ge=0,
        le=100,
        validation_alias=AliasChoices("file_count", "fileCount"),
        description="文件数量",
    )
    owners: List[str] = Field(default_factory=list, max_length=50, description="负责人名字数组")
    action: Literal[0, 1, 2] = Field(description="任务状态：0-新建，1-更新/跟进，2-标记完成")
    target_id: Optional[int] = Field(
        default=None,
        gt=0,
        validation_alias=AliasChoices("target_id", "targetId"),
        description="action 为 1 或 2 时指向历史任务 ID；action 为 0 时为 null",
    )


# 最终返回给 Java 的大 JSON
class AiBatchResponseDTO(BaseModel):
    data: List[ExtractedTaskItem]


class DailySummaryItem(BaseModel):
    id: int
    groupId: Optional[int] = None
    groupName: Optional[str] = None
    itemType: Optional[str] = None
    title: str
    content: Optional[str] = None
    priority: Optional[str] = None
    dueTime: Optional[str] = None
    owners: List[str] = Field(default_factory=list)
    status: Optional[int] = None
    tag: Optional[str] = None
    fileCount: Optional[int] = 0
    importancePercentage: Optional[int] = None
    createdAt: Optional[str] = None


class DailySummaryRequestDTO(BaseModel):
    summaryDate: str
    items: List[DailySummaryItem] = Field(default_factory=list)


class DailySummaryResponseDTO(BaseModel):
    summaryText: str


# 定义接收请求的数据格式
class ChatRequest(BaseModel):
    text: str


# 定义小模型响应数据格式
class IsTaskResult(BaseModel):
    is_task: bool
    raw_result: str
    original_text: str
