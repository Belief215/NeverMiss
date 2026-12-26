package com.nevermiss.model.vo;

import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.Map;

/**
 * One ordered event in the assistant response stream.
 * Fields are optional and depend on `type`.
 */
@Data
@JsonInclude(JsonInclude.Include.NON_NULL)
public class AssistantEventVO {

    @Schema(description = "事件类型: thinking / tool_call / document_proposal / text")
    private String type;

    @Schema(description = "thinking/text 为字符串正文；document_proposal 为填充内容对象")
    private Object content;

    // thinking
    private Integer durationMs;

    // tool_call
    private String tool;
    private String label;
    private String status;
    private String summary;

    @Schema(description = "兼容前端 thinking.text 字段")
    private String text;

    // document_proposal（非流式回退路径与 SSE 保持同一事件契约）
    private String action;
    private String referenceFileId;
    private String outputKind;
    private String fileName;
    private Map<String, Object> createContent;
    private String targetFormat;
}
