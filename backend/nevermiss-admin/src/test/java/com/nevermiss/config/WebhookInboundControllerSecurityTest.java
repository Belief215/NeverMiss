package com.nevermiss.config;

import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.InboundMessageConsumer;
import com.nevermiss.model.mapper.InboundWebhookSourceMapper;
import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;

import java.lang.reflect.Proxy;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * 校验通用 Webhook 路由的安全边界：
 * <ul>
 *   <li>仅 {@code POST /webhooks/inbound/**} 绕过用户 JWT，并在业务层 Fail-closed 返回真实 HTTP 401/400；</li>
 *   <li>{@code GET /webhooks/inbound/**} 及管理端点 {@code /group-sources/webhooks/**} 仍强制要求 JWT。</li>
 * </ul>
 */
@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        "feishu.message.enabled=false",
        "FEISHU_APP_SECRET=test-only-secret",
        "MINIO_SECRET_KEY=test-only-secret"
})
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestExecutionListeners(
        listeners = {
                ServletTestExecutionListener.class,
                DependencyInjectionTestExecutionListener.class,
                DirtiesContextTestExecutionListener.class
        },
        mergeMode = TestExecutionListeners.MergeMode.REPLACE_DEFAULTS
)
class WebhookInboundControllerSecurityTest {

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private RedissonClient redissonClient;

    @MockitoBean
    private FeishuMessageConsumer feishuMessageConsumer;

    @MockitoBean
    private InboundMessageConsumer inboundMessageConsumer;

    @TestConfiguration
    static class StubWebhookMapperConfig {
        @Bean
        @Primary
        InboundWebhookSourceMapper inboundWebhookSourceMapper() {
            return (InboundWebhookSourceMapper) Proxy.newProxyInstance(
                    InboundWebhookSourceMapper.class.getClassLoader(),
                    new Class<?>[]{InboundWebhookSourceMapper.class},
                    (proxy, method, args) -> method.getReturnType().isPrimitive() ? 0 : null
            );
        }
    }

    @Test
    void postInboundBypassesJwtAndFailsClosedWithHttp401OnUnknownSource() throws Exception {
        var result = mockMvc.perform(post("/webhooks/inbound/whk_nonexistent")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"messageId\":\"m1\",\"text\":\"hello\"}"))
                .andReturn()
                .getResponse();

        assertEquals(401, result.getStatus(), "Unknown webhook source must fail closed with HTTP 401");
        assertTrue(result.getContentAsString().contains("\"code\":401"));
    }

    @Test
    void postInboundReturnsHttp400OnEmptyBodyWithoutJwt() throws Exception {
        var result = mockMvc.perform(post("/webhooks/inbound/whk_nonexistent")
                        .contentType(MediaType.APPLICATION_JSON))
                .andReturn()
                .getResponse();

        assertEquals(400, result.getStatus(), "Empty body must return HTTP 400");
        assertTrue(result.getContentAsString().contains("\"code\":400"));
    }

    @Test
    void postInboundRejectsOversizedDeclaredContentLengthAndOversizedBodyWithHttp413() throws Exception {
        // 1. 声明的 Content-Length 超限时在读取请求体前直接返回 413
        var declaredOversized = mockMvc.perform(post("/webhooks/inbound/whk_nonexistent")
                        .contentType(MediaType.APPLICATION_JSON)
                        .header("Content-Length", "524288"))
                .andReturn()
                .getResponse();
        assertEquals(413, declaredOversized.getStatus(), "Declared oversized Content-Length must return HTTP 413");
        assertTrue(declaredOversized.getContentAsString().contains("\"code\":413"));

        // 2. 实际流式请求体超过默认 262144B 时直接截断并返回 413
        byte[] oversizedBody = new byte[262145];
        var streamedOversized = mockMvc.perform(post("/webhooks/inbound/whk_nonexistent")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(oversizedBody))
                .andReturn()
                .getResponse();
        assertEquals(413, streamedOversized.getStatus(), "Oversized body must return HTTP 413");
        assertTrue(streamedOversized.getContentAsString().contains("\"code\":413"));
    }

    @Test
    void getInboundAndManagementEndpointsStillRequireJwt() throws Exception {
        int getInboundStatus = mockMvc.perform(get("/webhooks/inbound/whk_nonexistent"))
                .andReturn()
                .getResponse()
                .getStatus();
        assertTrue(getInboundStatus == 401 || getInboundStatus == 403,
                "GET /webhooks/inbound/** must require authentication, got " + getInboundStatus);

        int listMgmtStatus = mockMvc.perform(get("/group-sources/webhooks"))
                .andReturn()
                .getResponse()
                .getStatus();
        assertTrue(listMgmtStatus == 401 || listMgmtStatus == 403,
                "GET /group-sources/webhooks must require JWT, got " + listMgmtStatus);

        int createMgmtStatus = mockMvc.perform(post("/group-sources/webhooks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\":\"unauth\"}"))
                .andReturn()
                .getResponse()
                .getStatus();
        assertTrue(createMgmtStatus == 401 || createMgmtStatus == 403,
                "POST /group-sources/webhooks must require JWT, got " + createMgmtStatus);
    }
}
