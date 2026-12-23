package com.nevermiss.model;

import com.baomidou.mybatisplus.annotation.TableName;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.AiBatchMessage;
import com.nevermiss.model.entity.AiBatchOperation;
import com.nevermiss.model.entity.AssistantConversation;
import com.nevermiss.model.entity.AssistantMessage;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.ExtractedItemFileRelation;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.entity.MarkdownFile;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysUserGroupRelation;
import com.nevermiss.model.entity.UserAiDailySummary;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 守门 Flyway V1 基线脚本、配置基线与本地种子隔离约定。
 */
class FlywayBaselineMigrationTest {

    private static final Path V1_MIGRATION =
            Path.of("src/main/resources/db/migration/V1__baseline_schema.sql");
    private static final Path DEV_SEED =
            Path.of("src/main/resources/db/dev-seed/R__dev_seed_demo_account.sql");
    private static final Path EXAMPLE_CONFIG =
            Path.of("src/main/resources/application.example.yml");

    private static final List<Class<?>> ENTITIES = List.of(
            SysAccount.class,
            SysUser.class,
            SysGroup.class,
            SysUserGroupRelation.class,
            RawMessage.class,
            AiBatch.class,
            AiBatchMessage.class,
            AiBatchOperation.class,
            ExtractedItem.class,
            SysFile.class,
            GeneratedDocument.class,
            ExtractedItemFileRelation.class,
            MarkdownFile.class,
            AssistantConversation.class,
            AssistantMessage.class,
            UserAiDailySummary.class
    );

    @Test
    void flywayCoreAndMysqlModuleAreOnClasspath() throws ClassNotFoundException {
        assertNotNull(Flyway.configure());
        assertNotNull(Class.forName("org.flywaydb.database.mysql.MySQLDatabaseType"));
    }

    @Test
    void v1BaselineCoversAllSixteenEntitiesAndHasNoDestructiveOrHardcodedStatements() throws IOException {
        String sql = Files.readString(V1_MIGRATION);
        String executableSql = sql.replaceAll("(?m)^\\s*--.*$", "");
        String upper = executableSql.toUpperCase();

        // 1. 禁止破坏性删表、硬编码库名、补丁式 ALTER 与内嵌种子数据
        assertFalse(upper.contains("DROP TABLE"), "V1 基线脚本不得包含 DROP TABLE");
        assertFalse(upper.contains("CREATE DATABASE"), "V1 基线脚本不得硬编码 CREATE DATABASE");
        assertFalse(Pattern.compile("(?m)^\\s*USE\\s+`?[\\w-]+`?", Pattern.CASE_INSENSITIVE).matcher(executableSql).find(),
                "V1 基线脚本不得硬编码 USE <db>");
        assertFalse(Pattern.compile("(?m)^\\s*ALTER\\s+TABLE", Pattern.CASE_INSENSITIVE).matcher(executableSql).find(),
                "V1 基线脚本不得残留尾部补丁 ALTER TABLE");
        assertFalse(upper.contains("INSERT "), "V1 基线脚本不得混入种子 INSERT");

        // 2. 16 张实体表全部存在于 V1，且总数精确为 16
        Matcher matcher = Pattern.compile("(?m)^CREATE TABLE `(\\w+)`").matcher(sql);
        int createCount = 0;
        while (matcher.find()) {
            createCount++;
        }
        assertEquals(16, createCount, "V1 基线脚本应精确包含 16 张业务表");

        for (Class<?> entity : ENTITIES) {
            TableName ann = entity.getAnnotation(TableName.class);
            assertNotNull(ann, entity.getSimpleName() + " 缺少 @TableName");
            assertTrue(sql.contains("CREATE TABLE `" + ann.value() + "`"),
                    "V1 基线脚本缺少表: " + ann.value());
        }

        // 3. sys_file.created_at / updated_at 已直接内联为 NOT NULL
        int sysFileStart = sql.indexOf("CREATE TABLE `sys_file`");
        int sysFileEnd = sql.indexOf("ENGINE=InnoDB", sysFileStart);
        String sysFileBlock = sql.substring(sysFileStart, sysFileEnd);
        assertTrue(sysFileBlock.contains("`created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP"));
        assertTrue(sysFileBlock.contains("`updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP"));
    }

    @Test
    void devSeedIsIdempotentAndDoesNotHardcodeDatabaseName() throws IOException {
        String seedSql = Files.readString(DEV_SEED);
        assertTrue(seedSql.contains("INSERT IGNORE INTO `sys_account`"));
        assertTrue(seedSql.contains("INSERT IGNORE INTO `sys_user`"));
        assertFalse(Pattern.compile("(?m)^\\s*USE\\s+", Pattern.CASE_INSENSITIVE).matcher(seedSql).find(),
                "dev-seed 脚本不得硬编码 USE <db>");
    }

    @Test
    void defaultConfigProtectsExistingDatabasesAndExcludesDevSeed() throws IOException {
        String config = Files.readString(EXAMPLE_CONFIG);
        String[] docs = config.split("(?m)^---\\s*$");
        assertTrue(docs.length >= 2, "application.example.yml 应包含默认段与 dev|local profile 段");

        String defaultDoc = docs[0];
        assertTrue(defaultDoc.contains("enabled: ${NEVERMISS_FLYWAY_ENABLED:true}"));
        assertTrue(defaultDoc.contains("locations: ${NEVERMISS_FLYWAY_LOCATIONS:classpath:db/migration}"));
        assertFalse(defaultDoc.contains("classpath:db/dev-seed"),
                "默认/生产配置不得加载 dev-seed");
        assertTrue(defaultDoc.contains("baseline-on-migrate: ${NEVERMISS_FLYWAY_BASELINE_ON_MIGRATE:true}"));
        assertTrue(defaultDoc.contains("baseline-version: 1"));
        assertTrue(defaultDoc.contains("validate-on-migrate: true"));
        assertTrue(defaultDoc.contains("out-of-order: false"));

        String devDoc = docs[1];
        assertTrue(devDoc.contains("classpath:db/migration,classpath:db/dev-seed"),
                "dev/local profile 应显式挂载 dev-seed");
    }
}
