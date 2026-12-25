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
import com.nevermiss.runner.DevDemoSeedRunner;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.boot.DefaultApplicationArguments;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;

import javax.sql.DataSource;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * 守门 Flyway V1 基线脚本、配置基线与 dev-seed 独立出 Flyway 历史的约定。
 */
class FlywayBaselineMigrationTest {

    private static final Path MIGRATION_DIR =
            Path.of("src/main/resources/db/migration");
    private static final Path V1_MIGRATION =
            MIGRATION_DIR.resolve("V1__baseline_schema.sql");
    private static final Path DEV_SEED_DIR =
            Path.of("src/main/resources/db/dev-seed");
    private static final Path DEV_SEED =
            DEV_SEED_DIR.resolve("demo-account.sql");
    private static final Path EXAMPLE_CONFIG =
            Path.of("src/main/resources/application.example.yml");
    private static final Path COMPOSE_FILE =
            Path.of("../../docker-compose.yml");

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
    void v1BaselineCoversAllSixteenEntitiesWithConsistentCollationAndNoDestructiveStatements() throws IOException {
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

        // 2. 16 张实体表全部存在于 V1，总数精确为 16，且统一使用 utf8mb4_unicode_ci
        Matcher matcher = Pattern.compile("(?m)^CREATE TABLE `(\\w+)`").matcher(sql);
        int createCount = 0;
        while (matcher.find()) {
            createCount++;
        }
        assertEquals(16, createCount, "V1 基线脚本应精确包含 16 张业务表");

        Matcher collationMatcher = Pattern.compile("DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci").matcher(executableSql);
        int collationCount = 0;
        while (collationMatcher.find()) {
            collationCount++;
        }
        assertEquals(16, collationCount, "V1 全部 16 张表应显式对齐 utf8mb4_unicode_ci");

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
    void devSeedIsIsolatedOutsideFlywayHistoryAndIdempotent() throws IOException {
        // 禁止在 db/migration 或 db/dev-seed 放置 R__ repeatable 演示种子，避免切回默认配置时触发 Flyway missing repeatable 失败
        try (Stream<Path> migrationFiles = Files.list(MIGRATION_DIR)) {
            assertFalse(
                    migrationFiles.anyMatch(p -> p.getFileName().toString().startsWith("R__")),
                    "db/migration 不得包含 R__ 演示种子脚本"
            );
        }
        try (Stream<Path> seedFiles = Files.list(DEV_SEED_DIR)) {
            assertFalse(
                    seedFiles.anyMatch(p -> p.getFileName().toString().startsWith("R__")),
                    "db/dev-seed 不得使用 Flyway R__ 命名，须由 DevDemoSeedRunner 独立执行"
            );
        }

        String seedSql = Files.readString(DEV_SEED);
        assertTrue(seedSql.contains("INSERT IGNORE INTO `sys_account`"));
        assertTrue(seedSql.contains("INSERT IGNORE INTO `sys_user`"));
        assertFalse(Pattern.compile("(?m)^\\s*USE\\s+", Pattern.CASE_INSENSITIVE).matcher(seedSql).find(),
                "dev-seed 脚本不得硬编码 USE <db>");
    }

    @Test
    void devDemoSeedRunnerIsOptInAndExecutesIdempotentSeedSql() throws Exception {
        ConditionalOnProperty condition = DevDemoSeedRunner.class.getAnnotation(ConditionalOnProperty.class);
        assertNotNull(condition, "DevDemoSeedRunner 必须由 @ConditionalOnProperty 门控");
        assertEquals("nevermiss.dev-seed", condition.prefix());
        assertArrayEquals(new String[]{"enabled"}, condition.name());
        assertEquals("true", condition.havingValue());

        List<String> executedSql = new ArrayList<>();
        DataSource dataSource = mock(DataSource.class);
        Connection connection = mock(Connection.class);
        Statement statement = mock(Statement.class);
        when(dataSource.getConnection()).thenReturn(connection);
        when(connection.createStatement()).thenReturn(statement);
        when(statement.getUpdateCount()).thenReturn(-1);
        when(statement.execute(anyString())).thenAnswer(invocation -> {
            executedSql.add(invocation.getArgument(0, String.class));
            return false;
        });

        DevDemoSeedRunner runner = new DevDemoSeedRunner(dataSource, DevDemoSeedRunner.DEFAULT_SEED_LOCATION);
        runner.run(new DefaultApplicationArguments());

        assertEquals(3, executedSql.size(), "demo-account.sql 应执行 sys_account 插入、password_hash 幂等回填与 sys_user 插入共 3 条语句");
        assertTrue(executedSql.get(0).contains("INSERT IGNORE INTO `sys_account`"));
        assertTrue(executedSql.get(1).contains("UPDATE `sys_account`"));
        assertTrue(executedSql.get(2).contains("INSERT IGNORE INTO `sys_user`"));
    }

    @Test
    void v4MigrationAddsPasswordHashColumnAndConfigDefaultsPasswordlessDemoOff() throws IOException {
        Path v4 = MIGRATION_DIR.resolve("V4__sys_account_password_hash.sql");
        assertTrue(Files.exists(v4), "应存在 Flyway V4 密码哈希增量迁移脚本");
        String v4Sql = Files.readString(v4);
        assertTrue(v4Sql.contains("ALTER TABLE `sys_account`"));
        assertTrue(v4Sql.contains("ADD COLUMN `password_hash` varchar(128)"));

        String config = Files.readString(EXAMPLE_CONFIG);
        assertTrue(config.contains("passwordless-demo-enabled: ${NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED:false}"),
                "application.example.yml 必须默认关闭免密演示开关");

        if (Files.exists(COMPOSE_FILE)) {
            String compose = Files.readString(COMPOSE_FILE);
            assertTrue(compose.contains("NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED: ${NEVERMISS_AUTH_PASSWORDLESS_DEMO_ENABLED:-false}"),
                    "docker-compose.yml 必须默认关闭免密演示开关");
        }
    }

    @Test
    void configAndComposeKeepFlywayLocationsPureAndGateDevSeedSeparately() throws IOException {
        String config = Files.readString(EXAMPLE_CONFIG);
        String[] docs = config.split("(?m)^---\\s*$");
        assertTrue(docs.length >= 2, "application.example.yml 应包含默认段与 dev|local profile 段");

        String defaultDoc = docs[0];
        assertTrue(defaultDoc.contains("enabled: ${NEVERMISS_FLYWAY_ENABLED:true}"));
        assertTrue(defaultDoc.contains("locations: ${NEVERMISS_FLYWAY_LOCATIONS:classpath:db/migration}"));
        assertFalse(defaultDoc.contains("classpath:db/dev-seed"),
                "默认/生产配置不得把 dev-seed 放进 Flyway locations");
        assertTrue(defaultDoc.contains("baseline-on-migrate: ${NEVERMISS_FLYWAY_BASELINE_ON_MIGRATE:true}"));
        assertTrue(defaultDoc.contains("baseline-version: 1"));
        assertTrue(defaultDoc.contains("validate-on-migrate: true"));
        assertTrue(defaultDoc.contains("out-of-order: false"));
        assertTrue(defaultDoc.contains("enabled: ${NEVERMISS_DEV_SEED_ENABLED:false}"),
                "默认/生产配置必须关闭 dev-seed");

        String devDoc = docs[1];
        assertFalse(devDoc.contains("classpath:db/dev-seed"),
                "dev/local profile 不得通过 Flyway locations 加载 dev-seed，避免切回默认 profile 触发 missing repeatable");
        assertTrue(devDoc.contains("enabled: ${NEVERMISS_DEV_SEED_ENABLED:true}"),
                "dev/local profile 应通过独立开关开启 dev-seed");

        if (Files.exists(COMPOSE_FILE)) {
            String compose = Files.readString(COMPOSE_FILE);
            assertFalse(compose.contains("classpath:db/dev-seed"),
                    "docker-compose.yml 不得把 dev-seed 混入 NEVERMISS_FLYWAY_LOCATIONS");
            assertTrue(compose.contains("NEVERMISS_FLYWAY_LOCATIONS: ${NEVERMISS_FLYWAY_LOCATIONS:-classpath:db/migration}"));
            assertTrue(compose.contains("NEVERMISS_DEV_SEED_ENABLED: ${NEVERMISS_DEV_SEED_ENABLED:-true}"));
        }
    }
}
