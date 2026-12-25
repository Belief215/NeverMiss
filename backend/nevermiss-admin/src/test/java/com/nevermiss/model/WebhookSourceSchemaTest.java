package com.nevermiss.model;

import com.baomidou.mybatisplus.annotation.TableName;
import com.nevermiss.model.entity.InboundWebhookSource;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Locale;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 守门 Flyway V2 通用 Webhook 地基表结构与实体映射一致性。
 */
class WebhookSourceSchemaTest {

    private static final Path V2_MIGRATION =
            Path.of("src/main/resources/db/migration/V2__webhook_source_foundation.sql");
    private static final Path V3_MIGRATION =
            Path.of("src/main/resources/db/migration/V3__webhook_secret_ciphertext_columns.sql");

    @Test
    void v2MigrationDefinesInboundWebhookSourceSafelyWithMatchingCollation() throws Exception {
        assertTrue(Files.exists(V2_MIGRATION), "Missing Flyway V2 migration script");
        String sql = Files.readString(V2_MIGRATION, StandardCharsets.UTF_8);
        String upper = sql.toUpperCase(Locale.ROOT);

        TableName annotation = InboundWebhookSource.class.getAnnotation(TableName.class);
        assertNotNull(annotation);
        assertEquals("inbound_webhook_source", annotation.value());

        assertTrue(sql.contains("CREATE TABLE `inbound_webhook_source`"));
        assertTrue(sql.contains("UNIQUE KEY `uk_webhook_source_key` (`source_key`)"));
        assertTrue(sql.contains("UNIQUE KEY `uk_webhook_group_id` (`group_id`)"));
        assertTrue(sql.contains("`active_secret`"));
        assertTrue(sql.contains("`previous_secret`"));
        assertTrue(sql.contains("`previous_secret_expires_at`"));
        assertTrue(sql.contains("DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"));

        assertFalse(upper.contains("DROP TABLE"));
        assertFalse(upper.contains("CREATE DATABASE"));
        assertFalse(upper.contains("USE `"));
    }

    @Test
    void v3MigrationWidensSecretColumnsForAesGcmCiphertextSafely() throws Exception {
        assertTrue(Files.exists(V3_MIGRATION), "Missing Flyway V3 migration script");
        String sql = Files.readString(V3_MIGRATION, StandardCharsets.UTF_8);
        String upper = sql.toUpperCase(Locale.ROOT);

        assertTrue(sql.contains("ALTER TABLE `inbound_webhook_source`"));
        assertTrue(sql.contains("`active_secret` varchar(512)"));
        assertTrue(sql.contains("`previous_secret` varchar(512)"));
        assertFalse(upper.contains("DROP TABLE"));
        assertFalse(upper.contains("CREATE DATABASE"));
        assertFalse(upper.contains("USE `"));
    }
}
