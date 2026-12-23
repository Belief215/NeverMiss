package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.InternalToolScopeService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

@Service
public class InternalToolScopeServiceImpl implements InternalToolScopeService {

    @Autowired
    private SysAccountMapper sysAccountMapper;
    @Autowired
    private AccountAccessScopeService accountAccessScopeService;

    @Override
    public List<Long> validateScope(Long accountId, List<Long> requestedGroupIds) {
        if (accountId == null) {
            throw new BusinessException(400, "accountId is required");
        }

        SysAccount account = sysAccountMapper.selectById(accountId);
        if (account == null) {
            throw new BusinessException(404, "account not found");
        }
        if (account.getStatus() != null && account.getStatus() == 0) {
            throw new BusinessException(403, "account is disabled");
        }

        AccountAccessScope scope = accountAccessScopeService.resolveScope(accountId);
        // LinkedHashSet keeps the visible scope order stable for callers.
        Set<Long> visible = new LinkedHashSet<>(
                scope == null || scope.monitoringGroupIds() == null ? List.of() : scope.monitoringGroupIds()
        );

        if (requestedGroupIds == null || requestedGroupIds.isEmpty()) {
            return new ArrayList<>(visible);
        }

        // Requested groups must be a subset of the visible scope.
        for (Long groupId : requestedGroupIds) {
            if (groupId == null || !visible.contains(groupId)) {
                throw new BusinessException(403, "group is outside the account scope");
            }
        }
        return new ArrayList<>(new LinkedHashSet<>(requestedGroupIds));
    }
}
