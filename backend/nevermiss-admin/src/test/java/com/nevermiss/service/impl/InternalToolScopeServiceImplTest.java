package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class InternalToolScopeServiceImplTest {

    @Test
    void rejectsUnknownAccount() {
        InternalToolScopeServiceImpl service = service(null, List.of());
        assertThrows(BusinessException.class, () -> service.validateScope(900L, List.of(10L)));
    }

    @Test
    void rejectsDisabledAccount() {
        SysAccount account = new SysAccount();
        account.setId(900L);
        account.setStatus(0);
        InternalToolScopeServiceImpl service = service(account, List.of(10L));
        assertThrows(BusinessException.class, () -> service.validateScope(900L, List.of(10L)));
    }

    @Test
    void rejectsGroupOutsideVisibleScope() {
        SysAccount account = new SysAccount();
        account.setId(900L);
        account.setStatus(1);
        InternalToolScopeServiceImpl service = service(account, List.of(10L));
        assertThrows(BusinessException.class, () -> service.validateScope(900L, List.of(99L)));
    }

    @Test
    void acceptsSubsetOfVisibleScope() {
        SysAccount account = new SysAccount();
        account.setId(900L);
        account.setStatus(1);
        InternalToolScopeServiceImpl service = service(account, List.of(10L, 20L));

        List<Long> scope = service.validateScope(900L, List.of(10L));

        assertEquals(List.of(10L), scope);
    }

    @Test
    void fallsBackToVisibleScopeWhenNoGroupsRequested() {
        SysAccount account = new SysAccount();
        account.setId(900L);
        account.setStatus(1);
        InternalToolScopeServiceImpl service = service(account, List.of(10L, 20L));

        List<Long> scope = service.validateScope(900L, List.of());

        assertEquals(List.of(10L, 20L), scope);
    }

    private InternalToolScopeServiceImpl service(SysAccount account, List<Long> visibleGroups) {
        SysAccountMapper mapper = (SysAccountMapper) java.lang.reflect.Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{SysAccountMapper.class},
                (proxy, method, args) -> "selectById".equals(method.getName()) ? account : null
        );
        AccountAccessScopeService scopeService = accountId ->
                new AccountAccessScope(List.of(1L), visibleGroups);

        InternalToolScopeServiceImpl service = new InternalToolScopeServiceImpl();
        ReflectionTestUtils.setField(service, "sysAccountMapper", mapper);
        ReflectionTestUtils.setField(service, "accountAccessScopeService", scopeService);
        return service;
    }
}
