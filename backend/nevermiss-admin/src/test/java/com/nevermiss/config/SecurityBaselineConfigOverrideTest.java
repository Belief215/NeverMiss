package com.nevermiss.config;

import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;

/**
 * 配置覆盖集成测试：验证通过属性/环境变量显式覆盖三项安全基线的生效行为。
 */
@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        "feishu.message.enabled=false",
        "spring.datasource.url=jdbc:mysql://127.0.0.1:3306/never-miss",
        "spring.datasource.driver-class-name=com.mysql.cj.jdbc.Driver",
        "spring.datasource.username=root",
        "spring.datasource.password=",
        "spring.flyway.enabled=false",
        "nevermiss.dev-seed.enabled=false",
        "spring.data.redis.host=127.0.0.1",
        "spring.data.redis.port=6379",
        "spring.data.redis.database=0",
        "jwt.secret=test-only-jwt-secret-32-bytes-min!!",
        "jwt.expiration=3600",
        "feishu.app-id=test-only-app-id",
        "feishu.app-secret=test-only-secret",
        "minio.access-key=test-only-access",
        "minio.secret-key=test-only-secret",
        "minio.endpoint=http://127.0.0.1:9000",
        "minio.bucket=test-bucket",
        "management.endpoints.web.exposure.include=health,info",
        "management.health.db.enabled=false",
        "management.health.redis.enabled=false",
        "springdoc.api-docs.enabled=true",
        "springdoc.swagger-ui.enabled=true",
        "nevermiss.security.cors.allowed-origins=https://app.nevermiss.example.com",
        "nevermiss.security.actuator.public-endpoints=health",
        "nevermiss.security.openapi.public-access=false"
})
@Import(SecurityBaselineProdProfileTest.MockInfraConfig.class)
@AutoConfigureMockMvc
@ActiveProfiles("dev")
@TestExecutionListeners(
        listeners = {
                ServletTestExecutionListener.class,
                DependencyInjectionTestExecutionListener.class,
                DirtiesContextTestExecutionListener.class
        },
        mergeMode = TestExecutionListeners.MergeMode.REPLACE_DEFAULTS
)
class SecurityBaselineConfigOverrideTest {

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private RedissonClient redissonClient;

    @Test
    void explicitCorsOriginsOverrideReplacesLocalDefaults() throws Exception {
        MvcResult prodAllowed = mockMvc.perform(options("/group-sources")
                        .header(HttpHeaders.ORIGIN, "https://app.nevermiss.example.com")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "PATCH"))
                .andReturn();
        assertEquals(200, prodAllowed.getResponse().getStatus());
        assertEquals("https://app.nevermiss.example.com",
                prodAllowed.getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));

        MvcResult devRejected = mockMvc.perform(options("/group-sources")
                        .header(HttpHeaders.ORIGIN, "http://localhost:5173")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andReturn();
        assertEquals(403, devRejected.getResponse().getStatus());
        assertNull(devRejected.getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void explicitActuatorPublicEndpointsOverrideProtectsInfo() throws Exception {
        int healthStatus = mockMvc.perform(get("/actuator/health")).andReturn().getResponse().getStatus();
        assertEquals(200, healthStatus);

        int infoStatus = mockMvc.perform(get("/actuator/info")).andReturn().getResponse().getStatus();
        assertTrue(infoStatus == 401 || infoStatus == 403, "expected 401/403 for /actuator/info, got " + infoStatus);
    }

    @Test
    void explicitOpenApiPublicAccessFalseOverridesDevProfile() throws Exception {
        int apiDocsStatus = mockMvc.perform(get("/v3/api-docs")).andReturn().getResponse().getStatus();
        assertTrue(apiDocsStatus == 401 || apiDocsStatus == 403,
                "expected 401/403 for /v3/api-docs when public-access=false, got " + apiDocsStatus);
    }
}
