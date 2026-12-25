-- ============================================================================
-- V2__webhook_source_foundation.sql
-- M5 通用 Webhook 入站地基表（支持签名校验、宽限期双密钥平滑轮换与账号/群组归属）
-- ============================================================================

CREATE TABLE `inbound_webhook_source` (
    `id` bigint(20) NOT NULL COMMENT '主键ID',
    `account_id` bigint(20) NOT NULL COMMENT '所属NeverMiss主账号ID',
    `tenant_id` varchar(64) NOT NULL COMMENT '企业/租户ID',
    `platform_type` tinyint(4) NOT NULL DEFAULT '3' COMMENT '平台类型: 3-Webhook',
    `source_key` varchar(64) NOT NULL COMMENT '外部Webhook路由标识(URL path变量)',
    `name` varchar(128) NOT NULL COMMENT '来源名称(同步作为群组显示名)',
    `group_id` bigint(20) NOT NULL COMMENT '关联sys_group主键ID',
    `platform_identity_id` bigint(20) NOT NULL COMMENT '关联sys_user平台身份ID',
    `active_secret` varchar(128) NOT NULL COMMENT '当前生效的HMAC-SHA256签名密钥',
    `previous_secret` varchar(128) DEFAULT NULL COMMENT '上一代密钥(轮换宽限期内有效)',
    `previous_secret_expires_at` datetime DEFAULT NULL COMMENT '上一代密钥过期时间',
    `secret_version` int(11) NOT NULL DEFAULT '1' COMMENT '密钥版本号',
    `secret_rotated_at` datetime DEFAULT NULL COMMENT '最近一次密钥轮换时间',
    `status` tinyint(4) NOT NULL DEFAULT '1' COMMENT '状态: 1-启用, 0-禁用',
    `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_webhook_source_key` (`source_key`),
    UNIQUE KEY `uk_webhook_group_id` (`group_id`),
    KEY `idx_webhook_account_id` (`account_id`),
    KEY `idx_webhook_tenant_id` (`tenant_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='通用入站Webhook消息源配置表';
