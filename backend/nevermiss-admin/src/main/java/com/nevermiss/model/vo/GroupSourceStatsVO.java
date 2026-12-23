package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "群组来源统计")
public class GroupSourceStatsVO {

    @Schema(description = "平台身份数量")
    private Integer platformIdentityCount;

    @Schema(description = "来源总数")
    private Integer sourceCount;

    @Schema(description = "监听中来源数量")
    private Integer monitoringEnabledCount;

    @Schema(description = "成员总数")
    private Integer memberCount;
}
