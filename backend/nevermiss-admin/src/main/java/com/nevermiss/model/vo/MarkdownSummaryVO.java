package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Data
public class MarkdownSummaryVO {

    @Schema(description = "记录 ID", example = "190001")
    private Long id;

    @Schema(description = "租户 ID", example = "tenant_default")
    private String tenantId;

    @Schema(description = "群组 ID", example = "190001")
    private Long groupId;

    @Schema(description = "群组名称", example = "产品研发群")
    private String groupName;

    @Schema(description = "平台类型", example = "飞书")
    private String platformType;

    @Schema(description = "总结日期", example = "2026-03-30")
    private LocalDate summaryDate;

    @Schema(description = "Markdown 内容")
    private String content;

    @Schema(description = "来源消息 ID 列表")
    private String sourceMessageIds;

    @Schema(description = "更新时间")
    private LocalDateTime updatedAt;
}
