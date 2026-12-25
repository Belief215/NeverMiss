package com.nevermiss.config;

import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.InboundMessageConsumer;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.InboundWebhookSource;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.vo.webhook.WebhookSourceSecretVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.MarkdownSummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import com.nevermiss.service.model.AiBatchClaim;
import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;

import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * T1 P0 安全止血集成回归测试：
 * <ol>
 *   <li>{@code /api/admin/ai/dlq/**} 拒绝匿名与普通移动端用户 JWT（401），仅放行合法 {@code X-Service-Token}；</li>
 *   <li>{@code /markdown/daily/generate} 与 {@code /markdown/daily/{groupId}} 拦截跨群/跨租户 IDOR；</li>
 *   <li>历史遗留 {@code /ws/**}、{@code /app/**}、{@code /topic/**}、{@code /group/**} 不再匿名放行；</li>
 *   <li>{@code application.example.yml} 默认禁用 MyBatis {@code StdOutImpl}，密钥实体 {@code toString()} 不泄漏明文。</li>
 * </ol>
 */
@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        "feishu.message.enabled=false",
        "nevermiss.service.token=t1-test-service-token-value",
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
class T1SecurityHardeningMockMvcTest {

    private static final String SERVICE_TOKEN = "t1-test-service-token-value";
    private static final AtomicInteger MARKDOWN_GENERATE_CALLS = new AtomicInteger(0);

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtTokenService jwtTokenService;

    @MockitoBean
    private RedissonClient redissonClient;

    @MockitoBean
    private FeishuMessageConsumer feishuMessageConsumer;

    @MockitoBean
    private InboundMessageConsumer inboundMessageConsumer;

    @TestConfiguration
    static class StubSecurityTestBeans {

        @Bean
        @Primary
        AiBatchService aiBatchService() {
            return new AiBatchService() {
                @Override
                public AiBatchClaim createAndClaim(String batchId, String tenantId, Long groupId, List<RawMessage> candidates) {
                    return null;
                }

                @Override
                public void markContextReady(String batchId) {
                }

                @Override
                public void markInferenceRequested(String batchId) {
                }

                @Override
                public void markFailure(String batchId, String errorCode, String errorMessage) {
                }

                @Override
                public void recoverExpiredBatches() {
                }

                @Override
                public List<AiBatch> listDeadLetters(int page, int size) {
                    AiBatch batch = new AiBatch();
                    batch.setBatchId("dlq-1");
                    batch.setStatus("DEAD_LETTER");
                    return List.of(batch);
                }

                @Override
                public void retryDeadLetter(String batchId, boolean resetAttempts) {
                }

                @Override
                public void discardDeadLetter(String batchId) {
                }
            };
        }

        @Bean
        @Primary
        AccountAccessScopeService accountAccessScopeService() {
            return accountId -> new AccountAccessScope(List.of(101L), List.of(10L));
        }

        @Bean
        @Primary
        SysGroupMapper sysGroupMapper() {
            SysGroup group10 = new SysGroup();
            group10.setId(10L);
            group10.setTenantId("tenant-a");
            SysGroup group30 = new SysGroup();
            group30.setId(30L);
            group30.setTenantId("tenant-b");
            Map<Long, SysGroup> map = Map.of(10L, group10, 30L, group30);
            return (SysGroupMapper) Proxy.newProxyInstance(
                    SysGroupMapper.class.getClassLoader(),
                    new Class<?>[]{SysGroupMapper.class},
                    (proxy, method, args) -> "selectById".equals(method.getName())
                            ? map.get((Long) args[0])
                            : (method.getReturnType().isPrimitive() ? 0 : null)
            );
        }

        @Bean
        @Primary
        MarkdownSummaryService markdownSummaryService() {
            return (MarkdownSummaryService) Proxy.newProxyInstance(
                    MarkdownSummaryService.class.getClassLoader(),
                    new Class<?>[]{MarkdownSummaryService.class},
                    (proxy, method, args) -> {
                        if ("generateDailySummary".equals(method.getName())) {
                            MARKDOWN_GENERATE_CALLS.incrementAndGet();
                            return null;
                        }
                        if ("listDailySummariesByGroupIds".equals(method.getName())) {
                            return List.of();
                        }
                        return null;
                    }
            );
        }
    }

    @Test
    void adminDlqRejectsAnonymousAndOrdinaryMobileUserJwtButAllowsValidServiceToken() throws Exception {
        String userJwt = jwtTokenService.generateAccountToken(900L, "13800138000");

        // 1. 匿名访问 DLQ 管理端点 -> 401
        assertEquals(401, mockMvc.perform(get("/api/admin/ai/dlq/batches"))
                .andReturn().getResponse().getStatus());
        assertEquals(401, mockMvc.perform(post("/api/admin/ai/dlq/retry")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"batchId\":\"dlq-1\"}"))
                .andReturn().getResponse().getStatus());
        assertEquals(401, mockMvc.perform(post("/api/admin/ai/dlq/discard")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"batchId\":\"dlq-1\"}"))
                .andReturn().getResponse().getStatus());

        // 2. 普通移动端用户持合法 JWT 越权访问 DLQ 管理端点 -> 401
        assertEquals(401, mockMvc.perform(get("/api/admin/ai/dlq/batches")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt))
                .andReturn().getResponse().getStatus());
        assertEquals(401, mockMvc.perform(post("/api/admin/ai/dlq/retry")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"batchId\":\"dlq-1\"}"))
                .andReturn().getResponse().getStatus());
        assertEquals(401, mockMvc.perform(post("/api/admin/ai/dlq/discard")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"batchId\":\"dlq-1\"}"))
                .andReturn().getResponse().getStatus());

        // 3. 持错误 X-Service-Token -> 401
        assertEquals(401, mockMvc.perform(get("/api/admin/ai/dlq/batches")
                        .header(ServiceTokenFilter.HEADER, "wrong-token"))
                .andReturn().getResponse().getStatus());

        // 4. 持合法 X-Service-Token -> 200
        var okResp = mockMvc.perform(get("/api/admin/ai/dlq/batches")
                        .header(ServiceTokenFilter.HEADER, SERVICE_TOKEN))
                .andReturn().getResponse();
        assertEquals(200, okResp.getStatus());
        assertTrue(okResp.getContentAsString().contains("\"dlq-1\""));
    }

    @Test
    void markdownEndpointsBlockCrossTenantIdor() throws Exception {
        MARKDOWN_GENERATE_CALLS.set(0);
        String userJwt = jwtTokenService.generateAccountToken(900L, "13800138000");

        // 跨群组 IDOR：账号 900L 仅可见群 10L，尝试生成群 30L 摘要
        var crossGroupResp = mockMvc.perform(post("/markdown/daily/generate")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"groupId\":30,\"tenantId\":\"tenant-b\"}"))
                .andReturn().getResponse();
        assertTrue(crossGroupResp.getContentAsString().contains("\"code\":401"));
        assertEquals(0, MARKDOWN_GENERATE_CALLS.get());

        // 伪造租户 IDOR：群 10L 属 tenant-a，尝试传 tenant-evil
        var forgedTenantResp = mockMvc.perform(post("/markdown/daily/generate")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"groupId\":10,\"tenantId\":\"tenant-evil\"}"))
                .andReturn().getResponse();
        assertTrue(forgedTenantResp.getContentAsString().contains("\"code\":401"));
        assertEquals(0, MARKDOWN_GENERATE_CALLS.get());

        // GET 明细伪造租户同样被拒
        var forgedGetResp = mockMvc.perform(get("/markdown/daily/10")
                        .param("tenantId", "tenant-evil")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt))
                .andReturn().getResponse();
        assertTrue(forgedGetResp.getContentAsString().contains("\"code\":401"));

        // 合法本人群组允许通过
        var okResp = mockMvc.perform(post("/markdown/daily/generate")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userJwt)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"groupId\":10}"))
                .andReturn().getResponse();
        assertEquals(200, okResp.getStatus());
        assertTrue(okResp.getContentAsString().contains("\"code\":200"));
        assertEquals(1, MARKDOWN_GENERATE_CALLS.get());
    }

    @Test
    void legacyWebsocketAndGroupPathsRequireAuthentication() throws Exception {
        for (String path : List.of("/ws", "/ws/info", "/app/chat", "/topic/messages", "/group/1")) {
            int status = mockMvc.perform(get(path)).andReturn().getResponse().getStatus();
            assertTrue(status == 401 || status == 403,
                    "Legacy path " + path + " must require authentication, got " + status);
        }
    }

    @Test
    void defaultConfigDisablesSqlStdoutAndWebhookModelsExcludeSecretsFromToString() throws Exception {
        String exampleYml = Files.readString(Path.of("src/main/resources/application.example.yml"), StandardCharsets.UTF_8);
        String testYml = Files.readString(Path.of("src/test/resources/application-test.yml"), StandardCharsets.UTF_8);

        assertFalse(exampleYml.contains("StdOutImpl"), "application.example.yml must not enable MyBatis StdOutImpl");
        assertTrue(exampleYml.contains("NoLoggingImpl"), "application.example.yml must default to NoLoggingImpl");
        assertFalse(testYml.contains("StdOutImpl"), "application-test.yml must not enable MyBatis StdOutImpl");

        InboundWebhookSource source = new InboundWebhookSource();
        source.setSourceKey("whk_demo");
        source.setActiveSecret("whsec_super_secret_active_key_123456");
        source.setPreviousSecret("whsec_super_secret_prev_key_654321");
        String entityText = source.toString();
        assertFalse(entityText.contains("whsec_super_secret_active_key_123456"));
        assertFalse(entityText.contains("whsec_super_secret_prev_key_654321"));

        WebhookSourceSecretVO vo = new WebhookSourceSecretVO();
        vo.setSourceKey("whk_demo");
        vo.setSigningSecret("whsec_once_only_secret_987654");
        assertFalse(vo.toString().contains("whsec_once_only_secret_987654"));
    }
}
