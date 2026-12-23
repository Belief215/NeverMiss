package com.nevermiss.migration;

import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertTrue;

class MultiPlatformAccountMigrationPlannerTest {

    private final MultiPlatformAccountMigrationPlanner planner =
            new MultiPlatformAccountMigrationPlanner();

    @Test
    void groupsSameMobileAndSelectsActiveLatestProfile() {
        SysUser disabled = user(
                1L, " 13800138000 ", 0, "旧昵称",
                LocalDateTime.of(2025, 1, 1, 0, 0),
                LocalDateTime.of(2025, 2, 1, 0, 0)
        );
        SysUser active = user(
                2L, "13800138000", 1, "新昵称",
                LocalDateTime.of(2025, 1, 2, 0, 0),
                LocalDateTime.of(2025, 1, 15, 0, 0)
        );
        SysUser noMobile = user(3L, " ", 1, "忽略", null, null);

        MultiPlatformAccountMigrationPlan plan = planner.plan(
                List.of(disabled, active, noMobile),
                List.of()
        );

        assertFalse(plan.hasConflicts());
        assertEquals(2, plan.eligibleUserCount());
        assertEquals(1, plan.accountCreateCount());
        assertEquals(2, plan.identityBindCount());
        MultiPlatformAccountMigrationPlan.AccountGroup group = plan.accountGroups().getFirst();
        assertEquals("13800138000", group.mobile());
        assertSame(active, group.profileSource());
        assertEquals(1, group.accountStatus());
        assertEquals(LocalDateTime.of(2025, 1, 1, 0, 0), group.createdAt());
        assertEquals(List.of(1L, 2L), group.userIdsToBind());
    }

    @Test
    void reusesExistingAccountAndSkipsExistingBinding() {
        SysAccount account = account(10L, "13800138000");
        SysUser bound = user(1L, "13800138000", 1, "用户", null, null);
        bound.setAccountId(10L);

        MultiPlatformAccountMigrationPlan plan = planner.plan(List.of(bound), List.of(account));

        assertFalse(plan.hasConflicts());
        assertEquals(0, plan.accountCreateCount());
        assertEquals(0, plan.identityBindCount());
        assertEquals(10L, plan.accountGroups().getFirst().existingAccountId());
    }

    @Test
    void reportsDanglingAndMismatchedBindingsBeforeWriting() {
        SysAccount account = account(10L, "13900139000");
        SysUser mismatched = user(1L, "13800138000", 1, "用户A", null, null);
        mismatched.setAccountId(10L);
        SysUser dangling = user(2L, "13700137000", 1, "用户B", null, null);
        dangling.setAccountId(99L);

        MultiPlatformAccountMigrationPlan plan = planner.plan(
                List.of(mismatched, dangling),
                List.of(account)
        );

        assertTrue(plan.hasConflicts());
        assertEquals(2, plan.conflicts().size());
        assertTrue(plan.conflicts().stream().anyMatch(value -> value.contains("手机号不一致")));
        assertTrue(plan.conflicts().stream().anyMatch(value -> value.contains("关联不存在")));
    }

    private SysUser user(
            Long id,
            String mobile,
            Integer status,
            String nickname,
            LocalDateTime createdAt,
            LocalDateTime updatedAt
    ) {
        SysUser user = new SysUser();
        user.setId(id);
        user.setMobile(mobile);
        user.setStatus(status);
        user.setNickname(nickname);
        user.setCreatedAt(createdAt);
        user.setUpdatedAt(updatedAt);
        return user;
    }

    private SysAccount account(Long id, String mobile) {
        SysAccount account = new SysAccount();
        account.setId(id);
        account.setMobile(mobile);
        return account;
    }
}
