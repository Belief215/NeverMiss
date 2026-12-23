package com.nevermiss.config;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.StompWebSocketEndpointRegistration;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class CorsConfigTest {

    @Test
    void corsConfigurationAllowsPatchPreflightAndDefaultsToLocalOriginsWithoutWildcard() {
        CorsConfigurationSource source = new CorsConfig().corsConfigurationSource();
        MockHttpServletRequest request = new MockHttpServletRequest("OPTIONS", "/group-sources/1/monitoring");

        CorsConfiguration configuration = source.getCorsConfiguration(request);

        assertNotNull(configuration);
        assertTrue(configuration.getAllowedMethods().contains("PATCH"));
        assertTrue(configuration.getAllowedMethods().contains("OPTIONS"));
        assertEquals(Boolean.TRUE, configuration.getAllowCredentials());
        assertNull(configuration.getAllowedOriginPatterns());
        assertNotNull(configuration.getAllowedOrigins());
        assertTrue(configuration.getAllowedOrigins().contains("http://localhost:5173"));
        assertTrue(configuration.getAllowedOrigins().contains("http://127.0.0.1:8080"));
        assertFalse(configuration.getAllowedOrigins().contains("*"));
        assertEquals("http://localhost:5173", configuration.checkOrigin("http://localhost:5173"));
        assertNull(configuration.checkOrigin("https://evil.example.com"));
    }

    @Test
    void corsConfigurationAppliesExplicitProductionOriginsOverride() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        props.getCors().setAllowedOrigins(List.of("https://app.nevermiss.example.com", "https://admin.nevermiss.example.com/"));

        CorsConfiguration configuration = new CorsConfig(props)
                .corsConfigurationSource()
                .getCorsConfiguration(new MockHttpServletRequest("OPTIONS", "/home/today"));

        assertNotNull(configuration);
        assertEquals(
                List.of("https://app.nevermiss.example.com", "https://admin.nevermiss.example.com"),
                configuration.getAllowedOrigins()
        );
        assertEquals("https://app.nevermiss.example.com", configuration.checkOrigin("https://app.nevermiss.example.com"));
        assertNull(configuration.checkOrigin("http://localhost:5173"));
    }

    @Test
    void corsConfigurationRejectsWildcardOrigin() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        props.getCors().setAllowedOrigins(List.of("*"));

        assertThrows(IllegalArgumentException.class, () -> new CorsConfig(props).corsConfigurationSource());
    }

    @Test
    void corsConfigurationFailsClosedWhenAllowedOriginsEmpty() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        props.getCors().setAllowedOrigins(List.of());

        CorsConfiguration configuration = new CorsConfig(props)
                .corsConfigurationSource()
                .getCorsConfiguration(new MockHttpServletRequest("OPTIONS", "/home/today"));

        assertNotNull(configuration);
        assertTrue(configuration.getAllowedOrigins().isEmpty());
        assertNull(configuration.checkOrigin("http://localhost:5173"));
    }

    @Test
    void webSocketEndpointAppliesConfiguredOriginsInsteadOfWildcard() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        props.getCors().setAllowedOrigins(List.of("https://app.nevermiss.example.com"));

        StompEndpointRegistry registry = mock(StompEndpointRegistry.class);
        StompWebSocketEndpointRegistration registration = mock(StompWebSocketEndpointRegistration.class);
        when(registry.addEndpoint("/ws")).thenReturn(registration);
        when(registration.setAllowedOrigins("https://app.nevermiss.example.com")).thenReturn(registration);

        new WebSocketConfig(props).registerStompEndpoints(registry);

        verify(registry).addEndpoint("/ws");
        verify(registration).setAllowedOrigins("https://app.nevermiss.example.com");
    }
}
