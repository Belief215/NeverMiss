-- ---------------------------------------------------------------------------
-- NeverMiss 本地开发与集成测试合成种子账号（幂等，不含任何真实信息）
--
-- 说明：
--   后端 loginByMobile 要求 sys_account 与至少一条 status <> 0 的 sys_user
--   平台身份记录已存在。本脚本按 init.sql 既有表结构预置合成账号 13800138000
--   及其绑定的飞书演示身份，供本地开发与 mobile/integration_test 使用。
--
-- 用法：
--   mysql -u root -p never-miss < backend/nevermiss-admin/seed-demo.sql
-- ---------------------------------------------------------------------------

SET NAMES utf8mb4;

USE `never-miss`;

INSERT IGNORE INTO `sys_account` (
    `id`, `mobile`, `nickname`, `avatar_url`, `status`, `created_at`, `updated_at`
) VALUES (
    1000000000000000001,
    '13800138000',
    '演示账号',
    NULL,
    1,
    CURRENT_TIMESTAMP,
    CURRENT_TIMESTAMP
);

INSERT IGNORE INTO `sys_user` (
    `id`, `account_id`, `tenant_id`, `platform_type`, `open_id`, `union_id`,
    `nickname`, `avatar_url`, `email`, `mobile`, `status`, `created_at`, `updated_at`
) VALUES (
    1000000000000000002,
    1000000000000000001,
    'demo_tenant_001',
    1,
    'ou_demo_synthetic_001',
    'on_demo_synthetic_001',
    '演示账号',
    NULL,
    'demo@example.com',
    '13800138000',
    1,
    CURRENT_TIMESTAMP,
    CURRENT_TIMESTAMP
);
