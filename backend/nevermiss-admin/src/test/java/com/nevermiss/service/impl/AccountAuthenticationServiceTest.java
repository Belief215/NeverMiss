package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.LoginVO;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class AccountAuthenticationServiceTest {

    private static final String SECRET = "test-jwt-secret-32-bytes-minimum!!";

    @Test
    void loginByMobileBuildsAccountLoginResultWithV2Token() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 1));
        state.identitiesByAccountId = Map.of(900L, List.of(
                identity(101L, 900L, "tenant-a", 1, "ou-a", 1),
                identity(102L, 900L, "tenant-b", 2, "ou-b", 2),
                identity(103L, 900L, "tenant-c", 1, "ou-c", 0)
        ));
        JwtTokenService jwtTokenService = jwtTokenService(state);

        LoginVO login = service(state, jwtTokenService).loginByMobile(" 13800138000 ");
        CurrentUser currentUser = jwtTokenService.parseToken(login.getToken());

        assertEquals(900L, login.getAccountId());
        assertEquals("13800138000", login.getMobile());
        assertEquals("Bearer", login.getTokenType());
        assertEquals(2, login.getPlatformIdentities().size());
        assertEquals(List.of(101L, 102L), login.getPlatformIdentities().stream().map(identity -> identity.getId()).toList());
        assertEquals(900L, currentUser.accountId());
        assertEquals(2, currentUser.tokenVersion());
    }

    @Test
    void rejectsDisabledAccount() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 0));

        assertThrows(BusinessException.class, () -> service(state, jwtTokenService(state)).loginByMobile("13800138000"));
    }

    @Test
    void rejectsAccountWithoutActivePlatformIdentity() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 1));
        state.identitiesByAccountId = Map.of(900L, List.of(identity(101L, 900L, "tenant-a", 1, "ou-a", 0)));

        assertThrows(BusinessException.class, () -> service(state, jwtTokenService(state)).loginByMobile("13800138000"));
    }

    private AccountAuthenticationServiceImpl service(MapperState state, JwtTokenService jwtTokenService) {
        return new AccountAuthenticationServiceImpl(accountMapper(state), userMapper(state), jwtTokenService);
    }

    private JwtTokenService jwtTokenService(MapperState state) {
        return new JwtTokenService(SECRET, 3600);
    }

    private SysAccountMapper accountMapper(MapperState state) {
        return (SysAccountMapper) Proxy.newProxyInstance(
                SysAccountMapper.class.getClassLoader(),
                new Class<?>[]{SysAccountMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectByMobile" -> state.accountsByMobile.get((String) args[0]);
                    case "toString" -> "SysAccountMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysUserMapper userMapper(MapperState state) {
        return (SysUserMapper) Proxy.newProxyInstance(
                SysUserMapper.class.getClassLoader(),
                new Class<?>[]{SysUserMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectActiveByAccountId" -> state.identitiesByAccountId.getOrDefault((Long) args[0], List.of());
                    case "selectById" -> null;
                    case "toString" -> "SysUserMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private Object defaultValue(Class<?> returnType) {
        if (!returnType.isPrimitive()) {
            return null;
        }
        if (returnType.equals(boolean.class)) {
            return false;
        }
        if (returnType.equals(char.class)) {
            return '\0';
        }
        return 0;
    }

    private static SysAccount account(Long id, String mobile, Integer status) {
        SysAccount account = new SysAccount();
        account.setId(id);
        account.setMobile(mobile);
        account.setNickname("主账号");
        account.setStatus(status);
        return account;
    }

    private static SysUser identity(Long id, Long accountId, String tenantId, Integer platformType, String openId, Integer status) {
        SysUser identity = new SysUser();
        identity.setId(id);
        identity.setAccountId(accountId);
        identity.setTenantId(tenantId);
        identity.setPlatformType(platformType);
        identity.setOpenId(openId);
        identity.setNickname("身份" + id);
        identity.setStatus(status);
        return identity;
    }

    private static class MapperState {
        private Map<String, SysAccount> accountsByMobile = Map.of();
        private Map<Long, List<SysUser>> identitiesByAccountId = Map.of();
    }
}
