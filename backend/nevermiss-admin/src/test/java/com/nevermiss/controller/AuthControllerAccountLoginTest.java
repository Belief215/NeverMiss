package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.common.security.AuthLoginRateLimiter;
import com.nevermiss.config.AuthLoginProperties;
import com.nevermiss.model.dto.MobileLoginDTO;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import com.nevermiss.service.AccountAuthenticationService;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;

class AuthControllerAccountLoginTest {

    @Test
    void mobileLoginReturnsAccountLoginResult() {
        LoginState state = new LoginState();
        AuthController controller = controller(state, null);
        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile(" 13800138000 ");
        request.setPassword("NeverMiss123!");

        ResponseEntity<Result<LoginVO>> response = controller.loginByMobile(request, mockRequest("127.0.0.1"));

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(200, response.getBody().getCode());
        assertEquals("13800138000", state.lastMobile);
        assertEquals("NeverMiss123!", state.lastPassword);
        assertEquals(900L, response.getBody().getData().getAccountId());
        assertEquals("Bearer", response.getBody().getData().getTokenType());
        assertEquals(1, response.getBody().getData().getPlatformIdentities().size());
        assertEquals(101L, response.getBody().getData().getPlatformIdentities().get(0).getId());
    }

    @Test
    void mobileLoginRejectsInvalidMobileBeforeServiceCall() {
        LoginState state = new LoginState();
        AuthController controller = controller(state, null);
        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile("123");

        ResponseEntity<Result<LoginVO>> response = controller.loginByMobile(request, mockRequest("127.0.0.1"));

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(400, response.getBody().getCode());
        assertNull(state.lastMobile);
    }

    @Test
    void mobileLoginPropagatesUnifiedHttp401OnAuthFailure() {
        LoginState state = new LoginState();
        state.throwAuthFailure = true;
        AuthController controller = controller(state, null);
        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile("13800138000");
        request.setPassword("wrong");

        ResponseEntity<Result<LoginVO>> response = controller.loginByMobile(request, mockRequest("127.0.0.1"));

        assertEquals(HttpStatus.UNAUTHORIZED, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(401, response.getBody().getCode());
        assertEquals("手机号或密码错误", response.getBody().getMsg());
    }

    @Test
    void mobileLoginReturnsHttp429WithRetryAfterWhenRateLimited() {
        LoginState state = new LoginState();
        AuthLoginProperties props = new AuthLoginProperties();
        props.setRateLimitMaxAttemptsPerMobile(2);
        props.setRateLimitMaxAttemptsPerIp(10);
        props.setRateLimitWindowSeconds(60);
        AuthLoginRateLimiter limiter = new AuthLoginRateLimiter(props, null);
        AuthController controller = controller(state, limiter);

        MobileLoginDTO request = new MobileLoginDTO();
        request.setMobile("13800138000");
        request.setPassword("NeverMiss123!");

        assertEquals(HttpStatus.OK, controller.loginByMobile(request, mockRequest("10.0.0.1")).getStatusCode());
        assertEquals(HttpStatus.OK, controller.loginByMobile(request, mockRequest("10.0.0.1")).getStatusCode());

        ResponseEntity<Result<LoginVO>> blocked = controller.loginByMobile(request, mockRequest("10.0.0.1"));
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, blocked.getStatusCode());
        assertNotNull(blocked.getHeaders().getFirst(HttpHeaders.RETRY_AFTER));
        assertNotNull(blocked.getBody());
        assertEquals(429, blocked.getBody().getCode());
    }

    private MockHttpServletRequest mockRequest(String remoteAddr) {
        MockHttpServletRequest req = new MockHttpServletRequest();
        req.setRemoteAddr(remoteAddr);
        return req;
    }

    private AuthController controller(LoginState state, AuthLoginRateLimiter limiter) {
        AuthController controller = new AuthController();
        ReflectionTestUtils.setField(controller, "accountAuthenticationService", accountAuthenticationService(state));
        ReflectionTestUtils.setField(controller, "authLoginRateLimiter", limiter);
        return controller;
    }

    private AccountAuthenticationService accountAuthenticationService(LoginState state) {
        return (AccountAuthenticationService) Proxy.newProxyInstance(
                AccountAuthenticationService.class.getClassLoader(),
                new Class<?>[]{AccountAuthenticationService.class},
                (proxy, method, args) -> {
                    if ("loginByMobile".equals(method.getName())) {
                        state.lastMobile = (String) args[0];
                        state.lastPassword = args.length > 1 ? (String) args[1] : null;
                        if (state.throwAuthFailure) {
                            throw new BusinessException(401, "手机号或密码错误");
                        }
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
        private String lastPassword;
        private boolean throwAuthFailure;
    }
}
