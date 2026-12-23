package com.nevermiss.migration;

import com.baomidou.mybatisplus.core.toolkit.IdWorker;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.file.Path;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Service
public class MultiPlatformAccountMigrationService {

    private final SysUserMapper sysUserMapper;
    private final SysAccountMapper sysAccountMapper;
    private final MultiPlatformAccountMigrationPlanner planner;
    private final MultiPlatformAccountMigrationAuditExporter auditExporter;

    public MultiPlatformAccountMigrationService(
            SysUserMapper sysUserMapper,
            SysAccountMapper sysAccountMapper,
            MultiPlatformAccountMigrationPlanner planner,
            MultiPlatformAccountMigrationAuditExporter auditExporter
    ) {
        this.sysUserMapper = sysUserMapper;
        this.sysAccountMapper = sysAccountMapper;
        this.planner = planner;
        this.auditExporter = auditExporter;
    }

    public MultiPlatformAccountMigrationPlan preview() {
        return planner.plan(sysUserMapper.selectList(null), sysAccountMapper.selectList(null));
    }

    @Transactional
    public MultiPlatformAccountMigrationPlan migrate(boolean backupConfirmed, Path auditFile) {
        if (!backupConfirmed) {
            throw new IllegalStateException("正式迁移前必须确认目标数据库已备份");
        }

        List<SysUser> users = sysUserMapper.selectAllForAccountMigration();
        List<SysAccount> accounts = sysAccountMapper.selectAllForUpdate();
        MultiPlatformAccountMigrationPlan plan = planner.plan(users, accounts);
        if (plan.hasConflicts()) {
            throw new IllegalStateException("迁移预检发现冲突: " + String.join("; ", plan.conflicts()));
        }

        Map<String, Long> targetAccountIds = allocateTargetAccountIds(plan);
        auditExporter.export(auditFile, plan, users, targetAccountIds);

        LocalDateTime now = LocalDateTime.now();
        for (MultiPlatformAccountMigrationPlan.AccountGroup group : plan.accountGroups()) {
            Long accountId = targetAccountIds.get(group.mobile());
            if (group.existingAccountId() == null) {
                createAccount(group, accountId, now);
            }
            for (Long userId : group.userIdsToBind()) {
                int updated = sysUserMapper.bindAccountIfAbsent(userId, accountId);
                if (updated != 1) {
                    throw new IllegalStateException("绑定平台身份失败，sys_user.id=" + userId);
                }
            }
        }
        return plan;
    }

    private Map<String, Long> allocateTargetAccountIds(MultiPlatformAccountMigrationPlan plan) {
        Map<String, Long> targetAccountIds = new LinkedHashMap<>();
        for (MultiPlatformAccountMigrationPlan.AccountGroup group : plan.accountGroups()) {
            targetAccountIds.put(
                    group.mobile(),
                    group.existingAccountId() == null ? IdWorker.getId() : group.existingAccountId()
            );
        }
        return targetAccountIds;
    }

    private void createAccount(
            MultiPlatformAccountMigrationPlan.AccountGroup group,
            Long accountId,
            LocalDateTime now
    ) {
        SysUser profileSource = group.profileSource();
        SysAccount account = new SysAccount();
        account.setId(accountId);
        account.setMobile(group.mobile());
        account.setNickname(profileSource.getNickname());
        account.setAvatarUrl(profileSource.getAvatarUrl());
        account.setStatus(group.accountStatus());
        account.setCreatedAt(group.createdAt() == null ? now : group.createdAt());
        account.setUpdatedAt(now);

        if (sysAccountMapper.insert(account) != 1) {
            throw new IllegalStateException("创建主账号失败，mobile=" + group.mobile());
        }
    }
}
