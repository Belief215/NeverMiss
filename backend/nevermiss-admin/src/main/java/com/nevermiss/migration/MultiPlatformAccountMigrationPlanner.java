package com.nevermiss.migration;

import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.function.Function;
import java.util.stream.Collectors;

@Component
public class MultiPlatformAccountMigrationPlanner {

    private static final Integer STATUS_ACTIVE = 1;

    public MultiPlatformAccountMigrationPlan plan(List<SysUser> users, List<SysAccount> accounts) {
        List<String> conflicts = new ArrayList<>();
        Map<Long, SysAccount> accountsById = accounts.stream()
                .collect(Collectors.toMap(SysAccount::getId, Function.identity()));
        Map<String, SysAccount> accountsByMobile = indexAccountsByMobile(accounts, conflicts);
        Map<String, List<SysUser>> usersByMobile = users.stream()
                .filter(user -> normalizedMobile(user.getMobile()) != null)
                .collect(Collectors.groupingBy(
                        user -> normalizedMobile(user.getMobile()),
                        LinkedHashMap::new,
                        Collectors.toList()
                ));

        List<MultiPlatformAccountMigrationPlan.AccountGroup> groups = new ArrayList<>();
        int bindCount = 0;

        for (Map.Entry<String, List<SysUser>> entry : usersByMobile.entrySet()) {
            String mobile = entry.getKey();
            List<SysUser> mobileUsers = entry.getValue();
            validateExistingBindings(mobile, mobileUsers, accountsById, conflicts);

            SysAccount existingAccount = accountsByMobile.get(mobile);
            List<Long> userIdsToBind = mobileUsers.stream()
                    .filter(user -> user.getAccountId() == null)
                    .map(SysUser::getId)
                    .toList();
            bindCount += userIdsToBind.size();

            groups.add(new MultiPlatformAccountMigrationPlan.AccountGroup(
                    mobile,
                    existingAccount == null ? null : existingAccount.getId(),
                    selectProfileSource(mobileUsers),
                    resolveAccountStatus(mobileUsers),
                    resolveCreatedAt(mobileUsers),
                    userIdsToBind
            ));
        }

        int createCount = (int) groups.stream()
                .filter(group -> group.existingAccountId() == null)
                .count();
        return new MultiPlatformAccountMigrationPlan(
                usersByMobile.values().stream().mapToInt(List::size).sum(),
                createCount,
                bindCount,
                List.copyOf(groups),
                List.copyOf(conflicts)
        );
    }

    private Map<String, SysAccount> indexAccountsByMobile(List<SysAccount> accounts, List<String> conflicts) {
        Map<String, SysAccount> accountsByMobile = new LinkedHashMap<>();
        for (SysAccount account : accounts) {
            String mobile = normalizedMobile(account.getMobile());
            if (mobile == null) {
                conflicts.add("sys_account.id=" + account.getId() + " 的手机号为空");
                continue;
            }
            SysAccount previous = accountsByMobile.putIfAbsent(mobile, account);
            if (previous != null && !Objects.equals(previous.getId(), account.getId())) {
                conflicts.add("手机号 " + mobile + " 对应多个 sys_account");
            }
        }
        return accountsByMobile;
    }

    private void validateExistingBindings(
            String mobile,
            List<SysUser> users,
            Map<Long, SysAccount> accountsById,
            List<String> conflicts
    ) {
        for (SysUser user : users) {
            if (user.getAccountId() == null) {
                continue;
            }
            SysAccount account = accountsById.get(user.getAccountId());
            if (account == null) {
                conflicts.add("sys_user.id=" + user.getId() + " 关联不存在的 account_id=" + user.getAccountId());
                continue;
            }
            if (!mobile.equals(normalizedMobile(account.getMobile()))) {
                conflicts.add("sys_user.id=" + user.getId() + " 与 sys_account.id="
                        + account.getId() + " 的手机号不一致");
            }
        }
    }

    private SysUser selectProfileSource(List<SysUser> users) {
        Comparator<SysUser> comparator = Comparator
                .comparing((SysUser user) -> STATUS_ACTIVE.equals(user.getStatus()))
                .thenComparing(SysUser::getUpdatedAt, Comparator.nullsFirst(LocalDateTime::compareTo))
                .thenComparing(SysUser::getId, Comparator.nullsFirst(Long::compareTo));
        return users.stream().max(comparator).orElseThrow();
    }

    private Integer resolveAccountStatus(List<SysUser> users) {
        return users.stream().allMatch(user -> Integer.valueOf(0).equals(user.getStatus())) ? 0 : 1;
    }

    private LocalDateTime resolveCreatedAt(List<SysUser> users) {
        return users.stream()
                .map(SysUser::getCreatedAt)
                .filter(Objects::nonNull)
                .min(LocalDateTime::compareTo)
                .orElse(null);
    }

    private String normalizedMobile(String mobile) {
        if (mobile == null) {
            return null;
        }
        String normalized = mobile.trim();
        return normalized.isEmpty() ? null : normalized;
    }
}
