-- ============================================================================
-- demo-account.sql
-- NeverMiss 本地开发与集成测试合成演示账号（幂等，不含任何真实个人信息）
--
-- 说明：
--   由 DevDemoSeedRunner 在 Flyway 迁移完成后独立执行（不进入 flyway_schema_history），
--   仅当 nevermiss.dev-seed.enabled=true（dev/local profile 或本地 Compose 默认开启）时生效。
--   默认/生产配置为 false，绝不向生产库注入测试账号；随时关闭开关仅阻止后续注入，
--   不影响 Flyway validate，已写入库中的演示账号如需移除请手动执行 DELETE。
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
