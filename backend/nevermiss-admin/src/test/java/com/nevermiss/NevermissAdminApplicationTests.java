package com.nevermiss;

import com.nevermiss.listener.AiTaskDispatchJob;
import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.FileSyncJob;
import com.nevermiss.listener.InboundMessageConsumer;
import com.nevermiss.service.FeishuMessageService;
import org.junit.jupiter.api.Test;
import org.redisson.api.RedissonClient;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestExecutionListeners;
import org.springframework.test.context.support.DependencyInjectionTestExecutionListener;
import org.springframework.test.context.support.DirtiesContextTestExecutionListener;
import org.springframework.test.context.web.ServletTestExecutionListener;

import java.lang.reflect.Proxy;

@SpringBootTest(properties = {
        "spring.task.scheduling.enabled=false",
        "spring.main.allow-bean-definition-overriding=true",
        "FEISHU_APP_SECRET=test-only-secret",
        "MINIO_SECRET_KEY=test-only-secret"
})
@ActiveProfiles("test")
@TestExecutionListeners(
        listeners = {
                ServletTestExecutionListener.class,
                DependencyInjectionTestExecutionListener.class,
                DirtiesContextTestExecutionListener.class
        },
        mergeMode = TestExecutionListeners.MergeMode.REPLACE_DEFAULTS
)
class NevermissAdminApplicationTests {

    @Test
    void contextLoads() {
    }

    @TestConfiguration
    static class ExternalDependencyTestConfig {

        @Bean
        @Primary
        RedissonClient redissonClient() {
            return (RedissonClient) Proxy.newProxyInstance(
                    RedissonClient.class.getClassLoader(),
                    new Class<?>[]{RedissonClient.class},
                    (proxy, method, args) -> {
                        if ("shutdown".equals(method.getName())) {
                            return null;
                        }
                        if ("isShutdown".equals(method.getName()) || "isShuttingDown".equals(method.getName())) {
                            return true;
                        }
                        if (method.getReturnType().equals(boolean.class)) {
                            return false;
                        }
                        if (method.getReturnType().isPrimitive()) {
                            return 0;
                        }
                        return null;
                    }
            );
        }

        @Bean(name = "feishuMessageServiceImpl")
        @Primary
        FeishuMessageService feishuMessageService() {
            return () -> {
            };
        }

        @Bean(name = "inboundMessageConsumer")
        @Primary
        InboundMessageConsumer inboundMessageConsumer() {
            return new InboundMessageConsumer() {
                @Override
                public void initStreamGroup() {
                }

                @Override
                public void consumeMessages() {
                }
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
