package com.nevermiss.model.dto.webhook;

import lombok.Data;

@Data
public class WebhookSourceCreateDTO {
    /** Webhook 来源显示名称（同步作为群组名）。 */
    private String name;
    /** 可选租户 ID；留空时继承当前账号默认租户或按账号派生。 */
    private String tenantId;
}
