package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

/**
 * <p>
 * 用户列表视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户列表")
public class UserListVO {
    
    @Schema(description = "用户列表")
    private List<UserVO> list;
    
    @Schema(description = "当前页码", example = "1")
    private Integer pageNum;
    
    @Schema(description = "每页大小", example = "20")
    private Integer pageSize;
    
    @Schema(description = "总记录数", example = "100")
    private Long total;
    
    @Schema(description = "总页数", example = "5")
    private Integer pages;
    
    @Schema(description = "统计信息")
    private Statistics statistics;
    
    /**
     * 统计信息内部类
     */
    @Data
    @Schema(description = "用户统计信息")
    public static class Statistics {
        
        @Schema(description = "总用户数", example = "100")
        private Long totalUsers;
        
        @Schema(description = "正常用户数", example = "95")
        private Long normalUsers;
        
        @Schema(description = "禁用用户数", example = "5")
        private Long disabledUsers;
        
        @Schema(description = "飞书用户数", example = "60")
        private Long feishuUsers;
        
        @Schema(description = "企业微信用户数", example = "40")
        private Long weworkUsers;
        
        @Schema(description = "今日新增用户", example = "3")
        private Long todayNewUsers;
        
        @Schema(description = "有邮箱用户数", example = "80")
        private Long usersWithEmail;
        
        @Schema(description = "有手机号用户数", example = "75")
        private Long usersWithMobile;
        
        @Schema(description = "活跃用户数（今日有消息）", example = "25")
        private Long activeUsers;
        
        @Schema(description = "平均群组数", example = "2.5")
        private Double avgGroupsPerUser;
        
        @Schema(description = "平均消息数", example = "45.6")
        private Double avgMessagesPerUser;
    }
    
    // ========== 业务方法 ==========
    
    /**
     * 获取当前页记录数
     */
    public int getCurrentSize() {
        return list != null ? list.size() : 0;
    }
    
    /**
     * 判断是否有上一页
     */
    public boolean hasPreviousPage() {
        return pageNum != null && pageNum > 1;
    }
    
    /**
     * 判断是否有下一页
     */
    public boolean hasNextPage() {
        return pageNum != null && pages != null && pageNum < pages;
    }
    
    /**
     * 获取上一页页码
     */
    public Integer getPreviousPage() {
        return hasPreviousPage() ? pageNum - 1 : null;
    }
    
    /**
     * 获取下一页页码
     */
    public Integer getNextPage() {
        return hasNextPage() ? pageNum + 1 : null;
    }
    
    /**
     * 初始化统计信息
     */
    public void initStatistics() {
        if (statistics == null) {
            statistics = new Statistics();
        }
    }
    
    /**
     * 计算统计信息
     */
    public void calculateStatistics() {
        if (list == null || list.isEmpty()) {
            return;
        }
        
        initStatistics();
        
        long totalUsers = list.size();
        long normalUsers = 0;
        long disabledUsers = 0;
        long feishuUsers = 0;
        long weworkUsers = 0;
        long usersWithEmail = 0;
        long usersWithMobile = 0;
        
        for (UserVO user : list) {
            if (user.getNormal()) {
                normalUsers++;
            } else {
                disabledUsers++;
            }
            
            if (user.getPlatformType() != null) {
                if (user.getPlatformType() == 1) {
                    feishuUsers++;
                } else if (user.getPlatformType() == 2) {
                    weworkUsers++;
                }
            }
            
            if (user.getEmail() != null && !user.getEmail().trim().isEmpty()) {
                usersWithEmail++;
            }
            
            if (user.getMobile() != null && !user.getMobile().trim().isEmpty()) {
                usersWithMobile++;
            }
        }
        
        statistics.setTotalUsers(totalUsers);
        statistics.setNormalUsers(normalUsers);
        statistics.setDisabledUsers(disabledUsers);
        statistics.setFeishuUsers(feishuUsers);
        statistics.setWeworkUsers(weworkUsers);
        statistics.setUsersWithEmail(usersWithEmail);
        statistics.setUsersWithMobile(usersWithMobile);
    }
}