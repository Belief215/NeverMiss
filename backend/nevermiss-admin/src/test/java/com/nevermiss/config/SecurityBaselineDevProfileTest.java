package com.nevermiss.config;

import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

/**
 * 开发 profile 安全基线集成测试：
 * - dev profile 下 Swagger/OpenAPI 默认允许访问；
 * - 敏感 Actuator 端点在 dev 下依然保持鉴权保护。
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
        "management.endpoints.web.exposure.include=*",
        "management.health.db.enabled=false",
        "management.health.redis.enabled=false",
        "springdoc.api-docs.enabled=true",
        "springdoc.swagger-ui.enabled=true"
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
class SecurityBaselineDevProfileTest {

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private RedissonClient redissonClient;

    @Test
    void openApiAndSwaggerAreAccessibleInDevProfile() throws Exception {
        MvcResult apiDocs = mockMvc.perform(get("/v3/api-docs")).andReturn();
        assertEquals(200, apiDocs.getResponse().getStatus());
        assertTrue(apiDocs.getResponse().getContentAsString().contains("\"openapi\""));

        int uiStatus = mockMvc.perform(get("/swagger-ui/index.html")).andReturn().getResponse().getStatus();
        assertEquals(200, uiStatus);
    }

    @Test
    void sensitiveActuatorEndpointsRemainProtectedEvenInDevProfile() throws Exception {
        int envStatus = mockMvc.perform(get("/actuator/env")).andReturn().getResponse().getStatus();
        assertTrue(envStatus == 401 || envStatus == 403, "expected 401/403 for /actuator/env, got " + envStatus);
    }
}
