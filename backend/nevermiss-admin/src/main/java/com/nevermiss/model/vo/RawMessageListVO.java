package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

/**
 * <p>
 * 原始消息列表视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "原始消息列表")
public class RawMessageListVO {
    
    @Schema(description = "消息列表")
    private List<RawMessageVO> list;
    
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
    @Schema(description = "消息统计信息")
    public static class Statistics {
        
        @Schema(description = "总消息数", example = "100")
        private Long totalMessages;
        
        @Schema(description = "今日消息数", example = "10")
        private Long todayMessages;
        
        @Schema(description = "回复消息数", example = "25")
        private Long replyMessages;
        
        @Schema(description = "空消息数", example = "5")
        private Long emptyMessages;
        
        @Schema(description = "已处理消息数", example = "80")
        private Long processedMessages;
        
        @Schema(description = "未处理消息数", example = "20")
        private Long unprocessedMessages;
        
        @Schema(description = "平均消息长度", example = "45.6")
        private Double avgMessageLength;
        
        @Schema(description = "最活跃发送人", example = "张三")
        private String mostActiveSender;
        
        @Schema(description = "最活跃发送人消息数", example = "15")
        private Long mostActiveSenderCount;
    }

    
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
}