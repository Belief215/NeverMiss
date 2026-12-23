package com.nevermiss.model.query;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
@Schema(description = "首页工作日程")
public class HomeWorkScheduleQuery {
    @Schema(description = "用户ID", example = "2034528184360169473")
    private Long userId;

    @Schema(description = "当前账号可访问的群组ID集合")
    private List<Long> groupIds;

    @Schema(description = "月份或日期，支持 yyyy-MM / yyyy-MM-dd", example = "2026-04")
    private String date;
}
