package com.nevermiss.config;

import com.nevermiss.common.security.AuthLoginRateLimiter;
import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.InboundMessageConsumer;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import org.junit.jupiter.api.BeforeEach;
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
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;
import org.springframework.test.web.servlet.MockMvc;

import java.lang.reflect.Proxy;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * T3 登录鉴权加固集成回归测试：
 * <ol>
 *   <li>免密演示开关默认关闭（无密码直接返回 HTTP 401）；</li>
 *   <li>合法手机号 + BCrypt 密码返回 HTTP 200 与 Bearer JWT；</li>
 *   <li>不存在账号 / 禁用账号 / 密码错误 / 缺密码均返回统一 HTTP 401 与相同错误文案（防枚举）；</li>
 *   <li>单手机号与单 IP 登录限流生效，超限返回 HTTP 429 与 {@code Retry-After} 响应头。</li>
 * </ol>
 */
@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        "feishu.message.enabled=false",
        "nevermiss.auth.rate-limit-max-attempts-per-mobile=3",
        "nevermiss.auth.rate-limit-max-attempts-per-ip=5",
        "nevermiss.auth.rate-limit-window-seconds=60",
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
class AuthLoginHardeningMockMvcTest {

    private static final String DEMO_PASSWORD = "NeverMiss123!";
    private static final String DEMO_HASH = new BCryptPasswordEncoder().encode(DEMO_PASSWORD);

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private AuthLoginProperties authLoginProperties;

    @Autowired
    private AuthLoginRateLimiter authLoginRateLimiter;

    @MockitoBean
    private RedissonClient redissonClient;

    @MockitoBean
    private FeishuMessageConsumer feishuMessageConsumer;

    @MockitoBean
    private InboundMessageConsumer inboundMessageConsumer;

    @BeforeEach
    void resetRateLimiter() {
        authLoginRateLimiter.clearLocalState();
    }

    @TestConfiguration
    static class AuthStubBeans {

        @Bean
        @Primary
        SysAccountMapper stubSysAccountMapper() {
            SysAccount active = new SysAccount();
            active.setId(900L);
            active.setMobile("13800138000");
            active.setPasswordHash(DEMO_HASH);
            active.setNickname("演示账号");
            active.setStatus(1);

            SysAccount disabled = new SysAccount();
            disabled.setId(901L);
            disabled.setMobile("13800138001");
            disabled.setPasswordHash(DEMO_HASH);
            disabled.setNickname("禁用账号");
            disabled.setStatus(0);

            Map<String, SysAccount> byMobile = Map.of(
                    active.getMobile(), active,
                    disabled.getMobile(), disabled
            );
            return (SysAccountMapper) Proxy.newProxyInstance(
                    SysAccountMapper.class.getClassLoader(),
                    new Class<?>[]{SysAccountMapper.class},
                    (proxy, method, args) -> "selectByMobile".equals(method.getName())
                            ? byMobile.get((String) args[0])
                            : (method.getReturnType().isPrimitive() ? 0 : null)
            );
        }

        @Bean
        @Primary
        SysUserMapper stubSysUserMapper() {
            SysUser identity = new SysUser();
            identity.setId(1001L);
            identity.setAccountId(900L);
            identity.setTenantId("demo_tenant_001");
            identity.setPlatformType(1);
            identity.setOpenId("ou_demo_001");
            identity.setNickname("演示账号");
            identity.setStatus(1);

            return (SysUserMapper) Proxy.newProxyInstance(
                    SysUserMapper.class.getClassLoader(),
                    new Class<?>[]{SysUserMapper.class},
                    (proxy, method, args) -> "selectActiveByAccountId".equals(method.getName())
                            && Long.valueOf(900L).equals(args[0])
                            ? List.of(identity)
                            : (method.getReturnType().isPrimitive() ? 0 : List.of())
            );
        }
    }

    @Test
    void passwordlessDefaultOffAndValidPasswordReturns200WithUnified401OnFailures() throws Exception {
        assertFalse(authLoginProperties.isPasswordlessDemoEnabled(), "免密演示开关必须默认关闭");

        // 1. 缺密码登录 -> HTTP 401
        var noPwd = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.1.0.1");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13800138000\"}"))
                .andReturn().getResponse();
        assertEquals(401, noPwd.getStatus());
        assertTrue(noPwd.getContentAsString().contains("手机号或密码错误"));

        // 2. 不存在的账号 -> 同样 HTTP 401（绝不返回 404）
        var missing = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.1.0.2");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13999999999\",\"password\":\"NeverMiss123!\"}"))
                .andReturn().getResponse();
        assertEquals(401, missing.getStatus());
        assertTrue(missing.getContentAsString().contains("手机号或密码错误"));

        // 3. 已禁用账号 -> 同样 HTTP 401 且不提示「已禁用」
        var disabled = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.1.0.3");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13800138001\",\"password\":\"NeverMiss123!\"}"))
                .andReturn().getResponse();
        assertEquals(401, disabled.getStatus());
        assertTrue(disabled.getContentAsString().contains("手机号或密码错误"));
        assertFalse(disabled.getContentAsString().contains("禁用"));

        // 4. 正确密码 -> HTTP 200 + Bearer token
        var ok = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.1.0.4");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13800138000\",\"password\":\"NeverMiss123!\"}"))
                .andReturn().getResponse();
        assertEquals(200, ok.getStatus());
        assertTrue(ok.getContentAsString().contains("\"tokenType\":\"Bearer\""));
        assertTrue(ok.getContentAsString().contains("\"accountId\":900"));
    }

    @Test
    void rateLimitEnforcesPerMobileAndPerIpWithHttp429AndRetryAfter() throws Exception {
        // 单手机号上限为 3 次：第 4 次必返 HTTP 429
        for (int i = 0; i < 3; i++) {
            int ipSuffix = 10 + i;
            var resp = mockMvc.perform(post("/auth/mobile/login")
                            .with(req -> {
                                req.setRemoteAddr("10.2.0." + ipSuffix);
                                return req;
                            })
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"mobile\":\"13800138000\",\"password\":\"wrong\"}"))
                    .andReturn().getResponse();
            assertEquals(401, resp.getStatus());
        }

        var mobileLimited = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.2.0.99");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13800138000\",\"password\":\"NeverMiss123!\"}"))
                .andReturn().getResponse();
        assertEquals(429, mobileLimited.getStatus());
        assertNotNull(mobileLimited.getHeader(HttpHeaders.RETRY_AFTER));
        assertTrue(mobileLimited.getContentAsString().contains("\"code\":429"));

        // 单 IP 上限为 5 次（即使用不同手机号枚举也会被拦截）
        for (int i = 0; i < 5; i++) {
            String mobile = "1390000000" + i;
            var resp = mockMvc.perform(post("/auth/mobile/login")
                            .with(req -> {
                                req.setRemoteAddr("10.3.0.1");
                                return req;
                            })
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"mobile\":\"" + mobile + "\",\"password\":\"wrong\"}"))
                    .andReturn().getResponse();
            assertEquals(401, resp.getStatus());
        }

        var ipLimited = mockMvc.perform(post("/auth/mobile/login")
                        .with(req -> {
                            req.setRemoteAddr("10.3.0.1");
                            return req;
                        })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"mobile\":\"13900000099\",\"password\":\"wrong\"}"))
                .andReturn().getResponse();
        assertEquals(429, ipLimited.getStatus());
        assertNotNull(ipLimited.getHeader(HttpHeaders.RETRY_AFTER));
    }
}
