package com.nevermiss.model.query;

import com.nevermiss.common.enums.InsightFilterType;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "Ai洞察查询对象")
public class InsightQuery {
    @Schema(description = "用户ID",example = "2034528184360169473")
    private Long userId;
    @Schema(description = "查询条件", example = "ALL/DEADLINE/TASK/URGENT/FILE/SCHEDULE")
    private InsightFilterType filterType;
    @Schema(description = "分页页码",example = "1")
    private Integer current;
    @Schema(description = "分页大小",example = "10")
    private Integer size;


    /**
     *  获取当前页码，如果小于1则返回1
     * @return
     */
    public int getCurrentSafe() {
        return current == null || current <= 0 ? 1 : current;
    }

    /**
     *  获取每页大小，如果小于1则返回10
     * @return
     */
    public int getSizeSafe() {
        return size == null || size <= 0 ? 10 : size;
    }
}
