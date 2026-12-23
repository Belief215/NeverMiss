package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.model.dto.MobileLoginDTO;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import com.nevermiss.service.AccountAuthenticationService;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class AuthControllerAccountLoginTest {

    @Test
    void mobileLoginReturnsAccountLoginResult() {
        LoginState state = new LoginState();
        AuthController controller = controller(state);
        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile(" 13800138000 ");

        Result<LoginVO> result = controller.loginByMobile(request);

        assertEquals(200, result.getCode());
        assertEquals("13800138000", state.lastMobile);
        assertEquals(900L, result.getData().getAccountId());
        assertEquals("Bearer", result.getData().getTokenType());
        assertEquals(1, result.getData().getPlatformIdentities().size());
        assertEquals(101L, result.getData().getPlatformIdentities().get(0).getId());
    }

    @Test
    void mobileLoginRejectsInvalidMobileBeforeServiceCall() {
        LoginState state = new LoginState();
        AuthController controller = controller(state);
        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile("123");

        assertThrows(BusinessException.class, () -> controller.loginByMobile(request));
        assertEquals(null, state.lastMobile);
    }

    private AuthController controller(LoginState state) {
        AuthController controller = new AuthController();
        ReflectionTestUtils.setField(controller, "accountAuthenticationService", accountAuthenticationService(state));
        return controller;
    }

    private AccountAuthenticationService accountAuthenticationService(LoginState state) {
        return (AccountAuthenticationService) Proxy.newProxyInstance(
                AccountAuthenticationService.class.getClassLoader(),
                new Class<?>[]{AccountAuthenticationService.class},
                (proxy, method, args) -> {
                    if ("loginByMobile".equals(method.getName())) {
                        state.lastMobile = (String) args[0];
                        return loginVO();
                    }
                    if ("toString".equals(method.getName())) {
                        return "AccountAuthenticationServiceFake";
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private LoginVO loginVO() {
        PlatformIdentityVO identity = new PlatformIdentityVO();
        identity.setId(101L);
        identity.setTenantId("tenant-a");
        identity.setPlatformType(1);
        identity.setOpenId("ou-a");

        LoginVO loginVO = new LoginVO();
        loginVO.setAccountId(900L);
        loginVO.setMobile("13800138000");
        loginVO.setToken("token");
        loginVO.setTokenType("Bearer");
        loginVO.setPlatformIdentities(List.of(identity));
        return loginVO;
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

    private static class LoginState {
        private String lastMobile;
    }
}
