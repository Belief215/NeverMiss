package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * <p>
 * 用户创建数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户创建参数")
public class UserCreateDTO {
    
    @Schema(description = "租户ID", required = true, example = "tenant_001")
    @NotBlank(message = "租户ID不能为空")
    @Size(max = 64, message = "租户ID长度不能超过64个字符")
    private String tenantId;
    
    @Schema(description = "来源平台：1-飞书, 2-企业微信", required = true, example = "1")
    @NotNull(message = "平台类型不能为空")
    private Integer platformType;
    
    @Schema(description = "第三方平台唯一标识", required = true, example = "ou_123456")
    @NotBlank(message = "OpenID不能为空")
    @Size(max = 128, message = "OpenID长度不能超过128个字符")
    private String openId;
    
    @Schema(description = "跨应用唯一标识", example = "union_123456")
    @Size(max = 128, message = "UnionID长度不能超过128个字符")
    private String unionId;
    
    @Schema(description = "用户真实姓名/昵称", required = true, example = "张三")
    @NotBlank(message = "用户昵称不能为空")
    @Size(max = 64, message = "用户昵称长度不能超过64个字符")
    private String nickname;
    
    @Schema(description = "头像URL", example = "https://example.com/avatar.jpg")
    @Size(max = 512, message = "头像URL长度不能超过512个字符")
    private String avatarUrl;
    
    @Schema(description = "企业邮箱", example = "zhangsan@company.com")
    @Size(max = 128, message = "邮箱长度不能超过128个字符")
    @Pattern(regexp = "^[A-Za-z0-9+_.-]+@(.+)$", message = "邮箱格式不正确")
    private String email;
    
    @Schema(description = "手机号", example = "13800138000")
    @Size(max = 20, message = "手机号长度不能超过20个字符")
    @Pattern(regexp = "^1[3-9]\\d{9}$", message = "手机号格式不正确")
    private String mobile;
    
    @Schema(description = "状态：1-正常, 0-禁用, 2-非激活", example = "2")
    private Integer status = 2;
    
    // ========== 业务方法 ==========
    
    /**
     * 验证用户创建参数
     */
    public boolean isValid() {
        return tenantId != null && !tenantId.trim().isEmpty() &&
               platformType != null &&
               openId != null && !openId.trim().isEmpty() &&
               nickname != null && !nickname.trim().isEmpty();
    }
    
    /**
     * 获取用户标识（用于日志和调试）
     */
    public String getUserIdentifier() {
        return String.format("%s:%s:%s", tenantId, platformType, openId);
    }
}
