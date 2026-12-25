package com.nevermiss.config;

import lombok.Data;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * 通用入站 Webhook 地基配置属性（前缀 {@code nevermiss.webhook}）。
 */
@Data
@Component
@ConfigurationProperties(prefix = "nevermiss.webhook")
public class WebhookIngestionProperties {

    /** 是否允许入站 Webhook 投递（Fail-closed 开关，默认开启）。 */
    private boolean enabled = true;

    /** 请求时间戳容差窗口（秒），防止重放攻击，默认 ±300 秒。 */
    private long timestampToleranceSeconds = 300;

    /** 密钥轮换后旧密钥默认宽限期（分钟），默认 60 分钟。 */
    private int defaultRotationGraceMinutes = 60;

    /** 允许配置的最大旧密钥宽限期（分钟），默认 7 天（10080 分钟）。 */
    private int maxRotationGraceMinutes = 10080;

    /** 单次 Webhook 请求体最大字节数，默认 256 KB。 */
    private int maxPayloadBytes = 262144;

    /**
     * Webhook 签名密钥静态加密主密钥（至少 32 字符，由环境变量 {@code NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY} 注入）。
     * Fail-closed：未配置或长度不足时拒绝创建/轮换/解密加密密钥，绝不静默回退明文落库。
     */
    private String secretEncryptionKey = "";
}
