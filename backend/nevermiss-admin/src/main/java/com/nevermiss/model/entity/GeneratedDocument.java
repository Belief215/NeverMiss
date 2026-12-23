package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * 助理生成的文档。
 *
 * <p>与 {@link SysFile} 分表存放，理由见 {@code docs/specs/Assistant_Document_Generation.md} 第 8 节：
 * {@code sys_file} 的语义是「群聊收到的文件」，其 {@code message_id} /
 * {@code sender_open_id} / {@code platform_type} 均来自群消息；而生成物没有这些来源。
 * 更关键的是 {@code FileSyncJob} 会扫描 {@code sys_file.sync_status = 0} 去平台拉取文件——
 * 生成物会被反复误认领。分表让该风险从结构上消失。
 */
@Data
@TableName("generated_document")
public class GeneratedDocument {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 所属主账号。 */
    private Long accountId;

    /** 模板所在群组，可空（模板可能来自私聊等场景）。 */
    private Long groupId;

    /** 来源类型：1-模板生成，2-格式转换。 */
    private Integer sourceType;

    /** 来源文件 ID（模板或转换源），便于追溯。 */
    private Long sourceFileId;

    private String fileName;

    /** 输出格式：docx / xlsx / pdf。 */
    private String kind;

    private String storagePath;

    private Long fileSize;

    private LocalDateTime createdAt;

    /** 来源类型常量：按模板生成。 */
    public static final int SOURCE_GENERATE = 1;
    /** 来源类型常量：格式转换。 */
    public static final int SOURCE_CONVERT = 2;
    /**
     * 来源类型常量：从零创建。
     *
     * <p>与前两者的区别是没有来源文件也没有来源群组——用户要的是一份全新文档，
     * 而不是基于某份材料加工。`source_file_id` 与 `group_id` 因此都为空。
     */
    public static final int SOURCE_CREATE = 3;
}
