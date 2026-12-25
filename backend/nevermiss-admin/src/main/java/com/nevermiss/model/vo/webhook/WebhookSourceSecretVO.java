package com.nevermiss.model.vo.webhook;

import lombok.Data;
import lombok.EqualsAndHashCode;
import lombok.ToString;

/**
 * 仅在创建来源或轮换密钥时返回一次明文 {@code signingSecret} 的响应 VO。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@ToString(callSuper = true, exclude = {"signingSecret"})
public class WebhookSourceSecretVO extends WebhookSourceVO {
    private String signingSecret;
}
