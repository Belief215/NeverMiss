package com.nevermiss.common.security;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 畸形 / 被篡改的 JWT 必须以 401 结束，而不是 500。
 *
 * <p>回归背景：过滤器原先未捕获 {@code JwtException}，异常会穿透到全局异常处理器
 * 的兜底分支，返回 500 并把解析细节写进响应体。虽不影响鉴权结论（请求同样被拒），
 * 但状态码错误且泄露内部信息。
 */
class JwtAuthenticationFilterTest {

    private static final String SECRET = "test-jwt-secret-32-bytes-minimum!!";

    private JwtAuthenticationFilter filter() {
        return new JwtAuthenticationFilter(new JwtTokenService(SECRET, 3600));
    }

    private MockHttpServletResponse runWithToken(String token) throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/history/items");
        if (token != null) {
            request.addHeader("Authorization", "Bearer " + token);
        }
        MockHttpServletResponse response = new MockHttpServletResponse();
        filter().doFilter(request, response, new MockFilterChain());
        return response;
    }

    @Test
    void malformedTokenYields401NotServerError() throws Exception {
        // 结构可见但不是合法 JWT 的串
        MockHttpServletResponse response = runWithToken("bogus.token.value");

        assertEquals(401, response.getStatus(),
                "畸形 token 必须返回 401，而不是 500（实测旧行为为 500）");
    }

    @Test
    void tamperedSignatureYields401() throws Exception {
        JwtTokenService service = new JwtTokenService(SECRET, 3600);
        String valid = service.generateAccountToken(900L, "13800138000");
        // 篡改签名段
        String tampered = valid.substring(0, valid.lastIndexOf('.') + 1) + "AAAAdeadbeef";

        MockHttpServletResponse response = runWithToken(tampered);

        assertEquals(401, response.getStatus(), "签名不符必须返回 401");
    }

    @Test
    void tokenSignedWithAnotherKeyYields401() throws Exception {
        JwtTokenService other = new JwtTokenService("another-secret-32-bytes-minimum!!!", 3600);
        String foreign = other.generateAccountToken(900L, "13800138000");

        MockHttpServletResponse response = runWithToken(foreign);

        assertEquals(401, response.getStatus(), "异密钥签发的 token 必须返回 401");
    }

    @Test
    void unauthorizedResponseDoesNotLeakParserDetails() throws Exception {
        MockHttpServletResponse response = runWithToken("not-a-jwt");

        String body = response.getContentAsString();
        // 不得回显 JWT 库的异常措辞或栈信息
        assertFalse(body.contains("Jwt"), "响应体不应出现 JWT 库名，实际: " + body);
        assertFalse(body.contains("io.jsonwebtoken"), "响应体不应出现异常栈，实际: " + body);
        assertFalse(body.contains("Exception"), "响应体不应回显异常类型，实际: " + body);
        assertTrue(body.contains("401"), "响应体应表达未授权，实际: " + body);
    }

    @Test
    void absentAuthorizationHeaderIsNotRejectedByThisFilter() throws Exception {
        // 无 Authorization 头时本过滤器不应拦截：是否放行交由 SecurityConfig 决定。
        MockHttpServletResponse response = runWithToken(null);

        assertEquals(200, response.getStatus(),
                "无 token 时过滤器应放行给后续链，而非直接 401");
    }
}
