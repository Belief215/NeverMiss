package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "可授权来源平台")
public class GroupSourceAuthorizationPlatformVO {

    @Schema(description = "平台类型")
    private Integer platformType;

    @Schema(description = "平台类型描述")
    private String platformTypeDesc;

    @Schema(description = "是否支持授权")
    private Boolean enabled;

    @Schema(description = "不可用原因")
    private String disabledReason;
}
