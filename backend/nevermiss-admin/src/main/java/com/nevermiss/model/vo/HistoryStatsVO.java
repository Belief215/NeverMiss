package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * 历史页统计信息（见 docs/specs/Summary_History_Page_Design.md 4.6）。
 *
 * <p>口径说明：均作用于**当前筛选范围**（关键词 / 类型 / 时间范围）。
 * 其中 {@code messageCount} 为来源消息**跨条目去重后**的数量，不可用
 * {@code source_msg_ids} 长度直接累加——多条条目可能引用同一条原始消息。
 */
@Data
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "历史页统计信息")
public class HistoryStatsVO {
    @Schema(description = "当前范围内的历史条目数", example = "8")
    private Long recordCount;
    @Schema(description = "当前范围内的文件类条目数（item_type=FILE）", example = "5")
    private Long fileCount;
    @Schema(description = "去重后的来源群聊数", example = "1")
    private Long groupCount;
    @Schema(description = "跨条目去重后的来源消息数", example = "17")
    private Long messageCount;
}
