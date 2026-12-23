package com.nevermiss.model.vo;


import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * <p>
 * AI洞察统计信息
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-24
 */
@Data
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "AI洞察统计信息")
public class InsightStatsVO {
    @Schema(description = "今日洞察个数", example = "10")
    private Long todayInsightCount;
    @Schema(description = "高优先级别个数", example = "5")
    private Long highPriorityCount;
    @Schema(description = "已处理消息数", example = "20")
    private Long processedMessageCount;

}
