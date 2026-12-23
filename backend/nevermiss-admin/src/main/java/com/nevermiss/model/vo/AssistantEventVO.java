package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

/**
 * One ordered event in the assistant response stream.
 * Fields are optional and depend on `type`.
 */
@Data
public class AssistantEventVO {

    @Schema(description = "事件类型: thinking / tool_call / text")
    private String type;

    @Schema(description = "thinking: 思考文案; text: 回答正文")
    private String content;

    // thinking
    private Integer durationMs;

    // tool_call
    private String tool;
    private String label;
    private String status;
    private String summary;

    @Schema(description = "兼容前端 thinking.text 字段")
    private String text;
}
