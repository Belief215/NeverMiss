package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
@Schema(description = "主账号登录结果")
public class LoginVO {

    @Schema(description = "NeverMiss 主账号ID")
    private Long accountId;

    @Schema(description = "手机号")
    private String mobile;

    @Schema(description = "昵称")
    private String nickname;

    @Schema(description = "头像URL")
    private String avatarUrl;

    @Schema(description = "主账号状态")
    private Integer status;

    @Schema(description = "登录令牌")
    private String token;

    @Schema(description = "令牌类型", example = "Bearer")
    private String tokenType;

    @Schema(description = "已绑定平台身份")
    private List<PlatformIdentityVO> platformIdentities;
}
