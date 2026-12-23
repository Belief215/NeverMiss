package com.nevermiss.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableAsync;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

import java.util.concurrent.Executor;
import java.util.concurrent.ThreadPoolExecutor;

@Configuration
@EnableAsync // 开启 Spring 的异步支持！
public class AiThreadPoolConfig {

    //指定线程池名字
    @Bean("aiExecutorPool")
    public Executor aiExecutorPool() {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        // 核心线程数：
        // 因为是等待网络 I/O，设置大一点，比如 10 个线程同时去等 Python 返回。
        executor.setCorePoolSize(10);
        //  最大线程数（临时工）：
        // 当突发流量来袭，核心线程都在忙，且队列满了时，最多允许扩容到 50 个线程。
        // （注意：这个数字取决于Python FastAPI 能抗住多少并发，如果 Python 只能抗 20，这里绝不能配 50！）
        executor.setMaxPoolSize(30);

        // 队列容量 最多允许 100 个群的打包任务在排队等候。
        executor.setQueueCapacity(100);

        // 线程空闲存活时间：临时工干完活闲下来 60 秒后，自动辞退，释放内存。
        executor.setKeepAliveSeconds(60);

        // 线程名前缀：极其重要！出了 Bug 看日志，一看 "AI-Async-xxx" 就知道是调大模型卡住了。
        executor.setThreadNamePrefix("AI-Async-");

        // 队列满时显式拒绝，由调度器将批次转入失败/重试状态。
        // 不能让定时线程执行长时间的模型 HTTP 请求。
        executor.setRejectedExecutionHandler(new ThreadPoolExecutor.AbortPolicy());

        //优雅停机，等排队的任务执行完再关闭 Spring Boot
        executor.setWaitForTasksToCompleteOnShutdown(true);
        executor.setAwaitTerminationSeconds(60);

        executor.initialize();
        return executor;
    }
}