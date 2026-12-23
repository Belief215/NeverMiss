package com.nevermiss.migration;

import com.nevermiss.model.entity.SysUser;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

@Component
public class MultiPlatformAccountMigrationAuditExporter {

    public void export(
            Path auditFile,
            MultiPlatformAccountMigrationPlan plan,
            List<SysUser> users,
            Map<String, Long> targetAccountIds
    ) {
        if (auditFile == null) {
            throw new IllegalArgumentException("迁移审计文件路径不能为空");
        }

        Map<Long, SysUser> usersById = users.stream()
                .collect(Collectors.toMap(SysUser::getId, Function.identity()));
        StringBuilder content = new StringBuilder(
                "user_id,previous_account_id,target_account_id,mobile\n"
        );
        for (MultiPlatformAccountMigrationPlan.AccountGroup group : plan.accountGroups()) {
            Long targetAccountId = targetAccountIds.get(group.mobile());
            for (Long userId : group.userIdsToBind()) {
                SysUser user = usersById.get(userId);
                content.append(userId).append(',')
                        .append(user == null || user.getAccountId() == null ? "" : user.getAccountId())
                        .append(',')
                        .append(targetAccountId)
                        .append(',')
                        .append(group.mobile())
                        .append('\n');
            }
        }

        try {
            Path absoluteFile = auditFile.toAbsolutePath().normalize();
            Path parent = absoluteFile.getParent();
            if (parent != null) {
                Files.createDirectories(parent);
            }
            Path tempFile = Files.createTempFile(parent, absoluteFile.getFileName().toString(), ".tmp");
            Files.writeString(tempFile, content.toString(), StandardCharsets.UTF_8);
            moveAtomically(tempFile, absoluteFile);
        } catch (IOException exception) {
            throw new IllegalStateException("写入迁移审计文件失败: " + auditFile, exception);
        }
    }

    private void moveAtomically(Path source, Path target) throws IOException {
        try {
            Files.move(
                    source,
                    target,
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING
            );
        } catch (AtomicMoveNotSupportedException exception) {
            Files.move(source, target, StandardCopyOption.REPLACE_EXISTING);
        }
    }
}
