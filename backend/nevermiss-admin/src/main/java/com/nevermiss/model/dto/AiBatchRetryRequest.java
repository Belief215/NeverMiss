package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.io.Serializable;

@Data
@Schema(description = "AI批次死信重试请求参数")
public class AiBatchRetryRequest implements Serializable {

    @Schema(description = "批次全局唯一标识", requiredMode = Schema.RequiredMode.REQUIRED, example = "batch-uuid-001")
    private String batchId;

    @Schema(description = "是否重置重试计数", example = "true")
    private Boolean resetAttempts = true;
}
