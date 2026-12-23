package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * <p>
 * 用户更新数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户更新参数")
public class UserUpdateDTO {
    
    @Schema(description = "用户ID", required = true, example = "123456789")
    @NotNull(message = "用户ID不能为空")
    private Long id;
    
    @Schema(description = "租户ID", example = "tenant_001")
    @Size(max = 64, message = "租户ID长度不能超过64个字符")
    private String tenantId;
    
    @Schema(description = "用户真实姓名/昵称", example = "张三（已更新）")
    @Size(max = 64, message = "用户昵称长度不能超过64个字符")
    private String nickname;
    
    @Schema(description = "头像URL", example = "https://example.com/new-avatar.jpg")
    @Size(max = 512, message = "头像URL长度不能超过512个字符")
    private String avatarUrl;
    
    @Schema(description = "企业邮箱", example = "zhangsan.new@company.com")
    @Size(max = 128, message = "邮箱长度不能超过128个字符")
    @Pattern(regexp = "^[A-Za-z0-9+_.-]+@(.+)$", message = "邮箱格式不正确")
    private String email;
    
    @Schema(description = "手机号", example = "13900139000")
    @Size(max = 20, message = "手机号长度不能超过20个字符")
    @Pattern(regexp = "^1[3-9]\\d{9}$", message = "手机号格式不正确")
    private String mobile;
    
    @Schema(description = "状态：1-正常, 0-禁用, 2-非激活", example = "1")
    private Integer status;
    
    @Schema(description = "UnionID", example = "union_123456_new")
    @Size(max = 128, message = "UnionID长度不能超过128个字符")
    private String unionId;
    
    // ========== 业务方法 ==========
    
    /**
     * 验证更新参数是否有效
     */
    public boolean hasUpdateFields() {
        return tenantId != null || nickname != null || avatarUrl != null || 
               email != null || mobile != null || status != null || unionId != null;
    }
    
    /**
     * 验证邮箱格式
     */
    public boolean isEmailValid() {
        if (email == null || email.trim().isEmpty()) {
            return true; // 空邮箱视为有效（允许清空）
        }
        return email.matches("^[A-Za-z0-9+_.-]+@(.+)$");
    }
    
    /**
     * 验证手机号格式
     */
    public boolean isMobileValid() {
        if (mobile == null || mobile.trim().isEmpty()) {
            return true; // 空手机号视为有效（允许清空）
        }
        return mobile.matches("^1[3-9]\\d{9}$");
    }
}
