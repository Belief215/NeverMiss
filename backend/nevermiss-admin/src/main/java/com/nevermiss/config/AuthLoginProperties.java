package com.nevermiss.config;

import lombok.Data;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * 手机号登录安全与限流配置（开源自托管基线）。
 *
 * <p>安全基线：
 * <ul>
 *   <li>{@code passwordlessDemoEnabled} 默认严格为 {@code false}（必须校验 BCrypt 密码），仅在显式开启本地演示模式时放行免密；</li>
 *   <li>{@code rateLimitEnabled} 默认开启，对单 IP 与单手机号在固定时间窗内强制限流，超限返回 HTTP 429 与 {@code Retry-After}。</li>
 * </ul>
 */
@Data
@Component
@ConfigurationProperties(prefix = "nevermiss.auth")
public class AuthLoginProperties {

    /**
     * 免密演示登录开关：默认关闭（fail-closed），仅本地快速体验按需显式开启。
     */
    private boolean passwordlessDemoEnabled = false;

    /**
     * 登录限流开关：默认开启。
     */
    private boolean rateLimitEnabled = true;

    /**
     * 限流统计窗口（秒），默认 60 秒。
     */
    private int rateLimitWindowSeconds = 60;

    /**
     * 单 IP 在单个窗口内允许的最大登录尝试次数，默认 15 次。
     */
    private int rateLimitMaxAttemptsPerIp = 15;

    /**
     * 单手机号在单个窗口内允许的最大登录尝试次数，默认 5 次。
     */
    private int rateLimitMaxAttemptsPerMobile = 5;
}
