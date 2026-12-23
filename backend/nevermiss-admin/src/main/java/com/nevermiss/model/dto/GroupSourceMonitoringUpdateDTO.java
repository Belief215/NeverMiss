package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "群组来源监听状态更新请求")
public class GroupSourceMonitoringUpdateDTO {

    @Schema(description = "平台身份ID")
    private Long platformIdentityId;

    @Schema(description = "是否开启监听")
    private Boolean monitoringEnabled;
}
