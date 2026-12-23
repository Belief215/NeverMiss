package com.nevermiss.model.query;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
@Schema(description = "今日关键任务查询对象")
public class HomeTodayKeyTaskQuery {
    @Schema(description = "用户ID",example = "2034528184360169473")
    private Long userId;
    @Schema(description = "当前账号可访问的群组ID集合")
    private List<Long> groupIds;
    @Schema(description = "分页页码",example = "1")
    private Integer current;
    @Schema(description = "分页大小",example = "5")//最多5个不然会破坏前端展示效果
    private Integer size;

}
