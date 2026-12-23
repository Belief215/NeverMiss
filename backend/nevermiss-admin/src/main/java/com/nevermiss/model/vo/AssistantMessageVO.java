package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
public class AssistantMessageVO {

    @Schema(description = "消息 ID")
    private Long id;

    @Schema(description = "角色: user / assistant")
    private String role;

    @Schema(description = "消息正文")
    private String content;

    @Schema(description = "思考链正文（无思考链时为 null）")
    private String reasoning;

    @Schema(description = "思考耗时(ms)")
    private Integer thinkingDurationMs;

    @Schema(description = "引用来源")
    private List<AssistantCitationVO> citations;
}
