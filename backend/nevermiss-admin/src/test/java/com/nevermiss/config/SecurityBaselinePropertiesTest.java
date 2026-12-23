package com.nevermiss.config;

import org.junit.jupiter.api.Test;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;
import org.springframework.mock.env.MockEnvironment;

import java.io.IOException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SecurityBaselinePropertiesTest {

    @Test
    void corsDefaultsContainOnlyLocalOrigins() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        List<String> origins = props.resolvedCorsAllowedOrigins();

        assertEquals(SecurityBaselineProperties.DEFAULT_LOCAL_CORS_ORIGINS, origins);
        assertTrue(origins.stream().allMatch(o -> o.startsWith("http://localhost:") || o.startsWith("http://127.0.0.1:")));
    }

    @Test
    void corsParsesCommaSeparatedEnvValueAndNormalizesTrailingSlash() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();
        props.getCors().setAllowedOrigins(List.of(" https://a.example.com/ , https://b.example.com "));

        assertEquals(
                List.of("https://a.example.com", "https://b.example.com"),
                props.resolvedCorsAllowedOrigins()
        );
    }

    @Test
    void corsRejectsWildcardAndNonHttpScheme() {
        SecurityBaselineProperties wildcard = new SecurityBaselineProperties();
        wildcard.getCors().setAllowedOrigins(List.of("https://*.example.com"));
        assertThrows(IllegalArgumentException.class, wildcard::resolvedCorsAllowedOrigins);

        SecurityBaselineProperties badScheme = new SecurityBaselineProperties();
        badScheme.getCors().setAllowedOrigins(List.of("ftp://files.example.com"));
        assertThrows(IllegalArgumentException.class, badScheme::resolvedCorsAllowedOrigins);
    }

    @Test
    void actuatorDefaultsToHealthAndInfoOnly() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();

        assertEquals(
                List.of("/actuator/health", "/actuator/health/**", "/actuator/info"),
                props.resolvedActuatorPublicPaths()
        );
    }

    @Test
    void actuatorSupportsNarrowingToHealthOnlyOrEmpty() {
        SecurityBaselineProperties healthOnly = new SecurityBaselineProperties();
        healthOnly.getActuator().setPublicEndpoints(List.of("health"));
        assertEquals(
                List.of("/actuator/health", "/actuator/health/**"),
                healthOnly.resolvedActuatorPublicPaths()
        );

        SecurityBaselineProperties nonePublic = new SecurityBaselineProperties();
        nonePublic.getActuator().setPublicEndpoints(List.of());
        assertTrue(nonePublic.resolvedActuatorPublicPaths().isEmpty());
    }

    @Test
    void actuatorRejectsWildcardAndSensitiveEndpoints() {
        for (String unsafe : List.of("*", "env", "beans", "heapdump", "mappings", "configprops", "shutdown")) {
            SecurityBaselineProperties props = new SecurityBaselineProperties();
            props.getActuator().setPublicEndpoints(List.of(unsafe));
            assertThrows(
                    IllegalArgumentException.class,
                    props::resolvedActuatorPublicPaths,
                    "Expected rejection for unsafe public actuator endpoint: " + unsafe
            );
        }
    }

    @Test
    void openApiPublicAccessFollowsProfileDefaultsAndExplicitOverrides() {
        SecurityBaselineProperties props = new SecurityBaselineProperties();

        assertFalse(props.isOpenApiPublicAccess(new MockEnvironment()));
        assertFalse(props.isOpenApiPublicAccess(new MockEnvironment().withProperty("dummy", "1")));

        MockEnvironment prodEnv = new MockEnvironment();
        prodEnv.setActiveProfiles("prod");
        assertFalse(props.isOpenApiPublicAccess(prodEnv));

        MockEnvironment devEnv = new MockEnvironment();
        devEnv.setActiveProfiles("dev");
        assertTrue(props.isOpenApiPublicAccess(devEnv));

        MockEnvironment localEnv = new MockEnvironment();
        localEnv.setActiveProfiles("local");
        assertTrue(props.isOpenApiPublicAccess(localEnv));

        // 即使同时激活 prod 与 dev，prod 也必须优先收紧。
        MockEnvironment mixedEnv = new MockEnvironment();
        mixedEnv.setActiveProfiles("dev", "prod");
        assertFalse(props.isOpenApiPublicAccess(mixedEnv));

        // 显式开关覆盖 profile 默认行为。
        props.getOpenapi().setPublicAccess(false);
        assertFalse(props.isOpenApiPublicAccess(devEnv));

        props.getOpenapi().setPublicAccess(true);
        assertTrue(props.isOpenApiPublicAccess(prodEnv));
    }

    @Test
    void exampleYamlEnforcesSafeDefaultsAndDevProfileOpenApiToggle() throws IOException {
        YamlPropertySourceLoader loader = new YamlPropertySourceLoader();
        List<PropertySource<?>> docs = loader.load("application.example.yml", new ClassPathResource("application.example.yml"));

        assertEquals(2, docs.size(), "application.example.yml should have base + dev/local profile documents");

        PropertySource<?> base = docs.get(0);
        assertEquals("${NEVERMISS_ACTUATOR_EXPOSED_ENDPOINTS:health,info}",
                base.getProperty("management.endpoints.web.exposure.include"));
        assertEquals("${NEVERMISS_ACTUATOR_HEALTH_SHOW_DETAILS:never}",
                base.getProperty("management.endpoint.health.show-details"));
        assertEquals("${NEVERMISS_OPENAPI_ENABLED:false}",
                base.getProperty("springdoc.api-docs.enabled"));
        assertEquals("${NEVERMISS_OPENAPI_ENABLED:false}",
                base.getProperty("springdoc.swagger-ui.enabled"));
        assertEquals("${NEVERMISS_ACTUATOR_PUBLIC_ENDPOINTS:health,info}",
                base.getProperty("nevermiss.security.actuator.public-endpoints"));
        String corsDefault = String.valueOf(base.getProperty("nevermiss.security.cors.allowed-origins"));
        assertFalse(corsDefault.contains("*"), "CORS default in application.example.yml must never contain wildcard *");
        assertTrue(corsDefault.contains("http://localhost:5173"));

        PropertySource<?> devProfile = docs.get(1);
        assertEquals("dev | local", devProfile.getProperty("spring.config.activate.on-profile"));
        assertEquals("${NEVERMISS_OPENAPI_ENABLED:true}", devProfile.getProperty("springdoc.api-docs.enabled"));
        assertEquals("${NEVERMISS_OPENAPI_ENABLED:true}", devProfile.getProperty("springdoc.swagger-ui.enabled"));
    }
}
