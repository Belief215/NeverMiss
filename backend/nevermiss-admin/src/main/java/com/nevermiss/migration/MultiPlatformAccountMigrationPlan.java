package com.nevermiss.migration;

import com.nevermiss.model.entity.SysUser;

import java.time.LocalDateTime;
import java.util.List;

public record MultiPlatformAccountMigrationPlan(
        int eligibleUserCount,
        int accountCreateCount,
        int identityBindCount,
        List<AccountGroup> accountGroups,
        List<String> conflicts
) {

    public boolean hasConflicts() {
        return !conflicts.isEmpty();
    }

    public record AccountGroup(
            String mobile,
            Long existingAccountId,
            SysUser profileSource,
            Integer accountStatus,
            LocalDateTime createdAt,
            List<Long> userIdsToBind
    ) {
    }
}
