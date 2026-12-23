package com.nevermiss.runner;

import com.nevermiss.migration.MultiPlatformAccountMigrationPlan;
import com.nevermiss.migration.MultiPlatformAccountMigrationService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;

import java.nio.file.Path;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

@Component
@Order(0)
@ConditionalOnProperty(
        prefix = "nevermiss.migration.multi-platform-account",
        name = "enabled",
        havingValue = "true"
)
public class MultiPlatformAccountMigrationRunner implements CommandLineRunner {

    private static final Logger log = LoggerFactory.getLogger(MultiPlatformAccountMigrationRunner.class);

    private final MultiPlatformAccountMigrationService migrationService;
    private final boolean dryRun;
    private final boolean backupConfirmed;
    private final String auditFile;
    private final boolean exitAfterRun;

    public MultiPlatformAccountMigrationRunner(
            MultiPlatformAccountMigrationService migrationService,
            @Value("${nevermiss.migration.multi-platform-account.dry-run:true}") boolean dryRun,
            @Value("${nevermiss.migration.multi-platform-account.backup-confirmed:false}") boolean backupConfirmed,
            @Value("${nevermiss.migration.multi-platform-account.audit-file:}") String auditFile,
            @Value("${nevermiss.migration.multi-platform-account.exit-after-run:false}") boolean exitAfterRun
    ) {
        this.migrationService = migrationService;
        this.dryRun = dryRun;
        this.backupConfirmed = backupConfirmed;
        this.auditFile = auditFile;
        this.exitAfterRun = exitAfterRun;
    }

    @Override
    public void run(String... args) {
        MultiPlatformAccountMigrationPlan plan = dryRun
                ? migrationService.preview()
                : migrationService.migrate(backupConfirmed, resolveAuditFile());

        log.info(
                "多平台主账号迁移{}: eligibleUsers={}, createAccounts={}, bindIdentities={}, conflicts={}",
                dryRun ? "预检" : "执行完成",
                plan.eligibleUserCount(),
                plan.accountCreateCount(),
                plan.identityBindCount(),
                plan.conflicts().size()
        );
        plan.conflicts().forEach(conflict -> log.error("迁移冲突: {}", conflict));
        if (dryRun && plan.hasConflicts()) {
            throw new IllegalStateException("迁移 dry-run 发现冲突，禁止正式执行");
        }
        if (exitAfterRun) {
            System.exit(0);
        }
    }

    private Path resolveAuditFile() {
        if (auditFile != null && !auditFile.isBlank()) {
            return Path.of(auditFile.trim());
        }
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss"));
        return Path.of("migration-backups", "multi-platform-account-" + timestamp + ".csv");
    }
}
