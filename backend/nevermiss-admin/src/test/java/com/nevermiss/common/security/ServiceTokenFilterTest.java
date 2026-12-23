package com.nevermiss.common.security;

import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.util.ReflectionTestUtils;

import static org.junit.jupiter.api.Assertions.assertEquals;

class ServiceTokenFilterTest {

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

    private FilterChain noopChain() {
        return (req, res) -> {
        };
    }
}
