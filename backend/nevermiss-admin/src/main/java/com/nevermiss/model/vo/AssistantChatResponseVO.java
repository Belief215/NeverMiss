package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
public class AssistantChatResponseVO {

    @Schema(description = "会话 ID")
    private String conversationId;

    @Schema(description = "有序事件流: thinking / tool_call / text")
    private List<AssistantEventVO> events;

    @Schema(description = "引用来源")
    private List<AssistantCitationVO> citations;

    @Schema(description = "模型标识")
    private String model;

    @Schema(description = "实际推理轮次")
    private Integer turns;
}
