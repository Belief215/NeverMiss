-- ---------------------------------------------------------------------------
-- NeverMiss 本地开发与集成测试合成种子账号（幂等，不含任何真实信息）
--
-- 说明：
--   后端默认启用密码登录（免密演示开关默认关闭），要求 sys_account（含 password_hash）
--   与至少一条 status <> 0 的 sys_user 平台身份记录已存在。本脚本按 Flyway V1-V4 表结构
--   预置合成账号 13800138000（本地演示密码 NeverMiss123!）及其绑定的飞书演示身份，
--   供本地开发与 mobile/integration_test 使用。
--   本脚本不硬编码数据库名，请通过 mysql 命令行参数指定目标数据库。
--
-- 用法：
--   mysql -h 127.0.0.1 -u root -p never-miss < backend/nevermiss-admin/seed-demo.sql
-- ---------------------------------------------------------------------------

SET NAMES utf8mb4;

INSERT IGNORE INTO `sys_account` (
    `id`, `mobile`, `password_hash`, `nickname`, `avatar_url`, `status`, `created_at`, `updated_at`
) VALUES (
    1000000000000000001,
    '13800138000',
    '$2a$10$pbtHKorzbc0F4LGlI2RZ9ufsGc8r/cmZrhRhkUfFTbRVQcENg.7nS',
    '演示账号',
    NULL,
    1,
    CURRENT_TIMESTAMP,
    CURRENT_TIMESTAMP
);

UPDATE `sys_account`
SET `password_hash` = '$2a$10$pbtHKorzbc0F4LGlI2RZ9ufsGc8r/cmZrhRhkUfFTbRVQcENg.7nS'
WHERE `id` = 1000000000000000001
  AND `mobile` = '13800138000'
  AND `password_hash` IS NULL;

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
