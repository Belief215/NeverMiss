-- ============================================================================
-- V4__sys_account_password_hash.sql
-- T3 登录鉴权加固：为主账号表新增 BCrypt 密码哈希列（开源自托管默认密码登录，免密演示开关默认关闭）
-- ============================================================================

ALTER TABLE `sys_account`
    ADD COLUMN `password_hash` varchar(128) DEFAULT NULL COMMENT 'BCrypt登录密码哈希（为空时仅可在显式开启免密演示模式时登录）' AFTER `mobile`;
