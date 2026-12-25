package com.nevermiss.config;

import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.listener.AiTaskDispatchJob;
import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.FileSyncJob;
import com.nevermiss.service.FeishuMessageService;
import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springdoc.webmvc.api.OpenApiWebMvcResource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.ApplicationContext;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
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
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;

/**
 * 生产 profile 默认安全基线集成测试：
 * - CORS 默认仅放行本地开发回环来源，拒绝未知跨域来源且不返回通配符 *；
 * - Actuator 仅 health/info 匿名放行，即便全部端点被暴露，敏感端点（env/beans/mappings）仍强制鉴权；
 * - Swagger/OpenAPI 在生产 profile 匿名访问被拒，且关闭 springdoc 后即使携带有效 JWT 亦不可访问。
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
        "management.endpoint.health.show-details=never",
        "springdoc.api-docs.enabled=false",
        "springdoc.swagger-ui.enabled=false"
})
@Import(SecurityBaselineProdProfileTest.MockInfraConfig.class)
@AutoConfigureMockMvc
@ActiveProfiles("prod")
@TestExecutionListeners(
        listeners = {
                ServletTestExecutionListener.class,
                DependencyInjectionTestExecutionListener.class,
                DirtiesContextTestExecutionListener.class
        },
        mergeMode = TestExecutionListeners.MergeMode.REPLACE_DEFAULTS
)
class SecurityBaselineProdProfileTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtTokenService jwtTokenService;

    @Autowired
    private ApplicationContext applicationContext;

    @MockitoBean
    private RedissonClient redissonClient;

    @Test
    void corsAllowsDefaultLocalOriginAndRejectsUnknownOrigin() throws Exception {
        MvcResult allowed = mockMvc.perform(options("/group-sources")
                        .header(HttpHeaders.ORIGIN, "http://localhost:5173")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andReturn();

        assertEquals(200, allowed.getResponse().getStatus());
        assertEquals("http://localhost:5173", allowed.getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
        assertEquals("true", allowed.getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_CREDENTIALS));

        MvcResult rejected = mockMvc.perform(options("/group-sources")
                        .header(HttpHeaders.ORIGIN, "https://evil.example.com")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andReturn();

        assertEquals(403, rejected.getResponse().getStatus());
        assertNull(rejected.getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void actuatorPermitsHealthAndInfoButRequiresAuthForSensitiveEndpoints() throws Exception {
        int healthStatus = mockMvc.perform(get("/actuator/health")).andReturn().getResponse().getStatus();
        assertEquals(200, healthStatus);

        int infoStatus = mockMvc.perform(get("/actuator/info")).andReturn().getResponse().getStatus();
        assertEquals(200, infoStatus);

        for (String sensitivePath : new String[]{"/actuator/env", "/actuator/beans", "/actuator/mappings"}) {
            int unauthStatus = mockMvc.perform(get(sensitivePath)).andReturn().getResponse().getStatus();
            assertTrue(
                    unauthStatus == 401 || unauthStatus == 403,
                    sensitivePath + " must reject unauthenticated access, got " + unauthStatus
            );
        }

        String token = jwtTokenService.generateAccountToken(900L, "13800138000");
        int authedEnvStatus = mockMvc.perform(get("/actuator/env")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andReturn()
                .getResponse()
                .getStatus();
        assertNotEquals(401, authedEnvStatus);
        assertNotEquals(403, authedEnvStatus);
        assertEquals(200, authedEnvStatus);
    }

    @Test
    void openApiAndSwaggerAreBlockedInProdProfile() throws Exception {
        for (String path : new String[]{"/v3/api-docs", "/swagger-ui/index.html", "/swagger-ui.html"}) {
            int unauthStatus = mockMvc.perform(get(path)).andReturn().getResponse().getStatus();
            assertTrue(
                    unauthStatus == 401 || unauthStatus == 403,
                    path + " must not be publicly accessible in prod profile, got " + unauthStatus
            );
        }

        // springdoc 在 prod 关闭时，OpenAPI 资源 Bean 不会注册，即便携带有效 JWT 也绝不返回 OpenAPI schema。
        assertTrue(
                applicationContext.getBeansOfType(OpenApiWebMvcResource.class).isEmpty(),
                "OpenApiWebMvcResource must not be registered when springdoc.api-docs.enabled=false"
        );
        String token = jwtTokenService.generateAccountToken(900L, "13800138000");
        MvcResult authedApiDocs = mockMvc.perform(get("/v3/api-docs")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andReturn();
        assertFalse(
                authedApiDocs.getResponse().getContentAsString().contains("\"openapi\""),
                "prod must never serve OpenAPI schema even for authenticated requests"
        );
    }

    @TestConfiguration
    static class MockInfraConfig {

        @Bean(name = "feishuMessageServiceImpl")
        @Primary
        FeishuMessageService feishuMessageService() {
            return () -> {
            };
        }

        @Bean(name = "feishuMessageConsumer")
        @Primary
        FeishuMessageConsumer feishuMessageConsumer() {
            return new FeishuMessageConsumer() {
                @Override
                public void initStreamGroup() {
                }

                @Override
                public void consumeMessages() {
                }
            };
        }

        @Bean(name = "aiTaskDispatchJob")
        @Primary
        AiTaskDispatchJob aiTaskDispatchJob() {
            return new AiTaskDispatchJob() {
                @Override
                public void dispatchPendingMessages() {
                }
            };
        }

        @Bean(name = "fileSyncJob")
        @Primary
        FileSyncJob fileSyncJob() {
            return new FileSyncJob() {
                @Override
                public void syncPendingFiles() {
                }
            };
        }
    }
}
