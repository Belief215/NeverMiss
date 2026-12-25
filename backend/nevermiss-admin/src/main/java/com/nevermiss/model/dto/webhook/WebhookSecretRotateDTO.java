package com.nevermiss.model.dto.webhook;

import lombok.Data;

@Data
public class WebhookSecretRotateDTO {
    /**
     * 旧密钥宽限期（分钟）：
     * <ul>
     *   <li>{@code null}：使用默认宽限期（60 分钟）；</li>
     *   <li>{@code 0}：立即作废旧密钥；</li>
     *   <li>{@code > 0}：在宽限期内新旧密钥同时有效，便于调用方零停机平滑切换。</li>
     * </ul>
     */
    private Integer gracePeriodMinutes;
}
