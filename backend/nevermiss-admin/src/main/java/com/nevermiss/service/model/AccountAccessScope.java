package com.nevermiss.service.model;

import java.util.List;

public record AccountAccessScope(
        List<Long> platformIdentityIds,
        List<Long> monitoringGroupIds,
        List<String> platformOpenIds
) {

    public AccountAccessScope(List<Long> platformIdentityIds, List<Long> monitoringGroupIds) {
        this(platformIdentityIds, monitoringGroupIds, List.of());
    }

    public AccountAccessScope {
        platformIdentityIds = List.copyOf(platformIdentityIds == null ? List.of() : platformIdentityIds);
        monitoringGroupIds = List.copyOf(monitoringGroupIds == null ? List.of() : monitoringGroupIds);
        platformOpenIds = List.copyOf(platformOpenIds == null ? List.of() : platformOpenIds);
    }

    public static AccountAccessScope empty() {
        return new AccountAccessScope(List.of(), List.of(), List.of());
    }
}
