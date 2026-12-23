package com.nevermiss.service.impl;

import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.stereotype.Service;

import java.util.LinkedHashSet;
import java.util.List;

@Service
public class AccountAccessScopeServiceImpl implements AccountAccessScopeService {

    private final SysUserMapper sysUserMapper;
    private final SysUserGroupRelationMapper sysUserGroupRelationMapper;

    public AccountAccessScopeServiceImpl(
            SysUserMapper sysUserMapper,
            SysUserGroupRelationMapper sysUserGroupRelationMapper
    ) {
        this.sysUserMapper = sysUserMapper;
        this.sysUserGroupRelationMapper = sysUserGroupRelationMapper;
    }

    @Override
    public AccountAccessScope resolveScope(Long accountId) {
        if (accountId == null) {
            return AccountAccessScope.empty();
        }

        List<SysUser> platformIdentities = sysUserMapper.selectActiveByAccountId(accountId);
        List<Long> platformIdentityIds = platformIdentities.stream()
                .map(SysUser::getId)
                .filter(id -> id != null)
                .collect(() -> new LinkedHashSet<Long>(), LinkedHashSet::add, LinkedHashSet::addAll)
                .stream().toList();
        if (platformIdentityIds.isEmpty()) {
            return AccountAccessScope.empty();
        }

        List<Long> monitoringGroupIds = sysUserGroupRelationMapper
                .selectMonitoringGroupIdsByUserIds(platformIdentityIds)
                .stream()
                .filter(id -> id != null)
                .collect(() -> new LinkedHashSet<Long>(), LinkedHashSet::add, LinkedHashSet::addAll)
                .stream().toList();

        List<String> platformOpenIds = platformIdentities.stream()
                .map(SysUser::getOpenId)
                .filter(openId -> openId != null && !openId.isBlank())
                .collect(() -> new LinkedHashSet<String>(), LinkedHashSet::add, LinkedHashSet::addAll)
                .stream().toList();

        return new AccountAccessScope(platformIdentityIds, monitoringGroupIds, platformOpenIds);
    }
}
