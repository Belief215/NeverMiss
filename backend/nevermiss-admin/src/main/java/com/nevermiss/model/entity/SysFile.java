package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * 核心多模态资产表 (SysFile)
 * 职责：
 * 记录飞书/钉钉等平台产生的文件、图片元数据。
 * 追踪异步下载与上传的状态 (syncStatus)。
 * 作为 AI 知识库的底层物料，桥接原始消息与 AI 提炼结果。
 */
@Data
@TableName("sys_file")
public class SysFile {

    // 采用雪花算法自动生成全局唯一 ID，方便后续分库分表
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    // 租户隔离，SaaS 系统的绝对底线
    private String tenantId;
    // 关联的群组 ID，用于做权限隔离（只有在这个群里的人才能看这个文件）
    private Long groupId;
    // 原始消息 ID，方便前端做“跳转至群聊上下文”
    private String messageId;
    //核心纽带：关联的 AI 提炼任务 ID。
    // 如果这个文件被判定为一个 Task，这个字段就指向 biz_task 表。
    private Long extractedItemId;
    // 谁发的文件 (关联 sys_user)
    private String senderOpenId;
    // 来源平台 (1-飞书, 2-钉钉, 等)
    private Integer platformType;

    // 资产类型：image(图片), file(普通文件), folder(文件夹)
    private String fileType;
    // 飞书专属图片 Key (飞书接口里图片和文件是两套 Key，分开存更清晰)
    private String imageKey;
    // 飞书专属文件 Key (用于调用飞书 API 下载源文件)
    private String fileKey;
    // 原始文件名（极其重要！AI 经常需要靠文件名来判断文件是"需求文档"还是"发票"）
    private String fileName;



    // 文件在我们自己服务器/对象存储上的真实物理路径 (如: /2026/03/30/xxx.pdf)
    private Long fileSize;
    private String storagePath;
    // 暴露给前端或 AI 知识库的访问链接 (可以是 CDN 链接，或 MinIO 的 5 分钟预签名安全链接)
    private String accessUrl;

    // 异步流转状态：
    // 0: 待同步 (刚收到飞书事件，还未下载)
    // 1: 同步中 (正在从飞书下载或向 MinIO 上传)
    // 2: 同步成功 (accessUrl 已可用)
    // 3: 同步失败 (文件已过期或网络异常，进入死信重试队列)
    private Integer syncStatus;
    // MyBatis-Plus 自动填充：创建时间
    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
    // MyBatis-Plus 自动填充：更新时间
    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;
}
