-- ============================================================================
-- V3__webhook_secret_ciphertext_columns.sql
-- T2 Webhook 加固：扩展签名密钥列长度以承载 AES-256-GCM 版本化密文（enc:v1:<base64>）
-- ============================================================================

ALTER TABLE `inbound_webhook_source`
    MODIFY COLUMN `active_secret` varchar(512) NOT NULL COMMENT '当前生效的HMAC-SHA256签名密钥(AES-256-GCM密文)',
    MODIFY COLUMN `previous_secret` varchar(512) DEFAULT NULL COMMENT '上一代密钥(轮换宽限期内有效,AES-256-GCM密文)';
