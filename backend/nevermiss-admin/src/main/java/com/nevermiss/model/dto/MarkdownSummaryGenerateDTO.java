package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDate;

@Data
public class MarkdownSummaryGenerateDTO {

    @Schema(description = "租户 ID", example = "tenant_default")
    private String tenantId;

    @Schema(description = "群组 ID", example = "190001")
    private Long groupId;

    @Schema(description = "总结日期，不传默认当天", example = "2026-03-30")
    private LocalDate summaryDate;
}
