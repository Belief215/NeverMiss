package com.nevermiss.model.query;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDate;
import java.util.List;

/**
 * 历史页条目查询对象（见 docs/specs/Summary_History_Page_Design.md 7.1 / 7.5）。
 *
 * <p>检索范围仅限标题 / 文件名 / 群聊名，不含原始消息全文（已决策首期不启用）。
 * groupIds 由 Controller 依据当前主账号可见范围填充，前端不得传入身份归属参数。
 */
@Data
@Schema(description = "历史条目查询对象")
public class HistoryQuery {
    @Schema(description = "当前账号可访问的群组ID集合（由后端填充）")
    private List<Long> groupIds;
    @Schema(description = "关键词，匹配标题 / 内容中的文件名 / 群聊名")
    private String keyword;
    @Schema(description = "内容类型过滤：TASK / SCHEDULE / FILE / INSIGHT，多个以逗号分隔或多次传参")
    private List<String> types;
    @Schema(description = "时间范围起（含），按 created_at 过滤")
    private LocalDate from;
    @Schema(description = "时间范围止（含），按 created_at 过滤")
    private LocalDate to;
    @Schema(description = "分页页码", example = "1")
    private Integer current;
    @Schema(description = "分页大小", example = "20")
    private Integer size;

    /** 当前页码，小于 1 时返回 1。 */
    public int getCurrentSafe() {
        return current == null || current <= 0 ? 1 : current;
    }

    /** 每页大小，小于 1 时返回 20；上限 100 防止一次拉取过多。 */
    public int getSizeSafe() {
        if (size == null || size <= 0) {
            return 20;
        }
        return Math.min(size, 100);
    }
}
