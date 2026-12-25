package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.config.AuthLoginProperties;
import com.nevermiss.model.dto.MobileLoginDTO;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.LoginVO;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

import java.lang.reflect.Proxy;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;

class AccountAuthenticationServiceTest {

    private static final String SECRET = "test-jwt-secret-32-bytes-minimum!!";
    private static final PasswordEncoder PASSWORD_ENCODER = new BCryptPasswordEncoder();
    private static final String DEMO_PASSWORD = "NeverMiss123!";
    private static final String DEMO_HASH = PASSWORD_ENCODER.encode(DEMO_PASSWORD);

    @Test
    void loginByMobileWithValidPasswordBuildsAccountLoginResultWithV2Token() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 1, DEMO_HASH));
        state.identitiesByAccountId = Map.of(900L, List.of(
                identity(101L, 900L, "tenant-a", 1, "ou-a", 1),
                identity(102L, 900L, "tenant-b", 2, "ou-b", 2),
                identity(103L, 900L, "tenant-c", 1, "ou-c", 0)
        ));
        JwtTokenService jwtTokenService = jwtTokenService();

        LoginVO login = service(state, jwtTokenService, defaultProperties()).loginByMobile(" 13800138000 ", DEMO_PASSWORD);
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
    void passwordlessLoginIsRejectedByDefaultWithUnified401() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 1, DEMO_HASH));
        state.identitiesByAccountId = Map.of(900L, List.of(identity(101L, 900L, "tenant-a", 1, "ou-a", 1)));

        AuthLoginProperties props = defaultProperties();
        assertFalse(props.isPasswordlessDemoEnabled(), "免密演示开关默认必须关闭");

        BusinessException ex = assertThrows(
                BusinessException.class,
                () -> service(state, jwtTokenService(), props).loginByMobile("13800138000", null)
        );
        assertEquals(401, ex.getCode());
        assertEquals(AccountAuthenticationServiceImpl.AUTH_FAILED_MESSAGE, ex.getMessage());
    }

    @Test
    void allAuthFailureCausesReturnIdenticalUnified401ToPreventAccountEnumeration() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of(
                "13800138001", account(901L, "13800138001", 0, DEMO_HASH),
                "13800138002", account(902L, "13800138002", 1, DEMO_HASH),
                "13800138003", account(903L, "13800138003", 1, null),
                "13800138004", account(904L, "13800138004", 1, DEMO_HASH)
        );
        state.identitiesByAccountId = Map.of(
                901L, List.of(identity(101L, 901L, "tenant-a", 1, "ou-1", 1)),
                902L, List.of(identity(102L, 902L, "tenant-a", 1, "ou-2", 0)),
                903L, List.of(identity(103L, 903L, "tenant-a", 1, "ou-3", 1)),
                904L, List.of(identity(104L, 904L, "tenant-a", 1, "ou-4", 1))
        );

        AccountAuthenticationServiceImpl svc = service(state, jwtTokenService(), defaultProperties());

        // 1. 不存在的手机号（旧行为会返回 404 导致账号枚举）
        BusinessException notFound = assertThrows(BusinessException.class, () -> svc.loginByMobile("13999999999", DEMO_PASSWORD));
        // 2. 已禁用账号（旧行为会提示「用户已禁用」）
        BusinessException disabled = assertThrows(BusinessException.class, () -> svc.loginByMobile("13800138001", DEMO_PASSWORD));
        // 3. 无有效平台身份
        BusinessException noIdentity = assertThrows(BusinessException.class, () -> svc.loginByMobile("13800138002", DEMO_PASSWORD));
        // 4. 数据库 password_hash 为空
        BusinessException nullHash = assertThrows(BusinessException.class, () -> svc.loginByMobile("13800138003", DEMO_PASSWORD));
        // 5. 密码错误
        BusinessException wrongPwd = assertThrows(BusinessException.class, () -> svc.loginByMobile("13800138004", "WrongPassword!"));

        for (BusinessException ex : List.of(notFound, disabled, noIdentity, nullHash, wrongPwd)) {
            assertEquals(401, ex.getCode());
            assertEquals(AccountAuthenticationServiceImpl.AUTH_FAILED_MESSAGE, ex.getMessage());
        }
    }

    @Test
    void optInPasswordlessDemoModeAllowsEmptyPasswordButStillChecksWrongPasswordAndUnified401() {
        MapperState state = new MapperState();
        state.accountsByMobile = Map.of("13800138000", account(900L, "13800138000", 1, DEMO_HASH));
        state.identitiesByAccountId = Map.of(900L, List.of(identity(101L, 900L, "tenant-a", 1, "ou-a", 1)));

        AuthLoginProperties optInProps = defaultProperties();
        optInProps.setPasswordlessDemoEnabled(true);
        AccountAuthenticationServiceImpl svc = service(state, jwtTokenService(), optInProps);

        // 显式开启免密演示开关时，留空密码可登录
        LoginVO ok = svc.loginByMobile("13800138000", "");
        assertEquals(900L, ok.getAccountId());

        // 但若传入了错误密码，仍拒绝登录
        BusinessException wrongPwd = assertThrows(BusinessException.class, () -> svc.loginByMobile("13800138000", "bad-pwd"));
        assertEquals(401, wrongPwd.getCode());
        assertEquals(AccountAuthenticationServiceImpl.AUTH_FAILED_MESSAGE, wrongPwd.getMessage());

        // 不存在账号仍返回统一 401
        BusinessException missing = assertThrows(BusinessException.class, () -> svc.loginByMobile("13900000000", ""));
        assertEquals(401, missing.getCode());
        assertEquals(AccountAuthenticationServiceImpl.AUTH_FAILED_MESSAGE, missing.getMessage());
    }

    @Test
    void accountAndLoginDtoExcludeSecretsFromToString() {
        SysAccount acc = account(1L, "13800138000", 1, DEMO_HASH);
        assertFalse(acc.toString().contains(DEMO_HASH));

        MobileLoginDTO dto = new MobileLoginDTO();
        dto.setMobile("13800138000");
        dto.setPassword("SuperSecretPass!");
        assertFalse(dto.toString().contains("SuperSecretPass!"));
    }

    private AuthLoginProperties defaultProperties() {
        return new AuthLoginProperties();
    }

    private AccountAuthenticationServiceImpl service(
            MapperState state,
            JwtTokenService jwtTokenService,
            AuthLoginProperties properties
    ) {
        return new AccountAuthenticationServiceImpl(
                accountMapper(state),
                userMapper(state),
                jwtTokenService,
                PASSWORD_ENCODER,
                properties
        );
    }

    private JwtTokenService jwtTokenService() {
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

    private static SysAccount account(Long id, String mobile, Integer status, String passwordHash) {
        SysAccount account = new SysAccount();
        account.setId(id);
        account.setMobile(mobile);
        account.setPasswordHash(passwordHash);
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
