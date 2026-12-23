package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.io.Serializable;

@Data
@Schema(description = "AI批次死信废弃请求参数")
public class AiBatchDiscardRequest implements Serializable {

    @Schema(description = "批次全局唯一标识", requiredMode = Schema.RequiredMode.REQUIRED, example = "batch-uuid-001")
    private String batchId;
}
