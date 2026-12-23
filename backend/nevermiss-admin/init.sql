SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS `never-miss` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE `never-miss`;

DROP TABLE IF EXISTS `ai_batch_operation`;
DROP TABLE IF EXISTS `ai_batch_message`;
DROP TABLE IF EXISTS `ai_batch`;
DROP TABLE IF EXISTS `extracted_item_file_relation`;
DROP TABLE IF EXISTS `sys_file`;
DROP TABLE IF EXISTS `extracted_item`;
DROP TABLE IF EXISTS `raw_message`;
DROP TABLE IF EXISTS `sys_user_group_relation`;
DROP TABLE IF EXISTS `sys_group`;
DROP TABLE IF EXISTS `sys_user`;
DROP TABLE IF EXISTS `sys_account`;
DROP TABLE IF EXISTS `assistant_message`;
DROP TABLE IF EXISTS `assistant_conversation`;
DROP TABLE IF EXISTS `user_ai_daily_summary`;
DROP TABLE IF EXISTS `markdown_file`;

CREATE TABLE `sys_account` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `mobile` varchar(20) NOT NULL COMMENT '登录手机号',
    `nickname` varchar(64) DEFAULT NULL COMMENT '主账号昵称',
    `avatar_url` varchar(512) DEFAULT NULL COMMENT '主账号头像URL',
    `status` tinyint(4) NOT NULL DEFAULT '1' COMMENT '状态: 1-正常, 0-禁用',
    `created_at` datetime NOT NULL COMMENT '创建时间',
    `updated_at` datetime NOT NULL COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_mobile` (`mobile`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='NeverMiss主账号表';

CREATE TABLE `sys_user` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `account_id` bigint(20) DEFAULT NULL COMMENT 'NeverMiss主账号ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `platform_type` tinyint(4) NOT NULL COMMENT '平台类型: 1-飞书, 2-企业微信',
    `open_id` varchar(128) NOT NULL COMMENT '第三方平台唯一标识',
    `union_id` varchar(128) DEFAULT NULL COMMENT '跨应用唯一标识',
    `nickname` varchar(64) NOT NULL COMMENT '昵称',
    `avatar_url` varchar(512) DEFAULT NULL COMMENT '头像URL',
    `email` varchar(128) DEFAULT NULL COMMENT '邮箱',
    `mobile` varchar(20) DEFAULT NULL COMMENT '手机号',
    `status` tinyint(4) DEFAULT '2' COMMENT '状态: 1-正常, 0-禁用, 2-非激活',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_platform_openid` (`platform_type`, `open_id`),
    KEY `idx_account_id` (`account_id`),
    KEY `idx_tenant_id` (`tenant_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='企业授权用户表';

CREATE TABLE `sys_group` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `platform_type` tinyint(4) NOT NULL COMMENT '平台类型: 1-飞书, 2-企业微信',
    `open_chat_id` varchar(128) NOT NULL COMMENT '第三方平台群聊ID',
    `name` varchar(128) NOT NULL COMMENT '群名称',
    `member_count` int(11) DEFAULT '0' COMMENT '成员总数',
    `avatar_url` varchar(512) DEFAULT NULL COMMENT '群头像URL',
    `owner_id` varchar(128) DEFAULT NULL COMMENT '群主平台ID（飞书为 open_id）',
    `owner_name` varchar(128) DEFAULT NULL COMMENT '群主显示名（同步时解析，仅用于展示）',
    `status` tinyint(4) DEFAULT '1' COMMENT '状态: 1-正常, 0-解散/机器人移出',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_platform_chatid` (`platform_type`, `open_chat_id`),
    KEY `idx_tenant_id` (`tenant_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='企业授权群组表';

CREATE TABLE `sys_user_group_relation` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `user_id` bigint(20) NOT NULL COMMENT '用户ID',
    `group_id` bigint(20) NOT NULL COMMENT '群组ID',
    `is_monitoring` tinyint(4) DEFAULT '1' COMMENT '是否监控: 1-开启, 0-关闭',
    `join_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '加入时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_user_group` (`user_id`, `group_id`),
    KEY `idx_user_id` (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户与群组关系表';

CREATE TABLE `raw_message` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `group_id` bigint(20) NOT NULL COMMENT '所属群组ID',
    `idempotency_key` varchar(128) NOT NULL COMMENT '幂等键',
    `platform_type` tinyint(4) NOT NULL COMMENT '平台类型',
    `event_id` varchar(128) DEFAULT NULL COMMENT '第三方事件ID',
    `message_id` varchar(128) NOT NULL COMMENT '第三方消息ID',
    `parent_id` varchar(128) DEFAULT NULL COMMENT '父消息ID',
    `sender_open_id` varchar(128) NOT NULL COMMENT '发送人OpenID',
    `text` text COMMENT '文本消息内容',
    `message_type` varchar(32) NOT NULL DEFAULT 'text' COMMENT '消息类型: text/image/file/folder',
    `image_key` varchar(255) DEFAULT NULL COMMENT '飞书图片资源标识',
    `file_key` varchar(255) DEFAULT NULL COMMENT '飞书文件资源标识',
    `file_name` varchar(255) DEFAULT NULL COMMENT '文件名称',
    `raw_payload` text COMMENT '飞书原始消息体',
    `processed` tinyint(4) DEFAULT '0' COMMENT '0-未处理, 1-处理中, 2-处理成功, 3-处理失败',
    `text_hash` char(64) DEFAULT NULL COMMENT '文本SHA256哈希',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '入库时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_idempotency` (`idempotency_key`),
    KEY `idx_group_status` (`group_id`, `processed`),
    KEY `idx_message_id` (`message_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='原始消息流水表';

CREATE TABLE `ai_batch` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `batch_id` varchar(64) NOT NULL COMMENT '应用生成的批次ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `group_id` bigint(20) NOT NULL COMMENT '群组ID（DAILY_SUMMARY 类型时为 0）',
    `batch_type` varchar(32) NOT NULL DEFAULT 'GROUP_AI' COMMENT '批次类型: GROUP_AI-群聊抽取, DAILY_SUMMARY-每日摘要',
    `status` varchar(32) NOT NULL COMMENT '批次状态',
    `attempt` int(11) NOT NULL DEFAULT '1' COMMENT '尝试次数',
    `lease_owner` varchar(128) DEFAULT NULL COMMENT '租约持有者',
    `lease_until` datetime DEFAULT NULL COMMENT '租约到期时间',
    `request_hash` char(64) DEFAULT NULL COMMENT '请求摘要哈希',
    `response_hash` char(64) DEFAULT NULL COMMENT '响应摘要哈希',
    `error_code` varchar(64) DEFAULT NULL COMMENT '错误类别',
    `error_message` varchar(512) DEFAULT NULL COMMENT '脱敏错误信息',
    `created_at` datetime NOT NULL COMMENT '创建时间',
    `updated_at` datetime NOT NULL COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_ai_batch_id` (`batch_id`),
    KEY `idx_ai_batch_status_lease` (`status`, `lease_until`),
    KEY `idx_ai_batch_group_created` (`group_id`, `created_at`),
    KEY `idx_ai_batch_req_hash` (`request_hash`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='AI Agent批次状态表';

CREATE TABLE `ai_batch_message` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `batch_id` varchar(64) NOT NULL COMMENT 'AI批次ID',
    `raw_message_id` bigint(20) NOT NULL COMMENT 'raw_message内部主键',
    `created_at` datetime NOT NULL COMMENT '创建时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_ai_batch_message` (`batch_id`, `raw_message_id`),
    KEY `idx_ai_batch_message_raw` (`raw_message_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='AI批次与原始消息关系表';

CREATE TABLE `ai_batch_operation` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `batch_id` varchar(64) NOT NULL COMMENT 'AI批次ID',
    `operation_index` int(11) NOT NULL COMMENT '批次内操作序号',
    `action` tinyint(4) NOT NULL COMMENT '0新建,1更新,2完成',
    `target_id` bigint(20) DEFAULT NULL COMMENT '生命周期目标事项ID',
    `result_item_id` bigint(20) DEFAULT NULL COMMENT '实际影响的事项ID',
    `result_json` longtext COMMENT '脱敏后的规范化结果',
    `status` varchar(32) NOT NULL COMMENT '操作状态',
    `created_at` datetime NOT NULL COMMENT '创建时间',
    `updated_at` datetime NOT NULL COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_ai_batch_operation` (`batch_id`, `operation_index`),
    KEY `idx_ai_batch_operation_target` (`target_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='AI批次操作幂等表';

CREATE TABLE `extracted_item` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `group_id` bigint(20) NOT NULL COMMENT '所属群组ID',
    `source_msg_ids` json NOT NULL COMMENT '原始消息ID列表',
    `owners` json DEFAULT NULL COMMENT '负责人列表',
    `item_type` varchar(32) NOT NULL COMMENT '产物类型: TASK/SCHEDULE/FILE/INSIGHT',
    `title` varchar(255) NOT NULL COMMENT '标题',
    `content` text COMMENT '详细内容',
    `priority` varchar(16) DEFAULT 'P2' COMMENT '优先级',
    `due_time` datetime DEFAULT NULL COMMENT '截止时间',
    `ai_reasoning` text COMMENT 'AI判断依据',
    `importance_percentage` tinyint(4) DEFAULT '0' COMMENT '重要度 0-100',
    `tag` varchar(255) DEFAULT NULL COMMENT '标签',
    `file_count` int(11) DEFAULT '0' COMMENT '文件数量',
    `status` tinyint(4) DEFAULT '0' COMMENT '状态: 0-待处理, 1-已处理',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    KEY `idx_group_type` (`group_id`, `item_type`),
    KEY `idx_due_time` (`due_time`),
    KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='AI结构化产出表';

drop table if exists `sys_file`;
CREATE TABLE `sys_file` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `group_id` bigint(20) NOT NULL COMMENT '群组ID',
    `message_id` varchar(128) NOT NULL COMMENT '原始消息ID',
    `extracted_item_id` bigint(20) DEFAULT NULL COMMENT '关联AI产出ID',
    `sender_open_id` varchar(128) NOT NULL COMMENT '发送人OpenID',
    `platform_type` tinyint(4) NOT NULL COMMENT '平台类型',
    `file_type` varchar(32) NOT NULL COMMENT '文件类型: image/file/folder',
    `image_key` varchar(255) DEFAULT NULL COMMENT '飞书图片资源标识',
    `file_key` varchar(255) DEFAULT NULL COMMENT '飞书文件资源标识',
    `file_name` varchar(255) DEFAULT NULL COMMENT '文件名称',
    `storage_path` varchar(512) DEFAULT NULL COMMENT '文件服务器存储路径',
    `file_size` bigint(20) DEFAULT '0' COMMENT '文件大小（字节数）',
    `access_url` varchar(512) DEFAULT NULL COMMENT '前端访问URL',
    `sync_status` tinyint(4) DEFAULT '0' COMMENT '同步状态: 1-待同步, 2-成功, 3-失败',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    KEY `idx_message_id` (`message_id`),
    KEY `idx_group_id` (`group_id`),
    KEY `idx_extracted_item_id` (`extracted_item_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='文件资产表';

-- ---------------------------------------------------------------------------
-- 助理生成的文档（见 docs/specs/Assistant_Document_Generation.md 第 8 节）
--
-- 与 sys_file 分表存放：sys_file 的语义是"群聊收到的文件"，其 message_id /
-- sender_open_id / platform_type 均 NOT NULL 且来自群消息，生成物没有这些来源。
-- 更重要的是 FileSyncJob 会扫描 sys_file.sync_status = 0 去飞书拉取文件——
-- 生成物不属于任何平台，写入 sys_file 会被反复误认领。分表使该风险从结构上消失。
-- ---------------------------------------------------------------------------
CREATE TABLE `generated_document` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `account_id` bigint(20) NOT NULL COMMENT '所属主账号ID',
    `group_id` bigint(20) DEFAULT NULL COMMENT '模板所在群组，可空',
    `source_type` tinyint(4) NOT NULL COMMENT '来源: 1-模板生成, 2-格式转换',
    `source_file_id` bigint(20) DEFAULT NULL COMMENT '来源文件ID（模板或转换源）',
    `file_name` varchar(255) NOT NULL COMMENT '输出文件名',
    `kind` varchar(16) NOT NULL COMMENT '输出格式: docx/xlsx/pdf',
    `storage_path` varchar(512) NOT NULL COMMENT '对象存储路径',
    `file_size` bigint(20) DEFAULT '0' COMMENT '文件大小（字节数）',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (`id`),
    KEY `idx_account_id` (`account_id`),
    KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='助理生成的文档';

CREATE TABLE `extracted_item_file_relation` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `extracted_item_id` bigint(20) NOT NULL COMMENT '关联 extracted_item.id',
    `sys_file_id` bigint(20) NOT NULL COMMENT '关联 sys_file.id',
    `relation_type` varchar(32) DEFAULT 'ATTACHMENT' COMMENT '关联类型',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_item_file` (`extracted_item_id`, `sys_file_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='AI结果与文件关联表';

CREATE TABLE `markdown_file` (
                                 `id` bigint(20) NOT NULL COMMENT '主键ID',
                                 `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
                                 `group_id` bigint(20) DEFAULT NULL COMMENT '所属群组ID',
                                 `file_name` varchar(255) NOT NULL COMMENT '文件名称',
                                 `file_path` varchar(512) DEFAULT NULL COMMENT '文件路径（相对路径）',
                                 `content` longtext COMMENT 'markdown内容',
                                 `file_size` bigint(20) DEFAULT '0' COMMENT '文件大小（字节数）',
                                 `file_extension` varchar(16) DEFAULT '.md' COMMENT '文件类型扩展名',
                                 `extracted_item_id` bigint(20) DEFAULT NULL COMMENT '关联的提取项ID',
                                 `source_message_ids` text DEFAULT NULL COMMENT '源消息ID列表',
                                 `version` int(11) DEFAULT '0' COMMENT '版本号（用于乐观锁）',
                                 `status` tinyint(4) DEFAULT '0' COMMENT '状态（0:正常, 1:已删除, 2:归档）',
                                 `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
                                 `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
                                 `created_by` bigint(20) DEFAULT NULL COMMENT '创建人ID',
                                 `updated_by` bigint(20) DEFAULT NULL COMMENT '更新人ID',
                                 `file_hash` varchar(64) DEFAULT NULL COMMENT '文件哈希值（用于去重）',
                                 `is_template` tinyint(1) DEFAULT '0' COMMENT '是否为模板文件',
                                 `template_type` varchar(32) DEFAULT NULL COMMENT '模板类型（如：会议纪要、任务清单等）',
                                 `tags` varchar(512) DEFAULT NULL COMMENT '标签（多个标签用逗号分隔）',
                                 `description` varchar(500) DEFAULT NULL COMMENT '描述信息',
                                 PRIMARY KEY (`id`),
                                 KEY `idx_tenant_status` (`tenant_id`, `status`),
                                 KEY `idx_group_id` (`group_id`),
                                 KEY `idx_extracted_item_id` (`extracted_item_id`),
                                 KEY `idx_file_hash` (`file_hash`),
                                 KEY `idx_template` (`is_template`, `template_type`),
                                 KEY `idx_created_at` (`created_at`),
                                 KEY `idx_updated_at` (`updated_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='Markdown文件存储表';

CREATE TABLE `assistant_conversation` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `conversation_id` varchar(64) NOT NULL COMMENT '前端生成的会话标识',
    `account_id` bigint(20) NOT NULL COMMENT '主账号ID',
    `tenant_id` varchar(64) DEFAULT NULL COMMENT '最近一次对话所属租户',
    `title` varchar(128) NOT NULL COMMENT '会话标题(首条问题截断)',
    `message_count` int(11) NOT NULL DEFAULT '0' COMMENT '消息条数',
    `last_message_at` datetime DEFAULT NULL COMMENT '最后一条消息时间',
    `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_assistant_conv` (`conversation_id`),
    KEY `idx_assistant_conv_account_time` (`account_id`, `last_message_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='助理会话表';

CREATE TABLE `assistant_message` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `conversation_id` varchar(64) NOT NULL COMMENT '会话标识',
    `account_id` bigint(20) NOT NULL COMMENT '主账号ID(冗余便于隔离)',
    `role` varchar(16) NOT NULL COMMENT 'user / assistant',
    `content` longtext COMMENT '消息正文',
    `reasoning` longtext COMMENT '思考链正文',
    `thinking_duration_ms` int(11) DEFAULT NULL COMMENT '思考耗时(ms)',
    `citations` text COMMENT '引用来源 JSON',
    `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (`id`),
    KEY `idx_assistant_msg_conv` (`conversation_id`, `id`),
    KEY `idx_assistant_msg_account` (`account_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='助理消息表';

CREATE TABLE `user_ai_daily_summary` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `user_id` bigint(20) NOT NULL COMMENT '用户ID',
    `summary_date` date NOT NULL COMMENT '摘要日期',
    `batch_id` varchar(64) DEFAULT NULL COMMENT '关联AI受控批次ID',
    `request_hash` char(64) DEFAULT NULL COMMENT '输入请求SHA-256指纹',
    `summary_text` varchar(1000) DEFAULT NULL COMMENT 'AI每日短摘要',
    `status` tinyint(4) NOT NULL DEFAULT '0' COMMENT '状态: 0-未生成, 1-生成中, 2-已生成, 3-生成失败',
    `error_message` varchar(512) DEFAULT NULL COMMENT '失败原因',
    `generated_at` datetime DEFAULT NULL COMMENT '生成完成时间',
    `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_user_date` (`user_id`, `summary_date`),
    KEY `idx_tenant_id` (`tenant_id`),
    KEY `idx_summary_date` (`summary_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户AI每日总结表';
ALTER TABLE sys_file
    MODIFY created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    MODIFY updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP;

-- 已建库环境增量迁移（全新执行请勿重复运行；本文件上方 CREATE TABLE 已含这两列）
-- ALTER TABLE `assistant_message`
--     ADD COLUMN `reasoning` longtext COMMENT '思考链正文' AFTER `content`,
--     ADD COLUMN `thinking_duration_ms` int(11) DEFAULT NULL COMMENT '思考耗时(ms)';

-- 历史页查询依赖按时间排序、时间范围筛选与日期分组（见 Summary_History_Page_Design.md 7.1）
-- ALTER TABLE `extracted_item`
--     ADD INDEX `idx_created_at` (`created_at`);

-- 历史页需要保留跨天摘要：原先 uk_user_id 使每用户仅一行、跨天覆盖（见 Summary_History_Page_Design.md 7.3）
-- ALTER TABLE `user_ai_daily_summary`
--     DROP INDEX `uk_user_id`,
--     ADD UNIQUE KEY `uk_user_date` (`user_id`, `summary_date`);


-- 群主信息（见 docs/specs/Assistant_Document_Generation_v2.md §6.3）
-- 用途：群文件「仅群聊所有者可删」需要知道群主是谁；群聊卡片也要展示群主。
-- 平台群聊 ≠ NeverMiss 账号，故这两个字段只承载平台侧身份，不与 sys_account 混用。
-- 回填方式：下次收到该群消息时同步会写入；存量数据也可由
--   `fetchAndSaveGroupInfo` 重新拉取（飞书 GetChatRespBody 返回 owner_id）。
-- ALTER TABLE `sys_group`
--     ADD COLUMN `owner_id` varchar(128) DEFAULT NULL COMMENT '群主平台ID（飞书为 open_id）' AFTER `avatar_url`,
--     ADD COLUMN `owner_name` varchar(128) DEFAULT NULL COMMENT '群主显示名（同步时解析，仅用于展示）' AFTER `owner_id`;


-- 文档生成能力（见 docs/specs/Assistant_Document_Generation.md 第 8 节）
-- 已建库环境增量迁移：新建表，幂等，重复执行安全；不影响任何现有表。
-- 之所以分表而非给 sys_file 加列：sys_file 的 message_id/sender_open_id/platform_type
-- 均 NOT NULL 且来自群消息，生成物没有这些来源；且 FileSyncJob 会扫描
-- sync_status = 0 去平台拉取，生成物写入 sys_file 会被反复误认领。
-- CREATE TABLE IF NOT EXISTS `generated_document` (
--     `id` bigint(20) NOT NULL COMMENT '主键ID',
--     `account_id` bigint(20) NOT NULL COMMENT '所属主账号ID',
--     `group_id` bigint(20) DEFAULT NULL COMMENT '模板所在群组，可空',
--     `source_type` tinyint(4) NOT NULL COMMENT '来源: 1-模板生成, 2-格式转换',
--     `source_file_id` bigint(20) DEFAULT NULL COMMENT '来源文件ID（模板或转换源）',
--     `file_name` varchar(255) NOT NULL COMMENT '输出文件名',
--     `kind` varchar(16) NOT NULL COMMENT '输出格式: docx/xlsx/pdf',
--     `storage_path` varchar(512) NOT NULL COMMENT '对象存储路径',
--     `file_size` bigint(20) DEFAULT '0' COMMENT '文件大小（字节数）',
--     `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
--     PRIMARY KEY (`id`),
--     KEY `idx_account_id` (`account_id`),
--     KEY `idx_created_at` (`created_at`)
-- ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='助理生成的文档';

-- ---------------------------------------------------------------------------
-- 合成演示 / 集成测试种子账号（幂等，仅本地开发使用；不含任何真实个人信息）
-- 对应后端 loginByMobile 所需的 sys_account + sys_user 平台身份绑定。
-- 也可单独导入同目录的 seed-demo.sql。
-- ---------------------------------------------------------------------------
INSERT IGNORE INTO `sys_account` (
    `id`, `mobile`, `nickname`, `avatar_url`, `status`, `created_at`, `updated_at`
) VALUES (
    1000000000000000001, '13800138000', '演示账号', NULL, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
);

INSERT IGNORE INTO `sys_user` (
    `id`, `account_id`, `tenant_id`, `platform_type`, `open_id`, `union_id`,
    `nickname`, `avatar_url`, `email`, `mobile`, `status`, `created_at`, `updated_at`
) VALUES (
    1000000000000000002, 1000000000000000001, 'demo_tenant_001', 1,
    'ou_demo_synthetic_001', 'on_demo_synthetic_001', '演示账号', NULL,
    'demo@example.com', '13800138000', 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
);
