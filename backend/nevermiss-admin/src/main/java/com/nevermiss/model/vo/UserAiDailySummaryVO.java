package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Data
public class UserAiDailySummaryVO {

    @Schema(description = "记录 ID")
    private Long id;

    @Schema(description = "摘要日期")
    private LocalDate summaryDate;

    @Schema(description = "摘要文本")
    private String summaryText;

    @Schema(description = "状态: 0-未生成, 1-生成中, 2-已生成, 3-生成失败")
    private Integer status;

    @Schema(description = "状态文案")
    private String statusText;

    @Schema(description = "失败原因")
    private String errorMessage;

    @Schema(description = "是否为当天摘要")
    private Boolean today;

    @Schema(description = "生成完成时间")
    private LocalDateTime generatedAt;
}
