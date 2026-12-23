package com.nevermiss.service;

import java.util.List;

/**
 * Validates that a requested service-to-service query stays inside the
 * target account's visible scope, and returns the effective group ids.
 */
public interface InternalToolScopeService {

    /**
     * @return the validated group ids (intersection of requested and visible)
     * @throws com.nevermiss.common.BusinessException when the account is unknown
     *         or the requested groups are not fully inside the visible scope
     */
    List<Long> validateScope(Long accountId, List<Long> requestedGroupIds);
}
