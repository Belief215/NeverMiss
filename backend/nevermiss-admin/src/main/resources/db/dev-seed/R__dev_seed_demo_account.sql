-- ============================================================================
-- R__dev_seed_demo_account.sql
-- NeverMiss 本地开发与集成测试合成演示账号（幂等，不含任何真实个人信息）
--
-- 说明：
--   仅在 dev / local profile 或显式配置 NEVERMISS_FLYWAY_LOCATIONS 包含
--   classpath:db/dev-seed（如本地 Docker Compose 快速启动）时执行。
--   默认/生产配置仅加载 classpath:db/migration，绝不向生产库注入测试账号。
-- ============================================================================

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
