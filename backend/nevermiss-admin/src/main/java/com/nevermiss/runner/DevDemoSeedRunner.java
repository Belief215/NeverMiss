package com.nevermiss.runner;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.annotation.Order;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.springframework.stereotype.Component;

import javax.sql.DataSource;
import java.nio.charset.StandardCharsets;

/**
 * 本地开发/演示合成种子注入器（独立于 Flyway 迁移历史）。
 *
 * <p>为什么不放进 Flyway repeatable（{@code R__}）：一旦 repeatable 写入
 * {@code flyway_schema_history}，后续关闭 dev-seed 或切回默认/生产 profile 时，
 * {@code validate-on-migrate=true} 会因 missing repeatable 阻断启动。
 * 通过独立的 {@link ApplicationRunner} 在 Flyway 完成建表/基线后幂等执行，
 * 随时开启或关闭都不会污染 {@code flyway_schema_history}。
 *
 * <p>注意：关闭 {@code nevermiss.dev-seed.enabled} 仅停止后续注入，
 * 已写入库中的演示账号（13800138000）需按文档手动清理。
 */
@Component
@Order(10)
@ConditionalOnProperty(
        prefix = "nevermiss.dev-seed",
        name = "enabled",
        havingValue = "true"
)
public class DevDemoSeedRunner implements ApplicationRunner {

    public static final String DEFAULT_SEED_LOCATION = "db/dev-seed/demo-account.sql";

    private static final Logger log = LoggerFactory.getLogger(DevDemoSeedRunner.class);

    private final DataSource dataSource;
    private final String seedLocation;

    public DevDemoSeedRunner(
            DataSource dataSource,
            @Value("${nevermiss.dev-seed.location:" + DEFAULT_SEED_LOCATION + "}") String seedLocation
    ) {
        this.dataSource = dataSource;
        this.seedLocation = seedLocation;
    }

    @Override
    public void run(ApplicationArguments args) {
        ResourceDatabasePopulator populator = new ResourceDatabasePopulator(
                new ClassPathResource(seedLocation));
        populator.setSqlScriptEncoding(StandardCharsets.UTF_8.name());
        populator.execute(dataSource);
        log.info("本地开发合成演示账号种子已幂等执行: classpath:{}", seedLocation);
    }
}
