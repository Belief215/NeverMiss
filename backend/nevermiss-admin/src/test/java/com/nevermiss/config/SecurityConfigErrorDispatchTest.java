package com.nevermiss.config;

import com.nevermiss.listener.FeishuMessageConsumer;
import jakarta.servlet.DispatcherType;
import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;

import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * Guards the ERROR-dispatch permit in {@link SecurityConfig}.
 *
 * <p>Spring forwards async/servlet failures to {@code /error}. While that path
 * fell under {@code anyRequest().authenticated()}, an exception raised after the
 * response was committed was replaced by "Unable to handle the Spring Security
 * Exception because the response is already committed" plus a large Access Denied
 * stack, which hid the real failure.
 *
 * <p>The request below is deliberately unauthenticated: that is exactly the
 * ERROR-dispatch situation. It must not come back as 401/403.
 */
@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        // Without this the Feishu runner opens a real WebSocket and the context fails.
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
class SecurityConfigErrorDispatchTest {

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private RedissonClient redissonClient;

    @MockitoBean
    private FeishuMessageConsumer feishuMessageConsumer;

    @Test
    void unauthenticatedErrorDispatchIsNotRejectedBySecurity() throws Exception {
        int status = mockMvc.perform(get("/error"))
                .andReturn()
                .getResponse()
                .getStatus();

        assertNotEquals(401, status, "/error must not be turned into 401 by the security chain");
        assertNotEquals(403, status, "/error must not be turned into 403 by the security chain");
    }

    @Test
    void protectedEndpointStillRequiresAuthentication() throws Exception {
        int status = mockMvc.perform(get("/group-sources"))
                .andReturn()
                .getResponse()
                .getStatus();

        assertNotEquals(200, status, "business endpoints must stay authenticated");
    }

    @Test
    void asyncDispatchIsPermittedWhileInitialStreamRequestStillRequiresAuthentication() throws Exception {
        int initialStatus = mockMvc.perform(post("/api/assistant/chat/stream"))
                .andReturn()
                .getResponse()
                .getStatus();
        assertTrue(initialStatus == 401 || initialStatus == 403,
                "initial SSE request must stay authenticated, got " + initialStatus);

        int asyncStatus = mockMvc.perform(post("/api/assistant/chat/stream").with(request -> {
                    request.setDispatcherType(DispatcherType.ASYNC);
                    return request;
                }))
                .andReturn()
                .getResponse()
                .getStatus();
        assertNotEquals(401, asyncStatus, "ASYNC dispatch must not be rejected with 401");
        assertNotEquals(403, asyncStatus, "ASYNC dispatch must not be rejected with 403");
    }
}
