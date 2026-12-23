package com.nevermiss.service;

import com.nevermiss.service.model.AccountAccessScope;

public interface AccountAccessScopeService {

    AccountAccessScope resolveScope(Long accountId);
}
