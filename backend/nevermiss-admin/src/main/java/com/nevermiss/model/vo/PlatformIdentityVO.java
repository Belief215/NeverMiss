package com.nevermiss.model.vo;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "平台身份")
public class PlatformIdentityVO {

    @Schema(description = "平台身份ID")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long id;

    @Schema(description = "租户ID")
    private String tenantId;

    @Schema(description = "来源平台")
    private Integer platformType;

    @Schema(description = "来源平台描述")
    private String platformTypeDesc;

    @Schema(description = "OpenID")
    private String openId;

    @Schema(description = "UnionID")
    private String unionId;

    @Schema(description = "用户昵称")
    private String nickname;

    @Schema(description = "头像URL")
    private String avatarUrl;

    @Schema(description = "状态")
    private Integer status;
}
