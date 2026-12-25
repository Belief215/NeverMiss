package com.nevermiss.common.security;

import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ServiceTokenFilterTest {

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void rejectsAllInternalRequestsWhenTokenNotConfigured() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "");

        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/internal/assistant/tasks");
        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(request, response, noopChain());

        assertEquals(401, response.getStatus());
    }

    @Test
    void rejectsMissingHeader() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "secret-token");

        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/internal/assistant/tasks");
        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(request, response, noopChain());

        assertEquals(401, response.getStatus());
    }

    @Test
    void rejectsWrongToken() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "secret-token");

        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/internal/assistant/tasks");
        request.addHeader(ServiceTokenFilter.HEADER, "wrong-token");
        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(request, response, noopChain());

        assertEquals(401, response.getStatus());
    }

    @Test
    void passesThroughWithCorrectToken() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "secret-token");

        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/internal/assistant/tasks");
        request.addHeader(ServiceTokenFilter.HEADER, "secret-token");
        MockHttpServletResponse response = new MockHttpServletResponse();
        final boolean[] reached = {false};
        filter.doFilter(request, response, (req, res) -> reached[0] = true);

        assertEquals(200, response.getStatus());
        assertEquals(true, reached[0]);
    }

    @Test
    void skipsFilterForNonInternalPaths() {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/home/key/task");
        assertEquals(true, filter.shouldNotFilter(request));
    }

    @Test
    void guardsAdminDlqEndpointsAndRejectsOrdinaryUserJwtContextWithoutServiceToken() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "secret-token");

        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/admin/ai/dlq/batches");
        assertFalse(filter.shouldNotFilter(request));

        // 模拟普通移动端用户已通过 JwtAuthenticationFilter 注入 ROLE_USER
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken("mobile-user", null, List.of(new SimpleGrantedAuthority("ROLE_USER")))
        );

        MockHttpServletResponse response = new MockHttpServletResponse();
        final boolean[] reached = {false};
        filter.doFilter(request, response, (req, res) -> reached[0] = true);

        assertEquals(401, response.getStatus());
        assertFalse(reached[0]);
    }

    @Test
    void grantsServiceAdminRoleForAdminDlqWithValidServiceTokenAndClearsContext() throws Exception {
        ServiceTokenFilter filter = new ServiceTokenFilter();
        ReflectionTestUtils.setField(filter, "serviceToken", "secret-token");

        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/api/admin/ai/dlq/retry");
        request.addHeader(ServiceTokenFilter.HEADER, "secret-token");
        MockHttpServletResponse response = new MockHttpServletResponse();
        final Authentication[] capturedAuth = {null};
        filter.doFilter(request, response, (req, res) -> capturedAuth[0] = SecurityContextHolder.getContext().getAuthentication());

        assertEquals(200, response.getStatus());
        assertNotNull(capturedAuth[0]);
        assertTrue(capturedAuth[0].getAuthorities().stream()
                .anyMatch(a -> ServiceTokenFilter.ROLE_SERVICE_ADMIN.equals(a.getAuthority())));
        assertNull(SecurityContextHolder.getContext().getAuthentication());
    }

    private FilterChain noopChain() {
        return (req, res) -> {
        };
    }
}
