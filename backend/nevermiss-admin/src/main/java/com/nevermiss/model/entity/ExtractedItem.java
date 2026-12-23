package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.*;
import com.baomidou.mybatisplus.extension.handlers.JacksonTypeHandler;
import lombok.Data;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * 提取结果实体类（AI抽取后的结构化信息）
 * 对应数据库表：extracted_item
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-24
 */
@Data
@TableName(value = "extracted_item",autoResultMap = true)
public class ExtractedItem {

    /**
     * 主键ID（雪花算法生成）
     */
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /**
     * 企业/租户ID（数据隔离核心）
     */
    private String tenantId;

    /**
     * 所属群组ID（关联 sys_group.id）
     */
    private Long groupId;

    /**
     * 来源消息ID列表（关联 raw_message.id）
     *
     */
    // 告诉 MyBatis-Plus，这个 List 在存库时自动帮我转成 JSON 字符串，查库时自动转回 List！
    @TableField(typeHandler = JacksonTypeHandler.class)
    private List<String> sourceMsgIds;

    /**
     * 负责人列表，用于前端展示
     */
    @TableField(typeHandler = JacksonTypeHandler.class)
    private List<String> owners;

    /**
     * 任务类型（如：TODO / 会议纪要 / 风险点等）
     */
    private String itemType;

    /**
     * 标题（AI提炼）
     */
    private String title;

    /**
     * 详细内容（结构化结果）
     */
    private String content;

    /**
     * 优先级（如：P0 / P1 / P2）
     */
    private String priority;

    /**
     * 截止时间
     */
    private LocalDateTime dueTime;

    /**
     * AI推理过程
     */
    private String aiReasoning;

    /**
     * 重要性评分（0~100）
     */
    private Integer importancePercentage;

    /**
     * 标签（如：技术 / 产品 / 紧急）
     */
    private String tag;

    /**
     * 关联文件数量
     */
    private Integer fileCount;

    /**
     * 状态（如：INIT / DOING / DONE / ARCHIVED）
     */
    private int status;

    /**
     * 创建时间
     */
    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;

    /**
     * 更新时间
     */
    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;


    /**
     * 判断是否为高优先级任务
     */
    public boolean isHighPriority() {
        return "P0".equalsIgnoreCase(priority) || "P1".equalsIgnoreCase(priority);
    }

    /**
     * 判断是否已完成
     */
    public boolean isDone() {
        return status == 1;
    }

    /**
     * 判断是否为空内容
     */
    public boolean isEmptyContent() {
        return content == null || content.trim().isEmpty();
    }

    /**
     * 获取内容摘要（前50字符）
     */
    public String getContentSummary() {
        if (content == null || content.isEmpty()) {
            return "[空内容]";
        }
        if (content.length() <= 50) {
            return content;
        }
        return content.substring(0, 50) + "...";
    }

    /**
     * 判断是否有关联消息
     */
//    public boolean hasSourceMessages() {
//        return sourceMessageIds != null && !sourceMessageIds.isEmpty();
//    }
}
