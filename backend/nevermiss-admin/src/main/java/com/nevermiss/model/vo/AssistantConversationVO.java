package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

@Data
public class AssistantConversationVO {

    @Schema(description = "会话 ID")
    private String conversationId;

    @Schema(description = "会话标题")
    private String title;

    @Schema(description = "消息条数")
    private Integer messageCount;

    @Schema(description = "最后一条消息时间")
    private LocalDateTime lastMessageAt;
}
