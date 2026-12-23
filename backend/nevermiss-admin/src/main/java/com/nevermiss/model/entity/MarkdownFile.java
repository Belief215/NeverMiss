package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * Markdown文件实体类
 * 对应数据库表：markdown_file
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-29
 */
@Data
@TableName(value = "markdown_file", autoResultMap = true)
public class MarkdownFile {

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
     * 文件名称
     */
    private String fileName;

    /**
     * 文件路径（相对路径）
     */
    private String filePath;

    /**
     * markdown内容
     */
    private String content;

    /**
     * 文件大小（字节数）
     */
    private Long fileSize;

    /**
     * 文件类型扩展名（如：.md）
     */
    private String fileExtension;

    /**
     * 关联的提取项ID（关联 extracted_item.id，可选）
     */
    private Long extractedItemId;

    /**
     * 源消息ID列表（关联 raw_message.id，可选）
     */
    private String sourceMessageIds;

    /**
     * 版本号（用于乐观锁）
     */
    @Version
    private Integer version;

    /**
     * 状态（0: 正常, 1: 已删除, 2: 归档）
     */
    private Integer status;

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
     * 创建人ID
     */
    private Long createdBy;

    /**
     * 更新人ID
     */
    private Long updatedBy;

    /**
     * 文件哈希值（用于去重）
     */
    private String fileHash;

    /**
     * 是否为模板文件
     */
    private Boolean isTemplate;

    /**
     * 模板类型（如：会议纪要、任务清单等）
     */
    private String templateType;

    /**
     * 标签（多个标签用逗号分隔）
     */
    private String tags;

    /**
     * 描述信息
     */
    private String description;

    /**
     * 判断文件是否已删除
     */
    public boolean isDeleted() {
        return status != null && status == 1;
    }

    /**
     * 判断文件是否为模板
     */
    public boolean isTemplateFile() {
        return isTemplate != null && isTemplate;
    }

    /**
     * 获取文件完整名称（包含扩展名）
     */
    public String getFullFileName() {
        if (fileName == null) {
            return null;
        }
        if (fileExtension != null && !fileExtension.isEmpty()) {
            return fileName + fileExtension;
        }
        return fileName;
    }

    /**
     * 获取内容摘要（前100字符）
     */
    public String getContentSummary() {
        if (content == null || content.isEmpty()) {
            return "[空内容]";
        }
        if (content.length() <= 100) {
            return content;
        }
        return content.substring(0, 100) + "...";
    }
}